package diagnostic.viewpoint;

import java.lang.instrument.ClassFileTransformer;
import java.lang.instrument.Instrumentation;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.util.jar.JarFile;
import org.objectweb.asm.*;

public final class ViewpointRootCauseAgent {
    // Keep the JarFile open for the lifetime of the JVM as required by the
    // Instrumentation bootstrap search API.
    private static JarFile agentJar;

    public static void premain(String args, Instrumentation instrumentation) {
        try {
            Path agentPath = Paths.get(ViewpointRootCauseAgent.class
                .getProtectionDomain().getCodeSource().getLocation().toURI());
            agentJar = new JarFile(agentPath.toFile());
            instrumentation.appendToBootstrapClassLoaderSearch(agentJar);
        } catch (Throwable failure) {
            System.err.println("[ViewpointRootCause] Bootstrap helper visibility setup failed: " + failure);
        }

        String configured = args == null ? "" : args.trim();
        Path output = configured.isEmpty()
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
                // Helper calls preserve the operand stack. Keep existing stack-map frames intact.
                ClassWriter writer = new ClassWriter(reader, ClassWriter.COMPUTE_MAXS);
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
                reader.accept(visitor, 0);
                if (!changed[0]) {
                    RuntimeHooks.log("target_seen_no_array_store",
                        "class=" + className + "; loader=" + String.valueOf(loader));
                    return null;
                }
                RuntimeHooks.log("class_instrumented",
                    "class=" + className + "; method=skinned; arrayStores=instrumented");
                return writer.toByteArray();
            } catch (Throwable failure) {
                RuntimeHooks.log("instrumentation_error",
                    "class=" + className + "; error=" + failure);
                return null;
            }
        }
    }
}
