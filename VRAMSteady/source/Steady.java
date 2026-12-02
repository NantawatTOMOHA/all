package vramsteady;

import java.io.File;
import java.io.FileInputStream;
import java.io.InputStream;
import java.lang.invoke.MethodHandles;
import java.lang.invoke.VarHandle;
import java.nio.ByteBuffer;
import java.util.HashMap;
import java.util.Locale;
import java.util.Properties;

import org.lwjgl.opengl.GL15;


/**
 * VRAM Steady: stops the stream-buffer churn that fills video memory.
 *
 * <p>Stock B42 uploads every VBORenderer batch (lines, shapes, much of the UI and many mods' drawing) with
 * glBufferData(target, data, GL_STREAM_DRAW): every flush re-creates the buffer's storage at the exact byte size of
 * that batch. A busy scene does tens of thousands of these a second. The driver keeps each discarded storage block
 * until the GPU is done with it and returns them in bulk much later, so the process's video memory climbs and falls
 * back every few minutes. On GPUs with little VRAM that climb pushes textures out of video memory: stutter, then a
 * hitch when the driver finally trims.
 *
 * <p>The fix keeps the same data and the same draw calls, only the upload changes: the buffer gets a storage size
 * from a few fixed size classes and each batch is written with glBufferSubData after the old contents are orphaned
 * (glBufferData with the same size and no data). Mode "subdata" skips the orphan call too. Mode "off" leaves the
 * stock upload untouched. Config: Zomboid/vramsteady.properties.
 *
 * <p>Guard (1.2): the time spent uploading grows with the frame rate, so a fast PC at high FPS spends many ms per
 * second in uploads with or without this mod. The guard therefore no longer judges absolute time. When the uploads
 * take longer than guardMs per second, it times the stock upload for a moment and compares the cost per upload.
 * Only if the mod's path is clearly slower than the game's own does it step down: orphan, then subdata, then off.
 */
public final class Steady {
   private Steady() {}

   static final int MODE_OFF = 0, MODE_ORPHAN = 1, MODE_SUBDATA = 2;
   static volatile int mode = MODE_ORPHAN;
   static int configuredMode = MODE_ORPHAN;
   static int minBytes = 64 * 1024;
   static volatile boolean broken;
   static boolean overlayWanted = true;
   static volatile long totalCalls, totalReallocs;

   // ---- guard settings and state (render thread only, except the volatile read-outs for the overlay) ----
   static boolean guardOn = true;
   static long guardLimitNs = 250_000_000L;
   /** The mod's path counts as "slower" when it costs more than this factor of the stock path per upload ... */
   static final double SLOWER_FACTOR = 1.5;
   /** ... and at least this many ns more per upload (ignores noise on very cheap uploads). */
   static final long SLOWER_MARGIN_NS = 1_000L;
   static volatile boolean tripped, stepped;
   static volatile double costMsPerSec, lastOursNsPerCall = -1, lastStockNsPerCall = -1;
   private static long winStart = System.nanoTime(), winCost, winCalls;
   private static int overWindows;
   private static long nextCheck; // no new comparison before this time (after a comparison that cleared the mod)
   private static boolean sampling, stockPending;
   private static long sampleStart, stockT0, stockNs, stockCalls;
   private static double oursPerCallAtSample;

   static String modeName() {
      return mode == MODE_SUBDATA ? "subdata" : mode == MODE_ORPHAN ? "orphan" : "off";
   }

   private static final VarHandle TYPE, USAGE, ID, FUNCS;
   private static final Class<?> GL15_FUNCS;
   static {
      VarHandle t = null, u = null, i = null, f = null;
      Class<?> g = null;
      try {
         Class<?> vbo = Class.forName("zombie.core.VBO.GLVertexBufferObject");
         Class<?> ifc = Class.forName("zombie.core.VBO.IGLBufferObject");
         g = Class.forName("zombie.core.VBO.GLBufferObject15");
         MethodHandles.Lookup l = MethodHandles.privateLookupIn(vbo, MethodHandles.lookup());
         t = l.findVarHandle(vbo, "type", int.class);
         u = l.findVarHandle(vbo, "usage", int.class);
         i = l.findVarHandle(vbo, "id", int.class);
         f = l.findStaticVarHandle(vbo, "funcs", ifc);
      } catch (Throwable e) {
         broken = true;
         t = u = i = f = null;
         System.out.println("[VRAMSteady] cannot reach GLVertexBufferObject fields, staying off: " + e);
      }
      TYPE = t;
      USAGE = u;
      ID = i;
      FUNCS = f;
      GL15_FUNCS = g;
   }

   /** 0 = not known yet, 1 = GL15 buffer functions (we can help), -1 = ARB path or unknown (stock only). */
   private static int funcsKind;
   private static final HashMap<Integer, Integer> capacity = new HashMap<>();
   static long calls, bytes, reallocs, passed;
   private static long lastLog = System.nanoTime();

