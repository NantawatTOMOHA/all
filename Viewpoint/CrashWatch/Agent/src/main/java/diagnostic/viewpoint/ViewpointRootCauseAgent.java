package diagnostic.viewpoint;

import java.io.IOException;
import java.lang.instrument.ClassFileTransformer;
import java.lang.instrument.Instrumentation;
import java.nio.file.*;
import java.time.Instant;
import java.util.concurrent.atomic.AtomicLong;
import org.objectweb.asm.*;

public final class ViewpointRootCauseAgent {
    private static final AtomicLong EVENTS = new AtomicLong();
    private static volatile Path output;

    public static void premain(String args, Instrumentation instrumentation) {
        String configured = args == null ? "" : args.trim();
        output = configured.isEmpty()
            ? Paths.get(System.getProperty("user.home"), "Zomboid", "ViewpointRootCauseRuntime.jsonl")
            : Paths.get(configured);
        RuntimeHooks.init(output);
        RuntimeHooks.log("agent_start", "java=" + System.getProperty("java.version")
            + "; pid=" + ProcessHandle.current().pid()
            + "; output=" + output.toAbsolutePath());
        instrumentation.addTransformer(new Transformer(), false);
    }

    static final class Transformer implements ClassFileTransformer {
        @Override
        public byte[] transform(Module module, ClassLoader loader, String className,
                                Class<?> classBeingRedefined,
                                java.security.ProtectionDomain domain, byte[] bytes) {
            if (className == null || !(className.equals("BakedPoses") || className.endsWith("/BakedPoses")))
                return null;
            try {
                ClassReader reader = new ClassReader(bytes);
                ClassWriter writer = new SafeClassWriter(reader,
                    ClassWriter.COMPUTE_FRAMES | ClassWriter.COMPUTE_MAXS);
                final boolean[] changed = { false };
                ClassVisitor visitor = new ClassVisitor(Opcodes.ASM9, writer) {
                    @Override public MethodVisitor visitMethod(int access, String name, String descriptor,
                                                               String signature, String[] exceptions) {
                        MethodVisitor mv = super.visitMethod(access, name, descriptor, signature, exceptions);
                        if (!"skinned".equals(name)) return mv;
                        return new MethodVisitor(Opcodes.ASM9, mv) {
                            @Override public void visitInsn(int opcode) {
                                if (opcode == Opcodes.IASTORE) {
                                    super.visitMethodInsn(Opcodes.INVOKESTATIC,
                                        "diagnostic/viewpoint/RuntimeHooks", "storeInt",
                                        "([III)V", false);
                                    changed[0] = true;
                                } else if (opcode == Opcodes.AASTORE) {
                                    super.visitMethodInsn(Opcodes.INVOKESTATIC,
                                        "diagnostic/viewpoint/RuntimeHooks", "storeRef",
                                        "([Ljava/lang/Object;ILjava/lang/Object;)V", false);
                                    changed[0] = true;
                                } else {
                                    super.visitInsn(opcode);
                                }
                            }
                        };
                    }
                };
                reader.accept(visitor, ClassReader.EXPAND_FRAMES);
                if (!changed[0]) {
                    RuntimeHooks.log("target_seen_no_array_store",
                        "class=" + className + "; loader=" + String.valueOf(loader));
                    return null;
                }
                RuntimeHooks.log("class_instrumented",
                    "class=" + className + "; method=skinned; stores=IASTORE,AASTORE");
                return writer.toByteArray();
            } catch (Throwable failure) {
                RuntimeHooks.log("instrumentation_error",
                    "class=" + className + "; error=" + failure);
                return null; // Never prevent the game from loading because diagnostics failed.
            }
        }
    }

    static final class SafeClassWriter extends ClassWriter {
        SafeClassWriter(ClassReader reader, int flags) { super(reader, flags); }
        @Override protected String getCommonSuperClass(String a, String b) {
            if (a.equals(b)) return a;
            return "java/lang/Object";
        }
    }
}
