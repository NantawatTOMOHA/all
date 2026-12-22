package diagnostic.viewpoint;

import static org.junit.jupiter.api.Assertions.*;
import java.lang.reflect.InvocationTargetException;
import java.nio.file.Files;
import java.nio.file.Path;
import org.junit.jupiter.api.Test;
import org.objectweb.asm.*;

class ViewpointRootCauseAgentTest {
    private static final int INT=1, BYTE=2, CHAR=3, SHORT=4, LONG=5, FLOAT=6, DOUBLE=7, REF=8;

    @Test void transformedIntStoreLogsBoundsAndRethrows() throws Exception {
        assertTransformedStore("([III)V", Opcodes.IASTORE, INT);
    }

    @Test void everyPrimitiveAndReferenceStoreOpcodeIsTransformed() throws Exception {
        assertTransformedStore("([BII)V", Opcodes.BASTORE, BYTE);
        assertTransformedStore("([CII)V", Opcodes.CASTORE, CHAR);
        assertTransformedStore("([SII)V", Opcodes.SASTORE, SHORT);
        assertTransformedStore("([JIJ)V", Opcodes.LASTORE, LONG);
        assertTransformedStore("([FIF)V", Opcodes.FASTORE, FLOAT);
        assertTransformedStore("([DID)V", Opcodes.DASTORE, DOUBLE);
        assertTransformedStore("([Ljava/lang/Object;ILjava/lang/Object;)V", Opcodes.AASTORE, REF);
    }

    @Test void referenceStoreArrayTypeFailureIsLoggedAndRethrown() throws Exception {
        Path report=Files.createTempFile("viewpoint-root-cause-",".jsonl");
        RuntimeHooks.init(report);
        assertThrows(ArrayStoreException.class, () -> RuntimeHooks.storeRef(new Integer[1],0,"bad"));
        String json=Files.readString(report);
        assertTrue(json.contains("array_store_failure"),json);
        assertTrue(json.contains("ArrayStoreException"),json);
    }

    @Test void identityAndProvenanceProbesWriteContextWithoutMutatingInputs() throws Exception {
        Path report=Files.createTempFile("viewpoint-root-cause-",".jsonl");
        RuntimeHooks.init(report);
        DiagnosticProbes.bakedPosesWrite(8,8,9,"cache-hit","IASTORE");
        DiagnosticProbes.character("entity-7","IsoZombie","NPC","npc-7","companion-2","Base.Male","Default");
        DiagnosticProbes.asset("Base.Male","SkinningData","mods/body.fbx","mods/body.png","resolve");
        DiagnosticProbes.ownership("body.fbx","D:/Workshop/123/mods/body.fbx","123","bodymod","4","asset-resolver");
        String json=Files.readString(report);
        assertTrue(json.contains("modelDataSize=9"),json);
        assertTrue(json.contains("companionId=companion-2"),json);
        assertTrue(json.contains("fbxPath=mods/body.fbx"),json);
        assertTrue(json.contains("workshopId=123"),json);
    }

    private static void assertTransformedStore(String descriptor,int opcode,int kind) throws Exception {
        Path report=Files.createTempFile("viewpoint-root-cause-",".jsonl");
        RuntimeHooks.init(report);
        byte[] original=fixture(descriptor,opcode,kind);
        byte[] transformed=new ViewpointRootCauseAgent.Transformer().transform(
            null,ViewpointRootCauseAgentTest.class.getClassLoader(),"viewpoint/models/BakedPoses",null,null,original);
        assertNotNull(transformed,"opcode "+opcode+" must be instrumented");
        Class<?> target=new ByteLoader().define(transformed);
        Class<?> arrayType=switch(kind) {
            case INT -> int[].class; case BYTE -> byte[].class; case CHAR -> char[].class;
            case SHORT -> short[].class; case LONG -> long[].class; case FLOAT -> float[].class;
            case DOUBLE -> double[].class; case REF -> Object[].class;
            default -> throw new IllegalArgumentException("kind "+kind);
        };
        Object array=java.lang.reflect.Array.newInstance(arrayType.getComponentType(),1);
        Object value=switch(kind) {
            case LONG -> 7L; case FLOAT -> 7f; case DOUBLE -> 7d; case REF -> "x"; default -> 7;
        };
        Class<?> valueType=switch(kind) {
            case LONG -> long.class; case FLOAT -> float.class; case DOUBLE -> double.class;
            case REF -> Object.class; default -> int.class;
        };
        java.lang.reflect.Method method=target.getMethod("skinned",arrayType,int.class,valueType);
        assertThrows(ArrayIndexOutOfBoundsException.class,()->{
            try { method.invoke(null,array,1,value); }
            catch(InvocationTargetException e) {
                if(e.getCause() instanceof RuntimeException re) throw re;
                throw new AssertionError(e.getCause());
            }
        });
        String json=Files.readString(report);
        assertTrue(json.contains("class_instrumented"),json);
        assertTrue(json.contains("array_store_failure"),json);
        assertTrue(json.contains("capacity=1"),json);
        assertTrue(json.contains("index=1"),json);
    }

    private static byte[] fixture(String desc,int opcode,int kind) {
        ClassWriter cw=new ClassWriter(ClassWriter.COMPUTE_MAXS);
        cw.visit(Opcodes.V17,Opcodes.ACC_PUBLIC,"fixture/BakedPoses",null,"java/lang/Object",null);
        MethodVisitor mv=cw.visitMethod(Opcodes.ACC_PUBLIC|Opcodes.ACC_STATIC,"skinned",desc,null,null);
        mv.visitCode();
        mv.visitVarInsn(Opcodes.ALOAD,0);
        mv.visitVarInsn(Opcodes.ILOAD,1);
        switch(kind) {
            case LONG -> mv.visitVarInsn(Opcodes.LLOAD,2);
            case FLOAT -> mv.visitVarInsn(Opcodes.FLOAD,2);
            case DOUBLE -> mv.visitVarInsn(Opcodes.DLOAD,2);
            case REF -> mv.visitVarInsn(Opcodes.ALOAD,2);
            default -> mv.visitVarInsn(Opcodes.ILOAD,2);
        }
        mv.visitInsn(opcode);
        mv.visitInsn(Opcodes.RETURN);
        mv.visitMaxs(0,0);
        mv.visitEnd(); cw.visitEnd();
        return cw.toByteArray();
    }

    private static final class ByteLoader extends ClassLoader {
        ByteLoader(){super(ViewpointRootCauseAgentTest.class.getClassLoader());}
        Class<?> define(byte[] bytes){return defineClass("fixture.BakedPoses",bytes,0,bytes.length);}
    }
}
