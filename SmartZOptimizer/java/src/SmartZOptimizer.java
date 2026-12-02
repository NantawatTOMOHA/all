package smartzoptimizer.szo;

import me.zed_0xff.zombie_buddy.Exposer;

import java.lang.reflect.Field;

@Exposer.LuaClass
public class SmartZOptimizer {

    // Zombie LOD
    public static boolean g_Enabled       = false;
    public static boolean g_EnableMetrics = false;
    // Experimental: stagger only non-alerted, non-running targeted zombies in pathing states.
    public static boolean g_ActiveChaseLOD = false;

    // OpenCL / Particle LOD
    public static boolean g_OpenCLEnabled  = false;
    public static int     g_OpenCLWorkItems = 256;
    public static int     g_ParticlePercent = 100;

    // ── 案3-Y: zombieLODManager フィールド廃止 ─────────────────────────
    // ZombieLODManager.INSTANCE をそのまま参照するため不要
    private static volatile WeatherNoiseCache weatherNoiseCache;

    // Zombie LOD
    public static void setEnabled(boolean b) {
        g_Enabled = b;
        // INSTANCE はクラスロード時に常に存在するため new 不要
        System.out.println("[SmartZOptimizer] Zombie LOD " + (b ? "enabled" : "disabled") + ".");
    }

    public static void setEnableMetrics(boolean b) { g_EnableMetrics = b; }

    public static void setActiveChaseLOD(boolean b) {
        g_ActiveChaseLOD = b;
        System.out.println("[SmartZOptimizer] Active chase LOD " + (b ? "enabled (experimental)" : "disabled") + ".");
    }

    // OpenCL
    public static void setOpenCLEnabled(boolean b) {
        g_OpenCLEnabled = b;
        if (b) {
            OpenCLService.initialize();
            if (OpenCLService.isAvailable())
                System.out.println("[SmartZOptimizer] OpenCL enabled — " + OpenCLService.getDeviceName());
            else
                System.out.println("[SmartZOptimizer] OpenCL not available.");
        } else {
            OpenCLService.shutdown();
        }
    }

    public static void setParticlePercent(int pct) {
        g_ParticlePercent = Math.max(50, Math.min(100, pct));
    }

    public static void setOpenCLWorkItems(int size) {
        g_OpenCLWorkItems = Math.max(1, Math.min(1024, size));
        OpenCLService.setWorkGroupSize(g_OpenCLWorkItems);
    }

    // OpenCL SimplexNoise perm テーブル取得
    static boolean uploadSimplexPermTables(WeatherNoiseCache cache) {
        try {
            Class<?> cls   = Class.forName("zombie.iso.weather." + "SimplexNoise");
            Field fPerm    = cls.getDeclaredField("perm");
            Field fPermMod = cls.getDeclaredField("permMod12");
            fPerm.setAccessible(true);
            fPermMod.setAccessible(true);
            return cache.uploadPermTables((short[]) fPerm.get(null),
                                          (short[]) fPermMod.get(null));
        } catch (Exception e) {
            System.err.println("[SmartZOptimizer] SimplexNoise perm extract: " + e.getMessage());
            return false;
        }
    }

    // ── 案3-Y: INSTANCE に一本化したアクセサ ───────────────────────────
    public static ZombieLODManager getZombieLODManager() {
        return ZombieLODManager.INSTANCE;
    }

    static void setWeatherNoiseCache(WeatherNoiseCache c)  { weatherNoiseCache = c; }
    public static WeatherNoiseCache getWeatherNoiseCache() { return weatherNoiseCache; }

    public static boolean isEnabled()          { return g_Enabled; }
    public static boolean isOpenCLAvailable()  { return OpenCLService.isAvailable(); }
    public static boolean isOpenCLEnabled()    { return g_OpenCLEnabled; }
    public static String  getOpenCLDeviceName(){ return OpenCLService.getDeviceName(); }
    public static int     getWeatherCacheSize() {
        WeatherNoiseCache c = weatherNoiseCache;
        return c == null ? 0 : c.periodCaches.size();
    }

    // ── 案3-Y: INSTANCE 直接参照（null チェック不要）────────────────────
    public static int getZombieLODActive() {
        return ZombieLODManager.INSTANCE.getActive();
    }
    public static int getZombieLODSkipped() {
        return ZombieLODManager.INSTANCE.getSkipped();
    }
}
