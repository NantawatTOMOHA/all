package viewpoint.diagnostic;

import java.lang.instrument.Instrumentation;
import java.lang.instrument.ClassFileTransformer;
import java.security.ProtectionDomain;

/** Minimal Java-agent bootstrap. Observes class definitions; does not rewrite bytecode. */
public final class RootCauseAgent {
    private RootCauseAgent() {}
    public static void premain(String args, Instrumentation instrumentation) {
        EvidenceLog.initialize();
        EvidenceLog.event("AGENT_START", "CONFIRMED", "javaVersion", System.getProperty("java.version"),
                "vm", System.getProperty("java.vm.name"), "args", args == null ? "" : args);
        instrumentation.addTransformer(new ClassFileTransformer() {
            @Override
            public byte[] transform(Module module, ClassLoader loader, String className,
                                    Class<?> classBeingRedefined, ProtectionDomain domain, byte[] bytes) {
                if (className != null && (className.startsWith("zombie/") || className.toLowerCase().contains("viewpoint"))) {
                    EvidenceLog.event("CLASS_LOAD", "TRACE", "class", className.replace('/', '.'),
                            "loader", loader == null ? "bootstrap" : loader.getClass().getName(),
                            "source", domain == null || domain.getCodeSource() == null ? "" :
                                    String.valueOf(domain.getCodeSource().getLocation()));
                }
                return null;
            }
        }, true);
    }
}
