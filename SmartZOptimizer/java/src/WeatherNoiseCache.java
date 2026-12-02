package smartzoptimizer.szo;

import org.lwjgl.PointerBuffer;
import org.lwjgl.system.MemoryStack;
import org.lwjgl.system.MemoryUtil;

import java.nio.*;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.atomic.AtomicBoolean;

import static org.lwjgl.opencl.CL10.*;

public class WeatherNoiseCache implements AutoCloseable {

    private static final int TIMESERIES_STEPS  = 2048;
    private static final int MAX_CACHED_PERIODS = 4;

    // ── PeriodCache ───────────────────────────────────────────────────────────

    private static class PeriodCache {
        final double startTime;
        final double timeStep;
        final float[] values;
        volatile long lastAccessTime;

        PeriodCache(double startTime, double timeStep, float[] values) {
            this.startTime      = startTime;
            this.timeStep       = timeStep;
            this.values         = values;
            this.lastAccessTime = System.nanoTime();
        }
        float get(double worldTime) {
            lastAccessTime = System.nanoTime();
            double relTime = worldTime - startTime;
            if (relTime <= 0.0) return values[0];
            double fracIdx = relTime / timeStep;
            int lo = (int) fracIdx;
            if (lo >= values.length - 1) return values[values.length - 1];
            // lo+1 は lo < values.length-1 が保証されているので安全
            float alpha = (float)(fracIdx - lo);
            return values[lo] * (1f - alpha) + values[lo + 1] * alpha;
        }
    }

    // ── fields ────────────────────────────────────────────────────────────────

    private final OpenCLDevice  device;
    private final CLKernelCache kernels;

    private long permBuf      = 0;
    private long permMod12Buf = 0;
    private final AtomicBoolean permUploaded = new AtomicBoolean(false);
    public final ConcurrentHashMap<Long, PeriodCache> periodCaches
            = new ConcurrentHashMap<>(MAX_CACHED_PERIODS);
    private final Object evictLock = new Object();

    // ad-hoc 2D/3D キャッシュ
    private final ConcurrentHashMap<Long, Float> noiseCache2d = new ConcurrentHashMap<>(4096);
    private final ConcurrentHashMap<Long, Float> noiseCache3d = new ConcurrentHashMap<>(4096);

    // ── constructor ───────────────────────────────────────────────────────────

    public WeatherNoiseCache(OpenCLDevice device, CLKernelCache kernels) {
        this.device  = device;
        this.kernels = kernels;
    }

    // ── perm upload ───────────────────────────────────────────────────────────

    public boolean uploadPermTables(short[] perm, short[] permMod12) {
        if (permUploaded.getAndSet(true)) return true;
        if (perm == null || permMod12 == null || perm.length < 256) return false;

        int len = Math.min(perm.length, 512);
        ByteBuffer pb  = null;
        ByteBuffer pmb = null;
        long newPermBuf      = 0;
        long newPermMod12Buf = 0;

        try {
            pb  = MemoryUtil.memAlloc(len * 2);
            pmb = MemoryUtil.memAlloc(len * 2);
            for (int i = 0; i < len; i++) {
                pb.putShort(perm[i]);
                pmb.putShort(permMod12[i]);
            }
            pb.flip();
            pmb.flip();

            try (MemoryStack stack = MemoryStack.stackPush()) {
                IntBuffer err = stack.mallocInt(1);

                newPermBuf = clCreateBuffer(device.getContext(),
                        CL_MEM_READ_ONLY | CL_MEM_COPY_HOST_PTR, pb, err);
                if (err.get(0) != CL_SUCCESS || newPermBuf == 0) {
                    permUploaded.set(false);
                    return false;
                }
                newPermMod12Buf = clCreateBuffer(device.getContext(),
                        CL_MEM_READ_ONLY | CL_MEM_COPY_HOST_PTR, pmb, err);
                if (err.get(0) != CL_SUCCESS || newPermMod12Buf == 0) {
                    clReleaseMemObject(newPermBuf);
                    permUploaded.set(false);
                    return false;
                }
            }

            permBuf      = newPermBuf;
            permMod12Buf = newPermMod12Buf;
            System.out.println("[SmartZOptimizer] Simplex perm tables uploaded.");
            return true;

        } catch (Exception e) {
            if (newPermBuf      != 0) clReleaseMemObject(newPermBuf);
            if (newPermMod12Buf != 0) clReleaseMemObject(newPermMod12Buf);
            permUploaded.set(false);
            return false;
        } finally {
            if (pb  != null) MemoryUtil.memFree(pb);
            if (pmb != null) MemoryUtil.memFree(pmb);
        }
    }

    public boolean isPermReady() {
        return permUploaded.get() && permBuf != 0 && permMod12Buf != 0;
    }

    // ── weather period pre-computation ────────────────────────────────────────

