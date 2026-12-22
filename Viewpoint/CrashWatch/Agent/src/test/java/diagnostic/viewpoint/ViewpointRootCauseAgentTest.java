package diagnostic.viewpoint;

import static org.junit.jupiter.api.Assertions.*;
import java.lang.reflect.InvocationTargetException;
import java.nio.file.Files;
import java.nio.file.Path;
import org.junit.jupiter.api.Test;
import org.objectweb.asm.*;

class ViewpointRootCauseAgentTest {\n    private static final int K_INT=1,K_BYTE=2,K_CHAR=3,K_SHORT=4,K_LONG=5,K_FLOAT=6,K_DOUBLE=7,K_REF=8;
    @Test void transformedIntStoreLogsBoundsAndRethrows() throws Exception {
        assertTransformedStore("([III)V", Opcodes.IASTORE, Opcodes.I);
    }

    @Test void everyPrimitiveAndReferenceStoreOpcodeIsTransformed() throws Exception {
        assertTransformedStore("([BII)V", Opcodes.BASTORE, K_BYTE);
        assertTransformedStore("([CII)V", Opcodes.CASTORE, K_CHAR);
        assertTransformedStore("([SII)V", Opcodes.SASTORE, K_SHORT);
        assertTransformedStore("([JIJ)V", Opcodes.LASTORE, Opcodes.L);
        assertTransformedStore("([FIF)V", K_FLOATASTORE, K_FLOAT);
        assertTransformedStore("([DID)V", K_DOUBLEASTORE, K_DOUBLE);
        assertTransformedStore("([Ljava/lang/Object;ILjava/lang/Object;)V", K_REFASTORE, K_REF);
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
            case K_BYTE -> byte[].class;
            case K_CHAR -> char[].class;
            case K_SHORT -> short[].class;
            case K_LONG -> long[].class;
            case K_FLOAT -> float[].class;
            case K_DOUBLE -> double[].class;
            case K_REF -> Object[].class;
            default -> throw new IllegalArgumentException("kind "+kind);
        };
        Object array=java.lang.reflect.Array.newInstance(arrayType.getComponentType(),1);
        Object value=switch(kind) {
            case K_LONG -> 7L;
            case K_FLOAT -> 7f;
            case K_DOUBLE -> 7d;
            case K_REF -> "x";
            default -> 7;
        };
        Class<?> valueType=switch(kind){ case K_LONG -> long.class; case K_FLOAT -> float.class; case K_DOUBLE -> double.class; case K_REF -> Object.class; default -> int.class; };\n        java.lang.reflect.Method method=target.getMethod("skinned",arrayType,int.class,valueType);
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
        cw.visit(Opcodes.V17,K_REFCC_PUBLIC,"fixture/BakedPoses",null,"java/lang/Object",null);
        MethodVisitor mv=cw.visitMethod(K_REFCC_PUBLIC|K_REFCC_STATIC,"skinned",desc,null,null);
        mv.visitCode();
        mv.visitVarInsn(K_REFLOAD,0);
        mv.visitVarInsn(Opcodes.ILOAD,1);
        switch(kind) {
            case K_LONG -> mv.visitVarInsn(Opcodes.LLOAD,2);
            case K_FLOAT -> mv.visitVarInsn(K_FLOATLOAD,2);
            case K_DOUBLE -> mv.visitVarInsn(K_DOUBLELOAD,2);
            case K_REF -> mv.visitVarInsn(K_REFLOAD,2);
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
