package smartzoptimizer.szo;

import me.zed_0xff.zombie_buddy.Accessor;
import me.zed_0xff.zombie_buddy.Patch;

import java.lang.reflect.Field;

@Patch(className = "zombie.iso.weather.fx.IsoWeatherFX", methodName = "render",
       warmUp = true)
public class Patch_WeatherFX {

    public static final Field fRainParticles;
    public static final Field fSnowParticles;
    public static final Field fFogParticles;
    public static final Field fCloudParticles;
    public static final Field fParticlesToRender;
    public static final boolean fieldsReady;

    // Metrics: snapshot of the most recent frame where LOD was applied.
    // Read by Patch_ZombieGroupManager's periodic metrics printer.
    public static volatile int lastRainBefore, lastRainAfter;
    public static volatile int lastSnowBefore, lastSnowAfter;
    public static volatile int lastFogBefore,  lastFogAfter;
    public static volatile int lastCloudBefore, lastCloudAfter;
    public static volatile int lastPercent     = 100;
    public static volatile boolean lastApplied = false;

    static {
        Field rain = null, snow = null, fog = null, cloud = null, ptr = null;
        boolean ok = false;
        try {
            Class<?> fxCls = Class.forName("zombie.iso.weather.fx.IsoWeatherFX");
            Class<?> prCls = Class.forName("zombie.iso.weather.fx.ParticleRectangle");
            rain  = Accessor.findField(fxCls, "rainParticles");
            snow  = Accessor.findField(fxCls, "snowParticles");
            fog   = Accessor.findField(fxCls, "fogParticles");
            cloud = Accessor.findField(fxCls, "cloudParticles");
            ptr   = Accessor.findField(prCls, "particlesToRender");
            // Ensure access; Accessor.findField does not guarantee setAccessible(true).
            for (Field f : new Field[]{rain, snow, fog, cloud, ptr}) {
                if (f != null) f.setAccessible(true);
            }
            ok = (rain != null && snow != null && fog != null && cloud != null && ptr != null);
            if (ok) System.out.println("[SmartZOptimizer] WeatherFX LOD: fields ready.");
            else    System.err.println("[SmartZOptimizer] WeatherFX LOD: one or more fields missing: "
                    + " rain="  + (rain  != null)
                    + " snow="  + (snow  != null)
                    + " fog="   + (fog   != null)
                    + " cloud=" + (cloud != null)
                    + " ptr="   + (ptr   != null));
        } catch (Exception e) {
            System.err.println("[SmartZOptimizer] WeatherFX LOD fields: " + e);
        }
        fRainParticles     = rain;
        fSnowParticles     = snow;
        fFogParticles      = fog;
        fCloudParticles    = cloud;
        fParticlesToRender = ptr;
        fieldsReady        = ok;
    }

    // First exception seen in onEnter (if any). Printed once; subsequent identical errors are silent.
    private static volatile boolean exceptionLogged = false;

    // Diagnostic: count how many times render() was called since last LOD metrics print.
    public static volatile int renderCallCount = 0;

    @Patch.OnEnter
    public static void onEnter(@Patch.This Object selfObj) {
        renderCallCount++;
        if (!SmartZOptimizer.g_Enabled || !fieldsReady) return;

        int pct = SmartZOptimizer.g_ParticlePercent;
        if (pct >= 100) return;

        float factor = pct / 100f;
        boolean metrics = SmartZOptimizer.g_EnableMetrics;
        int[] beforeAfter = metrics ? new int[8] : null;   // r0,r1,s0,s1,f0,f1,c0,c1
        boolean anyApplied = false;

        try {
            Field[] fs = {fRainParticles, fSnowParticles, fFogParticles, fCloudParticles};
            for (int i = 0; i < fs.length; i++) {
                Object pr = fs[i].get(selfObj);
                if (pr == null) continue;
                int current = fParticlesToRender.getInt(pr);
                if (current <= 0) continue;
                int next = Math.max(1, (int)(current * factor));
                fParticlesToRender.setInt(pr, next);
                anyApplied = true;
                if (metrics) {
                    beforeAfter[i * 2]     = current;
                    beforeAfter[i * 2 + 1] = next;
                }
            }
            if (metrics && anyApplied) {
                lastRainBefore  = beforeAfter[0]; lastRainAfter  = beforeAfter[1];
                lastSnowBefore  = beforeAfter[2]; lastSnowAfter  = beforeAfter[3];
                lastFogBefore   = beforeAfter[4]; lastFogAfter   = beforeAfter[5];
                lastCloudBefore = beforeAfter[6]; lastCloudAfter = beforeAfter[7];
                lastPercent     = pct;
                lastApplied     = true;
            }
        } catch (Exception e) {
            if (!exceptionLogged) {
                exceptionLogged = true;
                System.err.println("[SmartZOptimizer] WeatherFX onEnter error (first occurrence): " + e);
                e.printStackTrace();
            }
        }
    }
}
