package diagnostic.viewpoint;

import java.lang.instrument.ClassFileTransformer;
import java.lang.instrument.Instrumentation;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.util.ArrayList;
import java.util.List;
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
            if(!isTargetClass(className)) return null;
            try {
                String source = domain == null || domain.getCodeSource() == null ? "unknown" :
                    String.valueOf(domain.getCodeSource().getLocation());
                RuntimeHooks.log("class_source","class="+className+"; source="+source+
                    "; loader="+String.valueOf(loader));
                ClassReader reader=new ClassReader(bytes);
                ClassWriter writer=new ClassWriter(reader,ClassWriter.COMPUTE_MAXS);
                final boolean[] changed={false};
                final List<String> transformedMethods=new ArrayList<>();
                ClassVisitor visitor=new ClassVisitor(Opcodes.ASM9,writer){
                    @Override public MethodVisitor visitMethod(int access,String name,String desc,String sig,String[] ex){
                        MethodVisitor mv=super.visitMethod(access,name,desc,sig,ex);
                        if(!shouldProbeMethod(className,name)) return mv;
                        transformedMethods.add(name+desc);
                        return new MethodVisitor(Opcodes.ASM9,mv){
                            @Override public void visitCode(){
                                super.visitCode();
                                emitMethodContext(this,access,className,name,desc);
                                changed[0]=true;
                            }
                            @Override public void visitInsn(int op){
                                if(!"viewpoint/models/BakedPoses".equals(className)||!"skinned".equals(name)){
                                    super.visitInsn(op); return;
                                }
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
                    RuntimeHooks.log("target_seen_no_probe_method","class="+className+"; loader="+String.valueOf(loader));
                    return null;
                }
                RuntimeHooks.log("class_instrumented","class="+className+"; methods="+String.join(",",transformedMethods));
                return writer.toByteArray();
            } catch(Throwable failure) {
                RuntimeHooks.log("instrumentation_error","class="+className+"; error="+failure);
                return null;
            }
        }

        private static boolean isTargetClass(String name){
            return "viewpoint/models/BakedPoses".equals(name) ||
                "viewpoint/models/CharacterRate".equals(name) ||
                "viewpoint/models/ModelCapture".equals(name) ||
                "viewpoint/models/Characters".equals(name);
        }
        private static boolean shouldProbeMethod(String owner,String method){
            if("viewpoint/models/BakedPoses".equals(owner)) return "skinned".equals(method);
            if("viewpoint/models/CharacterRate".equals(owner)) return "skins".equals(method);
            if("viewpoint/models/ModelCapture".equals(owner)) return "live".equals(method)||"capture".equals(method);
            if("viewpoint/models/Characters".equals(owner)) return "snapshot".equals(method);
            return false;
        }

        private static void emitMethodContext(MethodVisitor mv,int access,String owner,String name,String desc){
            boolean isStatic=(access&Opcodes.ACC_STATIC)!=0;
            mv.visitLdcInsn(owner.replace('/','.'));
            mv.visitLdcInsn(name);
            mv.visitLdcInsn(desc);
            if(isStatic) mv.visitInsn(Opcodes.ACONST_NULL); else mv.visitVarInsn(Opcodes.ALOAD,0);
            Type[] types=Type.getArgumentTypes(desc);
            pushInt(mv,types.length);
            mv.visitTypeInsn(Opcodes.ANEWARRAY,"java/lang/Object");
            int local=isStatic?0:1;
            for(int i=0;i<types.length;i++){
                Type t=types[i];
                mv.visitInsn(Opcodes.DUP);
                pushInt(mv,i);
                mv.visitVarInsn(t.getOpcode(Opcodes.ILOAD),local);
                boxIfNeeded(mv,t);
                mv.visitInsn(Opcodes.AASTORE);
                local+=t.getSize();
            }
            mv.visitMethodInsn(Opcodes.INVOKESTATIC,"diagnostic/viewpoint/RuntimeHooks","recordMethodEntry",
                "(Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;Ljava/lang/Object;[Ljava/lang/Object;)V",false);
        }
        private static void boxIfNeeded(MethodVisitor mv,Type t){
            String owner=null,desc=null;
            switch(t.getSort()){
                case Type.BOOLEAN: owner="java/lang/Boolean"; desc="(Z)Ljava/lang/Boolean;"; break;
                case Type.BYTE: owner="java/lang/Byte"; desc="(B)Ljava/lang/Byte;"; break;
                case Type.CHAR: owner="java/lang/Character"; desc="(C)Ljava/lang/Character;"; break;
                case Type.SHORT: owner="java/lang/Short"; desc="(S)Ljava/lang/Short;"; break;
                case Type.INT: owner="java/lang/Integer"; desc="(I)Ljava/lang/Integer;"; break;
                case Type.FLOAT: owner="java/lang/Float"; desc="(F)Ljava/lang/Float;"; break;
                case Type.LONG: owner="java/lang/Long"; desc="(J)Ljava/lang/Long;"; break;
                case Type.DOUBLE: owner="java/lang/Double"; desc="(D)Ljava/lang/Double;"; break;
                default: return;
            }
            mv.visitMethodInsn(Opcodes.INVOKESTATIC,owner,"valueOf",desc,false);
        }
        private static void pushInt(MethodVisitor mv,int value){
            if(value>=-1&&value<=5) mv.visitInsn(Opcodes.ICONST_0+value);
            else if(value<=Byte.MAX_VALUE) mv.visitIntInsn(Opcodes.BIPUSH,value);
            else if(value<=Short.MAX_VALUE) mv.visitIntInsn(Opcodes.SIPUSH,value);
            else mv.visitLdcInsn(value);
        }
    }
}
