package diagnostic.viewpoint;

import java.lang.instrument.ClassFileTransformer;
import java.lang.instrument.Instrumentation;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.util.jar.JarFile;
import org.objectweb.asm.*;

public final class ViewpointRootCauseAgent {
    private static JarFile agentJar;
    public static void premain(String args, Instrumentation instrumentation) {
        try {
            Path jar=Paths.get(ViewpointRootCauseAgent.class.getProtectionDomain().getCodeSource().getLocation().toURI());
            agentJar=new JarFile(jar.toFile());
            instrumentation.appendToBootstrapClassLoaderSearch(agentJar);
        } catch(Throwable failure) {
            System.err.println("[ViewpointRootCause] Bootstrap helper visibility setup failed: "+failure);
        }
        String configured=args==null?"":args.trim();
        Path output=configured.isEmpty()?Paths.get(System.getProperty("user.home"),"Zomboid","ViewpointRootCauseRuntime.jsonl"):Paths.get(configured);
        RuntimeHooks.init(output);
        RuntimeHooks.log("agent_start","java="+System.getProperty("java.version")+"; pid="+ProcessHandle.current().pid()+"; output="+output.toAbsolutePath());
        instrumentation.addTransformer(new Transformer(),false);
    }
    static final class Transformer implements ClassFileTransformer {
        @Override public byte[] transform(Module module,ClassLoader loader,String className,Class<?> redef,
                java.security.ProtectionDomain domain,byte[] bytes) {
            if(className==null||!className.equals("viewpoint/models/BakedPoses"))return null;
            try {
                ClassReader reader=new ClassReader(bytes);
                ClassWriter writer=new ClassWriter(reader,ClassWriter.COMPUTE_MAXS);
                final boolean[] changed={false};\n                final String[] targetDescriptor={"unknown"};
                ClassVisitor visitor=new ClassVisitor(Opcodes.ASM9,writer){
                    @Override public MethodVisitor visitMethod(int access,String name,String desc,String sig,String[] ex){
                        MethodVisitor mv=super.visitMethod(access,name,desc,sig,ex);
                        if(!"skinned".equals(name))return mv;
                        return new MethodVisitor(Opcodes.ASM9,mv){
                            @Override public void visitInsn(int op){
                                String method=null,descriptor=null;
                                switch(op){
                                    case Opcodes.IASTORE: method="storeInt"; descriptor="([III)V"; break;
                                    case Opcodes.BASTORE: method="storeByte"; descriptor="([BII)V"; break;
                                    case Opcodes.CASTORE: method="storeChar"; descriptor="([CII)V"; break;
                                    case Opcodes.SASTORE: method="storeShort"; descriptor="([SII)V"; break;
                                    case Opcodes.LASTORE: method="storeLong"; descriptor="([JIJ)V"; break;
                                    case Opcodes.FASTORE: method="storeFloat"; descriptor="([FIF)V"; break;
                                    case Opcodes.DASTORE: method="storeDouble"; descriptor="([DID)V"; break;
                                    case Opcodes.AASTORE: method="storeRef"; descriptor="([Ljava/lang/Object;ILjava/lang/Object;)V"; break;
                                    default: super.visitInsn(op); return;
                                }
                                super.visitMethodInsn(Opcodes.INVOKESTATIC,"diagnostic/viewpoint/RuntimeHooks",method,descriptor,false);
                                changed[0]=true;
                            }
                        };
                    }
                };
                reader.accept(visitor,0);
                if(!changed[0]){
                    RuntimeHooks.log("target_seen_no_array_store","class="+className+"; loader="+String.valueOf(loader));
                    return null;
                }
                RuntimeHooks.log("class_instrumented","class="+className+"; method=skinned; descriptor="+targetDescriptor[0]+"; allArrayStoreOpcodes=true");
                return writer.toByteArray();
            } catch(Throwable failure) {
                RuntimeHooks.log("instrumentation_error","class="+className+"; error="+failure);
                return null;
            }
        }
    }
}
