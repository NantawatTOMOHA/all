package diagnostic.viewpoint;

import static org.junit.jupiter.api.Assertions.*;
import java.lang.reflect.InvocationTargetException;
import java.nio.file.Files;
import java.nio.file.Path;
import org.junit.jupiter.api.Test;
import org.objectweb.asm.*;

class ViewpointRootCauseAgentTest {
    @Test void transformedIntStoreLogsBoundsAndRethrows() throws Exception {
        assertTransformedStore("([III)V", Opcodes.IASTORE, Opcodes.I);
    }

    @Test void everyPrimitiveAndReferenceStoreOpcodeIsTransformed() throws Exception {
        assertTransformedStore("([BII)V", Opcodes.BASTORE, Opcodes.T_BYTE);
        assertTransformedStore("([CII)V", Opcodes.CASTORE, Opcodes.T_CHAR);
        assertTransformedStore("([SII)V", Opcodes.SASTORE, Opcodes.T_SHORT);
        assertTransformedStore("([JIJ)V", Opcodes.LASTORE, Opcodes.L);
        assertTransformedStore("([FIF)V", Opcodes.FASTORE, Opcodes.F);
        assertTransformedStore("([DID)V", Opcodes.DASTORE, Opcodes.D);
        assertTransformedStore("([Ljava/lang/Object;ILjava/lang/Object;)V", Opcodes.AASTORE, Opcodes.A);
    }

    @Test void referenceStoreArrayTypeFailureIsLoggedAndRethrown() throws Exception {
        Path report=Files.createTempFile("viewpoint-root-cause-",".jsonl");
        RuntimeHooks.init(report);
        ArrayStoreException ex=assertThrows(ArrayStoreException.class,
            () -> RuntimeHooks.storeRef(new Integer[1],0,"not-an-integer"));
        assertNotNull(ex);
        String json=Files.readString(report);
        assertTrue(json.contains("array_store_failure"),json);
        assertTrue(json.contains("ArrayStoreException"),json);
    }

    private static void assertTransformedStore(String descriptor,int opcode,int kind) throws Exception {
        Path report=Files.createTempFile("viewpoint-root-cause-",".jsonl");
        RuntimeHooks.init(report);
        byte[] original=fixture(descriptor,opcode,kind);
        byte[] transformed=new ViewpointRootCauseAgent.Transformer().transform(
            null,ViewpointRootCauseAgentTest.class.getClassLoader(),"fixture/BakedPoses",null,null,original);
        assertNotNull(transformed,"opcode "+opcode+" must be instrumented");
        Class<?> target=new ByteLoader().define(transformed);
        Class<?> arrayType= switch(kind) {
            case Opcodes.I -> int[].class;
            case Opcodes.T_BYTE -> byte[].class;
            case Opcodes.T_CHAR -> char[].class;
            case Opcodes.T_SHORT -> short[].class;
            case Opcodes.J -> long[].class;
            case Opcodes.F -> float[].class;
            case Opcodes.D -> double[].class;
            case Opcodes.A -> Object[].class;
            default -> throw new IllegalArgumentException("kind "+kind);
        };
        Object array=java.lang.reflect.Array.newInstance(arrayType.getComponentType(),1);
        Object value=switch(kind) {
            case Opcodes.J -> 7L;
            case Opcodes.F -> 7f;
            case Opcodes.D -> 7d;
            case Opcodes.A -> "x";
            default -> 7;
        };
        Class<?> valueType=switch(kind){ case Opcodes.J -> long.class; case Opcodes.F -> float.class; case Opcodes.D -> double.class; case Opcodes.A -> Object.class; default -> int.class; };\n        java.lang.reflect.Method method=target.getMethod("skinned",arrayType,int.class,valueType);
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
            case Opcodes.J -> mv.visitVarInsn(Opcodes.LLOAD,2);
            case Opcodes.F -> mv.visitVarInsn(Opcodes.FLOAD,2);
            case Opcodes.D -> mv.visitVarInsn(Opcodes.DLOAD,2);
            case Opcodes.A -> mv.visitVarInsn(Opcodes.ALOAD,2);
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
