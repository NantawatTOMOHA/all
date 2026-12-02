package smartzoptimizer.szo;

import org.lwjgl.opencl.*;
import org.lwjgl.system.MemoryStack;
import org.lwjgl.system.MemoryUtil;
import org.lwjgl.PointerBuffer;

import java.nio.*;

import static org.lwjgl.opencl.CL10.*;
import static org.lwjgl.opencl.CL12.*;

public class OpenCLDevice implements AutoCloseable {

    /**
     * try-with-resources scope that wraps the device's shared command queue
     * and guarantees {@code clFinish} on close. Not a pool: borrowing always
     * returns the same underlying {@code cmdQueue}; the scope exists purely
     * to RAII-manage the completion-flush step.
     */
    public static class CommandQueueScope implements AutoCloseable {
        public final long queue;
        CommandQueueScope(long queue) {
            this.queue = queue;
        }
        @Override public void close() { clFinish(queue); }
    }

    private final long platform;
    private final long device;
    private final long context;
    private final long cmdQueue;

    public final String deviceName;
    public final String platformName;
    public final long   maxWorkGroupSize;

    private volatile boolean closed = false;

    private OpenCLDevice(long platform, long device, long context, long cmdQueue,
                         String deviceName, String platformName, long maxWorkGroupSize) {
        this.platform        = platform;
        this.device          = device;
        this.context         = context;
        this.cmdQueue        = cmdQueue;
        this.deviceName      = deviceName;
        this.platformName    = platformName;
        this.maxWorkGroupSize = maxWorkGroupSize;
    }
    public static OpenCLDevice selectBest() {
        try {
            CL.create();
        } catch (IllegalStateException e) {
            // already initialized
        } catch (Exception e) {
            System.err.println("[SmartZOptimizer] CL.create() failed: " + e.getMessage());
            return null;
        }

        try (MemoryStack stack = MemoryStack.stackPush()) {
            IntBuffer numPlatforms = stack.mallocInt(1);
            if (clGetPlatformIDs(null, numPlatforms) != CL_SUCCESS
                    || numPlatforms.get(0) == 0) {
                System.err.println("[SmartZOptimizer] No OpenCL platforms.");
                return null;
            }

            PointerBuffer platforms = stack.mallocPointer(numPlatforms.get(0));
            clGetPlatformIDs(platforms, (IntBuffer) null);

            OpenCLDevice best      = null;
            int          bestScore = -1;

            for (int pi = 0; pi < platforms.capacity(); pi++) {
                long   plat     = platforms.get(pi);
                String platName = getPlatformString(plat, CL_PLATFORM_NAME);

                // OpenCLOn12はスキップ（不安定）
                if (platName.contains("OpenCLOn12")) continue;

                for (int deviceType : new int[]{CL_DEVICE_TYPE_GPU, CL_DEVICE_TYPE_CPU}) {
                    IntBuffer numDevices = stack.mallocInt(1);
                    if (clGetDeviceIDs(plat, deviceType, null, numDevices) != CL_SUCCESS
                            || numDevices.get(0) == 0) continue;

                    PointerBuffer devices = stack.mallocPointer(numDevices.get(0));
                    if (clGetDeviceIDs(plat, deviceType, devices, (IntBuffer) null) != CL_SUCCESS)
                        continue;

                    for (int di = 0; di < devices.capacity(); di++) {
                        long dev = devices.get(di);
                        if (!isDeviceAvailable(dev)) continue;

                        String devName = getDeviceString(dev, CL_DEVICE_NAME);
                        long   wgSize  = getDeviceLong(dev, CL_DEVICE_MAX_WORK_GROUP_SIZE);

                        // スコア: GPU > CPU、NVIDIAは+50ボーナス（優先するが必須ではない）
                        int score = (deviceType == CL_DEVICE_TYPE_GPU ? 100 : 10)
                                  + (int) Math.min(wgSize, 1024)
                                  + (platName.contains("NVIDIA") ? 50 : 0);

                        if (score <= bestScore) continue;

                        // コンテキスト作成を試みる
                        IntBuffer errBuf = stack.mallocInt(1);
                        PointerBuffer props = stack.pointers(CL_CONTEXT_PLATFORM, plat, 0L);
                        long ctx = clCreateContextFromType(props, deviceType, null, 0L, errBuf);
                        if (errBuf.get(0) != CL_SUCCESS || ctx == MemoryUtil.NULL) continue;

                        long actualDev = getContextDevice(ctx);
                        if (actualDev == MemoryUtil.NULL) { clReleaseContext(ctx); continue; }

                        long queue = clCreateCommandQueue(ctx, actualDev, 0L, errBuf);
                        if (errBuf.get(0) != CL_SUCCESS || queue == MemoryUtil.NULL) {
                            clReleaseContext(ctx);
                            continue;
                        }

                        if (best != null) best.close();
                        best      = new OpenCLDevice(plat, actualDev, ctx, queue,
                                                     devName, platName, wgSize);
                        bestScore = score;
                        System.out.printf("[SmartZOptimizer] Candidate: %s / %s score=%d%n",
                                platName, devName, score);
                    }
                }
            }

            if (best != null)
                System.out.println("[SmartZOptimizer] Selected: " + best);
            return best;

        } catch (Exception e) {
            System.err.println("[SmartZOptimizer] Device enum error: " + e.getMessage());
            return null;
        }
    }