   static void init() {
      File f = new File(new File(System.getProperty("user.home"), "Zomboid"), "vramsteady.properties");
      Properties p = new Properties();
      if (f.isFile()) {
         try (InputStream in = new FileInputStream(f)) {
            p.load(in);
         } catch (Throwable t) {
            System.out.println("[VRAMSteady] cannot read " + f + ": " + t);
         }
      } else {
         try (java.io.Writer w = new java.io.OutputStreamWriter(new java.io.FileOutputStream(f), java.nio.charset.StandardCharsets.UTF_8)) {
            w.write("# VRAM Steady settings (read at game start). This file is Zomboid/vramsteady.properties in your user folder.\n");
            w.write("# mode: orphan (default) | subdata | off\n");
            w.write("mode=orphan\n");
            w.write("# overlay: on (default) | off - small status line in the bottom-left corner (in game: Ctrl+Shift+V toggles)\n");
            w.write("overlay=on\n");
            w.write("# smallest buffer size class in KB (power of two)\n");
            w.write("minKb=64\n");
            w.write("# guard: on (default) | off - steps the mod down (orphan -> subdata -> off) if it is measurably slower than the game's own upload\n");
            w.write("guard=on\n");
            w.write("# guardMs: upload time per second above which the guard compares the mod with the game's own upload (default 250)\n");
            w.write("guardMs=250\n");
         } catch (Throwable t) {
            // optional
         }
      }
      String m = p.getProperty("mode", "orphan").trim().toLowerCase(Locale.ROOT);
      configuredMode = m.equals("off") ? MODE_OFF : m.equals("subdata") ? MODE_SUBDATA : MODE_ORPHAN;
      mode = configuredMode;
      overlayWanted = !p.getProperty("overlay", "on").trim().equalsIgnoreCase("off");
      Overlay.visible = overlayWanted && loadOverlayVisible();
      guardOn = !p.getProperty("guard", "on").trim().equalsIgnoreCase("off");
      try {
         guardLimitNs = Math.max(20, Math.min(900, Integer.parseInt(p.getProperty("guardMs", "250").trim()))) * 1_000_000L;
      } catch (NumberFormatException e) {
         guardLimitNs = 250_000_000L;
      }
      try {
         int kb = Integer.parseInt(p.getProperty("minKb", "64").trim());
         minBytes = Integer.highestOneBit(Math.max(4, Math.min(4096, kb))) * 1024;
      } catch (NumberFormatException e) {
         minBytes = 64 * 1024;
      }
      System.out.println("[VRAMSteady] 1.2.0 mode " + modeName() + ", size classes from " + (minBytes / 1024) + " KB, guard "
         + (guardOn ? "on (" + guardLimitNs / 1_000_000L + " ms/s)" : "off") + (broken ? " (inactive)" : ""));
   }

   private static File stateFile() {
      return new File(new File(System.getProperty("user.home"), "Zomboid"), "vramsteady.state");
   }

   /** The on-screen line is shown unless the player hid it with Ctrl+Shift+V earlier (remembered across restarts). */
   static boolean loadOverlayVisible() {
      File f = stateFile();
      if (!f.isFile()) return true;
      Properties st = new Properties();
      try (InputStream in = new FileInputStream(f)) {
         st.load(in);
      } catch (Throwable t) {
         return true;
      }
      return !st.getProperty("overlayVisible", "true").trim().equalsIgnoreCase("false");
   }

   static void saveOverlayVisible(boolean visible) {
      try (java.io.Writer w = new java.io.OutputStreamWriter(new java.io.FileOutputStream(stateFile()), java.nio.charset.StandardCharsets.UTF_8)) {
         w.write("# VRAM Steady remembers whether the on-screen line is shown (Ctrl+Shift+V). Delete this file to reset.\n");
         w.write("overlayVisible=" + visible + "\n");
      } catch (Throwable t) {
         // optional
      }
   }

   static int sizeClass(int n) {
      if (n <= minBytes) return minBytes;
      int c = Integer.highestOneBit(n - 1) << 1;
      return c < 0 ? n : c;
   }

   private static boolean gl15() {
      if (funcsKind == 0) {
         Object fn = FUNCS.get();
         if (fn == null) return false; // GL not set up yet, ask again next time
         funcsKind = GL15_FUNCS.isInstance(fn) ? 1 : -1;
         if (funcsKind < 0) System.out.println("[VRAMSteady] buffer functions are " + fn.getClass().getName() + ", leaving uploads to the game");
      }
      return funcsKind > 0;
   }

