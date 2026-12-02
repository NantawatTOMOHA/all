package smartzoptimizer.szo;

import java.util.concurrent.atomic.AtomicBoolean;
import java.util.concurrent.atomic.AtomicInteger;
import static org.lwjgl.opencl.CL10.*;

public class OpenCLService {

    private static final AtomicBoolean initialized = new AtomicBoolean(false);
    private static final AtomicBoolean available   = new AtomicBoolean(false);

    private static final AtomicInteger computeCompleted = new AtomicInteger(0);

    private static volatile OpenCLDevice  clDevice;
    private static volatile CLKernelCache kernelCache;

        public static void initialize() {
        if (initialized.getAndSet(true)) return;

        try {
            clDevice = OpenCLDevice.selectBest();
            if (clDevice == null) { available.set(false); return; }

            kernelCache = new CLKernelCache(clDevice);
            boolean ok = false;
            try { ok = kernelCache.init(); }
            catch (Throwable t) {
                System.err.println("[SmartZOptimizer] Kernel init: " + t.getMessage());
            }

            if (!ok) {
                kernelCache.close(); kernelCache = null;
                clDevice.close();   clDevice    = null;
                available.set(false);
                return;
            }

            // WeatherNoiseCache
            WeatherNoiseCache wnc = new WeatherNoiseCache(clDevice, kernelCache);
            if (SmartZOptimizer.uploadSimplexPermTables(wnc)) {
                SmartZOptimizer.setWeatherNoiseCache(wnc);
                System.out.println("[SmartZOptimizer] WeatherNoiseCache ready.");
            } else {
                wnc.close();
            }

            available.set(true);
            System.out.println("[SmartZOptimizer] Ready — " + clDevice);

        } catch (Exception e) {
            System.err.println("[SmartZOptimizer] init error: " + e.getMessage());
            if (kernelCache != null) { kernelCache.close(); kernelCache = null; }
            if (clDevice    != null) { clDevice.close();    clDevice    = null; }
            available.set(false);
        }
    }

    public static void shutdown() {
        if (!initialized.getAndSet(false)) return;
        available.set(false);

        WeatherNoiseCache wnc = SmartZOptimizer.getWeatherNoiseCache();
        if (wnc != null) { wnc.close(); SmartZOptimizer.setWeatherNoiseCache(null); }
        if (kernelCache != null) { kernelCache.close(); kernelCache = null; }
        if (clDevice    != null) { clDevice.close();    clDevice    = null; }

        System.out.println("[SmartZOptimizer] Shut down.");
    }

    public static boolean isAvailable()     { return available.get(); }
    public static String  getDeviceName()   { return clDevice != null ? clDevice.deviceName   : "None"; }
    public static String  getPlatformName() { return clDevice != null ? clDevice.platformName : "None"; }
    public static void    setWorkGroupSize(int s) {
        SmartZOptimizer.g_OpenCLWorkItems = Math.max(1, Math.min(1024, s));
    }
    public static int     getWorkGroupSize() { return SmartZOptimizer.g_OpenCLWorkItems; }
}
