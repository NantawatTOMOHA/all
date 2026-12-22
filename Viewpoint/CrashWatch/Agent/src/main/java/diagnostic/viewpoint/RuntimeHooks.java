package diagnostic.viewpoint;

import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.*;
import java.time.Instant;

public final class RuntimeHooks {
    private static volatile Path file;
    private static final Object LOCK = new Object();
    private RuntimeHooks() {}

    static void init(Path path) {
        file = path;
        try {
            Path parent = path.toAbsolutePath().getParent();
            if (parent != null) Files.createDirectories(parent);
        } catch (IOException e) {
            System.err.println("[ViewpointRootCause] Cannot create report directory: " + e);
        }
    }

    public static void storeInt(int[] array, int index, int value) {
        try {
            array[index] = value;
        } catch (ArrayIndexOutOfBoundsException | NullPointerException ex) {
            logArrayFailure("IASTORE", array == null ? -1 : array.length, index,
                Integer.toString(value), ex);
            throw ex;
        }
    }

    public static void storeRef(Object[] array, int index, Object value) {
        try {
            array[index] = value;
        } catch (ArrayIndexOutOfBoundsException | NullPointerException ex) {
            logArrayFailure("AASTORE", array == null ? -1 : array.length, index,
                value == null ? "null" : value.getClass().getName() + "@" +
                    Integer.toHexString(System.identityHashCode(value)), ex);
            throw ex;
        }
    }

    private static void logArrayFailure(String opcode, int capacity, int index,
                                        String value, RuntimeException ex) {
        StringBuilder stack = new StringBuilder();
        for (StackTraceElement frame : ex.getStackTrace()) {
            if (stack.length() > 0) stack.append(" <- ");
            stack.append(frame.getClassName()).append('.').append(frame.getMethodName())
                .append(':').append(frame.getLineNumber());
            if (stack.length() > 5000) break;
        }
        log("array_store_failure",
            "opcode=" + opcode + "; capacity=" + capacity + "; index=" + index +
            "; value=" + value + "; exception=" + ex.getClass().getName() +
            "; thread=" + Thread.currentThread().getName() +
            "; threadId=" + Thread.currentThread().threadId() +
            "; stack=" + stack);
    }

    static void log(String event, String details) {
        Path target = file;
        String line = "{\"time\":\"" + Instant.now() + "\",\"event\":\"" +
            escape(event) + "\",\"details\":\"" + escape(details) + "\"}" +
            System.lineSeparator();
        if (target == null) {
            System.err.print("[ViewpointRootCause] " + line);
            return;
        }
        synchronized (LOCK) {
            try {
                Files.writeString(target, line, StandardCharsets.UTF_8,
                    StandardOpenOption.CREATE, StandardOpenOption.WRITE, StandardOpenOption.APPEND);
            } catch (IOException e) {
                System.err.println("[ViewpointRootCause] Report write failed: " + e);
            }
        }
    }

    private static String escape(String value) {
        return value.replace("\\", "\\\\").replace("\"", "\\\"")
            .replace("\r", "\\r").replace("\n", "\\n").replace("\t", "\\t");
    }
}