   /**
    * Replaces GLVertexBufferObject.bufferData(ByteBuffer). Returns true when it uploaded the data itself (the stock
    * body is skipped), false to let the stock body run (mode off, ARB path, empty data, guard sample, anything
    * unexpected).
    */
   public static boolean bufferData(Object self, ByteBuffer data) {
      if (mode == MODE_OFF || broken || data == null || !gl15()) {
         passed++;
         return false;
      }
      int n = data.remaining();
      if (n <= 0) {
         passed++;
         return false;
      }
      if (sampling) {
         // guard comparison: let the stock upload run and time it (afterStock)
         stockPending = true;
         stockT0 = System.nanoTime();
         return false;
      }
      long t0 = System.nanoTime();
      try {
         int type = (int) TYPE.get(self);
         int usage = (int) USAGE.get(self);
         int id = (int) ID.get(self);
         int cls = sizeClass(n);
         Integer cap = capacity.get(id);
         if (cap == null || cap < n || cap != cls && mode == MODE_ORPHAN) {
            // first upload, a batch larger than the storage, or (orphan mode) a different size class: new storage
            GL15.glBufferData(type, (long) cls, usage);
            capacity.put(id, cls);
            reallocs++;
            totalReallocs++;
         } else if (mode == MODE_ORPHAN) {
            GL15.glBufferData(type, (long) cap, usage); // same size, no data: the driver recycles the block
         }
         GL15.glBufferSubData(type, 0L, data);
         calls++;
         totalCalls++;
         bytes += n;
      } catch (Throwable t) {
         broken = true;
         capacity.clear();
         System.out.println("[VRAMSteady] upload failed, back to the stock upload: " + t);
         return false;
      }
      long now = System.nanoTime();
      guard(now, now - t0);
      if (now - lastLog > 60_000_000_000L) {
         lastLog = now;
         System.out.println("[VRAMSteady] last minute: " + calls + " uploads, " + (bytes >> 20) + " MiB, " + reallocs
            + " storage changes, " + passed + " left to stock, " + capacity.size() + " buffers, mode " + modeName()
            + String.format(Locale.ROOT, ", cost %.0f ms/s", costMsPerSec));
         calls = bytes = reallocs = passed = 0;
      }
      return true;
   }

   /** Runs after GLVertexBufferObject.bufferData returns (also when our path skipped the body). */
   public static void afterStock() {
      if (!stockPending) return;
      stockPending = false;
      long now = System.nanoTime();
      stockNs += now - stockT0;
      stockCalls++;
      long span = now - sampleStart;
      if (span >= 500_000_000L && stockCalls >= 200 || span >= 3_000_000_000L) finishSample(now);
   }

   /** Once a second: how much of that second did our uploads take? Too much twice in a row starts a comparison. */
   private static void guard(long now, long cost) {
      winCost += cost;
      winCalls++;
      long span = now - winStart;
      if (span < 1_000_000_000L) return;
      if (span > 5_000_000_000L) {
         // loading screen, pause or alt-tab: this window says nothing about the steady state
         winStart = now;
         winCost = winCalls = 0;
         overWindows = 0;
         return;
      }
      double perSec = winCost * 1e9 / span;
      costMsPerSec = perSec / 1e6;
      double perCall = winCalls > 0 ? (double) winCost / winCalls : 0;
      lastOursNsPerCall = perCall;
      if (guardOn && perSec > guardLimitNs && now >= nextCheck) {
         if (++overWindows >= 2) {
            overWindows = 0;
            startSample(now, perCall);
         }
      } else {
         overWindows = 0;
      }
      winStart = now;
      winCost = winCalls = 0;
   }

   private static void startSample(long now, double oursPerCall) {
      oursPerCallAtSample = oursPerCall;
      stockNs = stockCalls = 0;
      sampleStart = now;
      sampling = true;
      System.out.println("[VRAMSteady] guard: uploads took " + Math.round(costMsPerSec) + " ms in the last second ("
         + Math.round(oursPerCall) + " ns each, mode " + modeName() + "), timing the game's own upload for comparison");
   }

   private static void finishSample(long now) {
      sampling = false;
      // the stock upload re-created the storage at exact sizes: our size bookkeeping is stale now
      capacity.clear();
      winStart = now;
      winCost = winCalls = 0;
      double stockPerCall = stockCalls > 0 ? (double) stockNs / stockCalls : 0;
      lastStockNsPerCall = stockPerCall;
      double ours = oursPerCallAtSample;
      boolean slower = stockCalls > 0 && ours > stockPerCall * SLOWER_FACTOR && ours - stockPerCall > SLOWER_MARGIN_NS;
      String cmp = Math.round(ours) + " ns per upload with the mod vs " + Math.round(stockPerCall) + " ns stock (" + stockCalls + " samples)";
      if (!slower) {
         // the time goes into the draw volume itself (high FPS, busy scene), the game would spend it anyway
         nextCheck = now + 60_000_000_000L;
         System.out.println("[VRAMSteady] guard: " + cmp + " -> not slower than the game, staying in mode " + modeName());
         return;
      }
      if (mode == MODE_ORPHAN) {
         mode = MODE_SUBDATA;
         stepped = true;
         nextCheck = now + 10_000_000_000L;
         System.out.println("[VRAMSteady] guard: " + cmp + " -> trying mode subdata");
      } else {
         mode = MODE_OFF;
         tripped = true;
         System.out.println("[VRAMSteady] guard: " + cmp + " -> switching to the stock upload for this session");
      }
   }

   /** A deleted buffer name may come back for another buffer: forget its size. */
   public static void forget(Object self) {
      try {
         if (ID != null) capacity.remove((int) ID.get(self));
      } catch (Throwable t) {
         // ignore
      }
   }
}
