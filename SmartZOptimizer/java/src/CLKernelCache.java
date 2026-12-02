package smartzoptimizer.szo;

import java.io.InputStream;
import java.nio.charset.StandardCharsets;
import java.util.concurrent.atomic.AtomicBoolean;

import static org.lwjgl.opencl.CL10.*;

public class CLKernelCache implements AutoCloseable {

    public static final String K_WEATHER_NOISE_2D   = "weather_noise_batch_2d";
    public static final String K_WEATHER_NOISE_3D   = "weather_noise_batch_3d";
    public static final String K_WEATHER_TIMESERIES = "weather_period_timeseries";

    private final OpenCLDevice device;
    private long programWeather = 0;

    public long kWeatherNoise2d    = 0;
    public long kWeatherNoise3d    = 0;
    public long kWeatherTimeseries = 0;

    private final AtomicBoolean ready = new AtomicBoolean(false);

    public CLKernelCache(OpenCLDevice device) {
        this.device = device;
    }

    public boolean init() {
        String weatherSrc = loadKernelSource("pz_weather_noise.cl");
        if (weatherSrc == null) {
            System.err.println("[SmartZOptimizer] pz_weather_noise.cl not found.");
            return false;
        }

        // オプションはOpenCLDevice.buildProgram側で付与
        programWeather = device.buildProgram(weatherSrc, null);
        if (programWeather == 0) {
            System.err.println("[SmartZOptimizer] Weather kernel build failed.");
            return false;
        }

        kWeatherNoise2d    = device.createKernel(programWeather, K_WEATHER_NOISE_2D);
        kWeatherNoise3d    = device.createKernel(programWeather, K_WEATHER_NOISE_3D);
        kWeatherTimeseries = device.createKernel(programWeather, K_WEATHER_TIMESERIES);

        boolean hasAny = kWeatherNoise2d != 0 || kWeatherTimeseries != 0;
        if (!hasAny) {
            System.err.println("[SmartZOptimizer] No kernels compiled successfully.");
            return false;
        }

        System.out.println("[SmartZOptimizer] Kernels ready: "
                + "2d=" + kWeatherNoise2d
                + " 3d=" + kWeatherNoise3d
                + " ts=" + kWeatherTimeseries);
        ready.set(true);
        return true;
    }

    public boolean isReady() { return ready.get(); }

    private static String loadKernelSource(String filename) {
        String path = "/clsources/" + filename;
        try (InputStream is = CLKernelCache.class.getResourceAsStream(path)) {
            if (is != null) return new String(is.readAllBytes(), StandardCharsets.UTF_8);
            ClassLoader cl = Thread.currentThread().getContextClassLoader();
            if (cl == null) return null;
            try (InputStream is2 = cl.getResourceAsStream("clsources/" + filename)) {
                if (is2 == null) return null;
                return new String(is2.readAllBytes(), StandardCharsets.UTF_8);
            }
        } catch (Exception e) {
            System.err.println("[SmartZOptimizer] Kernel load error: " + e.getMessage());
            return null;
        }
    }

    @Override
    public void close() {
        ready.set(false);
        long[] kernels = {kWeatherNoise2d, kWeatherNoise3d, kWeatherTimeseries};
        for (long k : kernels) if (k != 0) clReleaseKernel(k);
        kWeatherNoise2d = kWeatherNoise3d = kWeatherTimeseries = 0;
        if (programWeather != 0) { clReleaseProgram(programWeather); programWeather = 0; }
    }
}