    public long buildProgram(String source, String buildOptions) {
        try (MemoryStack stack = MemoryStack.stackPush()) {
            IntBuffer errBuf = stack.mallocInt(1);
            long program = clCreateProgramWithSource(context, source, errBuf);
            if (errBuf.get(0) != CL_SUCCESS || program == 0) return 0;
            String opts = "-cl-std=CL1.2 -cl-fp32-correctly-rounded-divide-sqrt"
                        + (buildOptions != null ? " " + buildOptions : "");
            int err = clBuildProgram(program, device, opts, null, MemoryUtil.NULL);
            if (err != CL_SUCCESS) {
                System.err.println("[SmartZOptimizer] Build failed: " + err);
                System.err.println(getBuildLog(program));
                clReleaseProgram(program);
                return 0;
            }
            return program;
        }
    }

    public long createKernel(long program, String name) {
        try (MemoryStack stack = MemoryStack.stackPush()) {
            IntBuffer errBuf = stack.mallocInt(1);
            long kernel = clCreateKernel(program, name, errBuf);
            if (errBuf.get(0) != CL_SUCCESS || kernel == 0) {
                System.err.println("[SmartZOptimizer] createKernel('" + name + "') failed: " + errBuf.get(0));
                return 0;
            }
            return kernel;
        }
    }

    public CommandQueueScope queueScope() { return new CommandQueueScope(cmdQueue); }
    public long createBufferFromBytes(byte[] data, long flags) {
        ByteBuffer buf = null;
        try (MemoryStack stack = MemoryStack.stackPush()) {
            buf = MemoryUtil.memAlloc(data.length);
            buf.put(data).flip();
            IntBuffer errBuf = stack.mallocInt(1);
            long mem = clCreateBuffer(context, flags | CL_MEM_COPY_HOST_PTR, buf, errBuf);
            if (errBuf.get(0) != CL_SUCCESS) {
                System.err.println("[SmartZOptimizer] createBuffer failed: " + errBuf.get(0));
                return 0;
            }
            return mem;
        } finally {
            if (buf != null) MemoryUtil.memFree(buf);
        }
    }

    public long createBuffer(long size, long flags) {
        try (MemoryStack stack = MemoryStack.stackPush()) {
            IntBuffer errBuf = stack.mallocInt(1);
            long mem = clCreateBuffer(context, flags, size, errBuf);
            if (errBuf.get(0) != CL_SUCCESS) return 0;
            return mem;
        }
    }

    public long getContext()  { return context;  }
    public long getDevice()   { return device;   }
    public long getPlatform() { return platform; }

    @Override
    public void close() {
        if (closed) return;
        closed = true;
        clReleaseCommandQueue(cmdQueue);
        clReleaseContext(context);
    }

    private static String getPlatformString(long platform, int param) {
        try (MemoryStack stack = MemoryStack.stackPush()) {
            PointerBuffer size = stack.mallocPointer(1);
            clGetPlatformInfo(platform, param, (ByteBuffer) null, size);
            if (size.get(0) <= 0) return "";
            ByteBuffer buf = stack.malloc((int) size.get(0));
            clGetPlatformInfo(platform, param, buf, null);
            byte[] bytes = new byte[buf.limit() - 1];
            buf.get(bytes);
            return new String(bytes).trim();
        }
    }

    private static String getDeviceString(long device, int param) {
        try (MemoryStack stack = MemoryStack.stackPush()) {
            PointerBuffer size = stack.mallocPointer(1);
            clGetDeviceInfo(device, param, (ByteBuffer) null, size);
            if (size.get(0) <= 0) return "";
            ByteBuffer buf = stack.malloc((int) size.get(0));
            clGetDeviceInfo(device, param, buf, null);
            byte[] bytes = new byte[buf.limit() - 1];
            buf.get(bytes);
            return new String(bytes).trim();
        }
    }

    private static long getDeviceLong(long device, int param) {
        try (MemoryStack stack = MemoryStack.stackPush()) {
            LongBuffer val = stack.mallocLong(1);
            clGetDeviceInfo(device, param, val, null);
            return val.get(0);
        }
    }

    private static boolean isDeviceAvailable(long device) {
        try (MemoryStack stack = MemoryStack.stackPush()) {
            IntBuffer val = stack.mallocInt(1);
            clGetDeviceInfo(device, CL_DEVICE_AVAILABLE, val, null);
            return val.get(0) == CL_TRUE;
        }
    }

    private static long getContextDevice(long context) {
        try (MemoryStack stack = MemoryStack.stackPush()) {
            PointerBuffer size = stack.mallocPointer(1);
            if (CL10.clGetContextInfo(context, CL_CONTEXT_DEVICES, (PointerBuffer) null, size)
                    != CL_SUCCESS || size.get(0) == 0) return MemoryUtil.NULL;
            PointerBuffer devs = stack.mallocPointer((int)(size.get(0) / 8));
            if (CL10.clGetContextInfo(context, CL_CONTEXT_DEVICES, devs, null) != CL_SUCCESS)
                return MemoryUtil.NULL;
            return devs.get(0);
        }
    }

    private String getBuildLog(long program) {
        try (MemoryStack stack = MemoryStack.stackPush()) {
            PointerBuffer size = stack.mallocPointer(1);
            clGetProgramBuildInfo(program, device, CL_PROGRAM_BUILD_LOG, (ByteBuffer) null, size);
            if (size.get(0) <= 1) return "(empty)";
            ByteBuffer buf = MemoryUtil.memAlloc((int) size.get(0));
            try {
                clGetProgramBuildInfo(program, device, CL_PROGRAM_BUILD_LOG, buf, null);
                byte[] bytes = new byte[buf.limit() - 1];
                buf.get(bytes);
                return new String(bytes);
            } finally {
                MemoryUtil.memFree(buf);
            }
        }
    }

    @Override
    public String toString() {
        return "OpenCLDevice{platform='" + platformName + "', device='" + deviceName
                + "', maxWG=" + maxWorkGroupSize + "}";
    }
}
