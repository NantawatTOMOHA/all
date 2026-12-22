package diagnostic.viewpoint;

import static org.junit.jupiter.api.Assertions.*;

import java.lang.reflect.InvocationTargetException;
import java.nio.file.Files;
import java.nio.file.Path;
import org.junit.jupiter.api.Test;
import org.objectweb.asm.ClassWriter;
import org.objectweb.asm.MethodVisitor;
import org.objectweb.asm.Opcodes;

class ViewpointRootCauseAgentTest {
    @Test
    void transformedBakedPosesLogsOutOfBoundsStoreAndRethrows() throws Exception {
        Path report = Files.createTempFile("viewpoint-root-cause-", ".jsonl");
        RuntimeHooks.init(report);

        byte[] original = makeFixture();
        byte[] transformed = new ViewpointRootCauseAgent.Transformer().transform(
            null, getClass().getClassLoader(), "fixture/BakedPoses", null, null, original);
        assertNotNull(transformed, "target class should be instrumented");

        Class<?> target = new ByteLoader().define(transformed);
        var method = target.getMethod("skinned", int[].class, int.class, int.class);
        ArrayIndexOutOfBoundsException thrown = assertThrows(
            ArrayIndexOutOfBoundsException.class,
            () -> {
                try {
                    method.invoke(null, new int[2], 2, 99);
                } catch (InvocationTargetException e) {
                    if (e.getCause() instanceof RuntimeException re) throw re;
                    throw new AssertionError(e.getCause());
                }
            });
        assertNotNull(thrown);

        String jsonl = Files.readString(report);
        assertTrue(jsonl.contains("\"event\":\"class_instrumented\""), jsonl);
        assertTrue(jsonl.contains("\"event\":\"array_store_failure\""), jsonl);
        assertTrue(jsonl.contains("capacity=2"), jsonl);
        assertTrue(jsonl.contains("index=2"), jsonl);
        assertTrue(jsonl.contains("opcode=IASTORE"), jsonl);
    }

    private static byte[] makeFixture() {
        ClassWriter cw = new ClassWriter(ClassWriter.COMPUTE_MAXS);
        cw.visit(Opcodes.V17, Opcodes.ACC_PUBLIC, "fixture/BakedPoses",
            null, "java/lang/Object", null);
        MethodVisitor mv = cw.visitMethod(Opcodes.ACC_PUBLIC | Opcodes.ACC_STATIC,
            "skinned", "([III)V", null, null);
        mv.visitCode();
        mv.visitVarInsn(Opcodes.ALOAD, 0);
        mv.visitVarInsn(Opcodes.ILOAD, 1);
        mv.visitVarInsn(Opcodes.ILOAD, 2);
        mv.visitInsn(Opcodes.IASTORE);
        mv.visitInsn(Opcodes.RETURN);
        mv.visitMaxs(0, 0);
        mv.visitEnd();
        cw.visitEnd();
        return cw.toByteArray();
    }

    private static final class ByteLoader extends ClassLoader {
        ByteLoader() { super(ViewpointRootCauseAgentTest.class.getClassLoader()); }
        Class<?> define(byte[] bytes) { return defineClass("fixture.BakedPoses", bytes, 0, bytes.length); }
    }
}
