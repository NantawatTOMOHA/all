package smartzoptimizer.szo;

import me.zed_0xff.zombie_buddy.Patch;

import zombie.iso.IsoWorld;
import zombie.iso.weather.ClimateManager;

import java.lang.reflect.Method;

@Patch(className = "zombie.iso.IsoWorld", methodName = "update", warmUp = true)
public class Patch_ZombieGroupManager {

    private static final int LOG_INTERVAL = 300;

    public static Method mGetWeatherPeriod = null;
    public static boolean cmMethodsReady = false;
    public static double lastProcessedStartTime = Double.MIN_VALUE;

    public static void ensureClimateManagerMethods(ClimateManager cm) {
        if (cmMethodsReady) return;
        try {
            mGetWeatherPeriod = cm.getClass().getMethod("getWeatherPeriod");
            WeatherPeriodAccessor.ensureFields();
            if (!WeatherPeriodAccessor.fieldsReady) return;
            cmMethodsReady = true;
            System.out.println("[SmartZOptimizer] ClimateManager hook ready.");
        } catch (Exception e) {
            System.err.println("[SmartZOptimizer] ensureClimateManagerMethods: " + e.getMessage());
        }
    }

    // Fix 1: lambdaではなくstaticメソッドで非同期処理
    public static void submitPrecompute(WeatherNoiseCache cache, double st, double dur) {
        Utils.saveExecutor.submit(new PrecomputeTask(cache, st, dur));
    }

    public static class PrecomputeTask implements Runnable {
        public final WeatherNoiseCache cache;
        public final double st;
        public final double dur;
        public PrecomputeTask(WeatherNoiseCache c, double s, double d) {
            this.cache = c; this.st = s; this.dur = d;
        }
        @Override public void run() {
            try { cache.precomputePeriod(st, dur, 0.5); }
            catch (Exception e) {
                System.err.println("[SmartZOptimizer] precomputePeriod: " + e.getMessage());
            }
        }
    }

    @Patch.OnEnter
    public static void onEnter() {
        // === ZombieLOD ===
        if (SmartZOptimizer.g_Enabled) {
            ZombieLODManager lod = SmartZOptimizer.getZombieLODManager();
            if (lod != null) {
                try { lod.tick(); }
                catch (Exception e) {
                    System.err.println("[SmartZOptimizer] tick: " + e.getMessage());
                }
                if (SmartZOptimizer.g_EnableMetrics
                        && lod.getFrameCounter() % LOG_INTERVAL == 0) {
                    System.out.printf(
                        "[SmartZOptimizer] LOD frame=%d total=%d lod0=%d lod1=%d%n",
                        lod.getFrameCounter(),
                        lod.getActive() + lod.getSkipped(),
                        lod.getLOD0(), lod.getLOD1());

                    if (Patch_WeatherFX.lastApplied) {
                        System.out.printf(
                            "[SmartZOptimizer] ParticleLOD frame=%d pct=%d rain=%d->%d snow=%d->%d fog=%d->%d cloud=%d->%d%n",
                            lod.getFrameCounter(),
                            Patch_WeatherFX.lastPercent,
                            Patch_WeatherFX.lastRainBefore,  Patch_WeatherFX.lastRainAfter,
                            Patch_WeatherFX.lastSnowBefore,  Patch_WeatherFX.lastSnowAfter,
                            Patch_WeatherFX.lastFogBefore,   Patch_WeatherFX.lastFogAfter,
                            Patch_WeatherFX.lastCloudBefore, Patch_WeatherFX.lastCloudAfter);
                        Patch_WeatherFX.lastApplied = false; // 次の間隔までリセット
                        Patch_WeatherFX.renderCallCount = 0;
                    } else {
                        System.out.printf(
                            "[SmartZOptimizer] ParticleLOD frame=%d not-applied (pct=%d enabled=%s fieldsReady=%s renderCalls=%d)%n",
                            lod.getFrameCounter(),
                            SmartZOptimizer.g_ParticlePercent,
                            SmartZOptimizer.g_Enabled,
                            Patch_WeatherFX.fieldsReady,
                            Patch_WeatherFX.renderCallCount);
                        Patch_WeatherFX.renderCallCount = 0;
                    }
                }
            }
        }

        // === OpenCL WeatherNoise ===
        if (!SmartZOptimizer.g_OpenCLEnabled) return;
        WeatherNoiseCache cache = SmartZOptimizer.getWeatherNoiseCache();
        if (cache == null || !cache.isPermReady()) return;

        try {
            IsoWorld world = IsoWorld.instance;
            if (world == null) return;
            ClimateManager cm = world.getClimateManager();
            if (cm == null) return;

            ensureClimateManagerMethods(cm);
            if (!cmMethodsReady || mGetWeatherPeriod == null) return;

            Object wp = mGetWeatherPeriod.invoke(cm);
            if (wp == null) return;

            double startTime = WeatherPeriodAccessor.f_startTime.getDouble(wp);
            double duration  = (double) WeatherPeriodAccessor.m_getDuration.invoke(wp);
            if (duration <= 0.0 || startTime <= 0.0) return;
            if (startTime == lastProcessedStartTime) return;

            lastProcessedStartTime = startTime;
            submitPrecompute(cache, startTime, duration);

        } catch (Exception e) {
            System.err.println("[SmartZOptimizer] WeatherNoise: " + e.getMessage());
        }
    }
}