    public void precomputePeriod(double startTime, double duration, double noiseX) {
        if (!isPermReady() || !kernels.isReady() || kernels.kWeatherTimeseries == 0) return;

        long key = Double.doubleToLongBits(startTime);
        synchronized (evictLock) {
            if (periodCaches.containsKey(key)) return;
            if (periodCaches.size() >= MAX_CACHED_PERIODS) {
                long oldestKey = -1;
                long oldestTime = Long.MAX_VALUE;
                for (var entry : periodCaches.entrySet()) {
                    if (entry.getValue().lastAccessTime < oldestTime) {
                        oldestTime = entry.getValue().lastAccessTime;
                        oldestKey  = entry.getKey();
                    }
                }
                if (oldestKey != -1) periodCaches.remove(oldestKey);
            }
        }

        double timeStep = duration / (double)(TIMESERIES_STEPS - 1);
        float[] results = dispatchTimeseries(startTime, timeStep, noiseX, TIMESERIES_STEPS);
        if (results == null) return;

        periodCaches.put(key, new PeriodCache(startTime, timeStep, results));
        if (SmartZOptimizer.g_EnableMetrics)
            System.out.printf("[SmartZOptimizer] WeatherPeriod cached: start=%.2f dur=%.2f%n",
                    startTime, duration);
    }

    public Float getCachedWeatherNoise(double startTime, double worldTime) {
        long key = Double.doubleToLongBits(startTime);
        PeriodCache pc = periodCaches.get(key);
        return pc == null ? null : pc.get(worldTime);
    }

    // ── ad-hoc noise ──────────────────────────────────────────────────────────

    public Float getNoise2d(double x, double y) {
        long key = ((long) Float.floatToIntBits((float) x) << 32)
                 | (Integer.toUnsignedLong(Float.floatToIntBits((float) y)));
        return noiseCache2d.get(key);
    }

    public void putNoise2d(double x, double y, float value) {
        long key = ((long) Float.floatToIntBits((float) x) << 32)
                 | (Integer.toUnsignedLong(Float.floatToIntBits((float) y)));
        noiseCache2d.put(key, value);
        if (noiseCache2d.size() > 8192) noiseCache2d.clear();
    }

    public Float getNoise3d(double x, double y, double z) {
        long key = (((long) Float.floatToIntBits((float) x) << 32)
                 | (Integer.toUnsignedLong(Float.floatToIntBits((float) y))))
                 ^ ((long) Float.floatToIntBits((float) z) * 1000003L);
        return noiseCache3d.get(key);
    }

    public void putNoise3d(double x, double y, double z, float value) {
        long key = (((long) Float.floatToIntBits((float) x) << 32)
                 | (Integer.toUnsignedLong(Float.floatToIntBits((float) y))))
                 ^ ((long) Float.floatToIntBits((float) z) * 1000003L);
        noiseCache3d.put(key, value);
        if (noiseCache3d.size() > 8192) noiseCache3d.clear();
    }

    // ── GPU dispatch ──────────────────────────────────────────────────────────

    private float[] dispatchTimeseries(double timeStart, double timeStep,
                                       double noiseX, int steps) {
        long outBuf = 0;
        FloatBuffer result = null;
        try (MemoryStack stack = MemoryStack.stackPush()) {
            IntBuffer err = stack.mallocInt(1);

            outBuf = clCreateBuffer(device.getContext(),
                    CL_MEM_WRITE_ONLY, (long) steps * Float.BYTES, err);
            if (err.get(0) != CL_SUCCESS) return null;

            long k = kernels.kWeatherTimeseries;
            clSetKernelArg1p(k, 0, permBuf);
            clSetKernelArg1p(k, 1, permMod12Buf);
            clSetKernelArg1p(k, 2, outBuf);
            clSetKernelArg(k, 3, stack.doubles(timeStart));
            clSetKernelArg(k, 4, stack.doubles(timeStep));
            clSetKernelArg(k, 5, stack.doubles(noiseX));
            clSetKernelArg(k, 6, stack.ints(steps));

            try (OpenCLDevice.CommandQueueScope bq = device.queueScope()) {
                PointerBuffer global = stack.mallocPointer(1).put(0, steps);
                int e = clEnqueueNDRangeKernel(bq.queue, k, 1,
                        null, global, null, null, null);
                if (e != CL_SUCCESS) return null;

                result = MemoryUtil.memAllocFloat(steps);
                e = clEnqueueReadBuffer(bq.queue, outBuf, true, 0, result, null, null);
                if (e != CL_SUCCESS) return null;

                float[] out = new float[steps];
                result.get(out);
                return out;
            }
        } catch (Exception e) {
            System.err.println("[SmartZOptimizer] dispatchTimeseries: " + e.getMessage());
            return null;
        } finally {
            if (outBuf != 0) clReleaseMemObject(outBuf);
            if (result != null) MemoryUtil.memFree(result);
        }
    }

    // ── AutoCloseable ─────────────────────────────────────────────────────────

    @Override
    public void close() {
        periodCaches.clear();
        noiseCache2d.clear();
        noiseCache3d.clear();
        if (permBuf      != 0) { clReleaseMemObject(permBuf);      permBuf      = 0; }
        if (permMod12Buf != 0) { clReleaseMemObject(permMod12Buf); permMod12Buf = 0; }
        permUploaded.set(false);
    }
}
