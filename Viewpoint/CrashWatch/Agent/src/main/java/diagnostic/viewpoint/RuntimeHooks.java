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

    // Public, deliberately small bridge for optional Lua/Java context probes.
    // These records are context clues, never automatic proof of asset ownership.
    public static void recordContext(String category, String details) {
        log("context", "category=" + safe(category) + "; " + safe(details));
    }

    public static void storeInt(int[] a,int i,int v){ store("IASTORE",a==null?-1:a.length,i,Integer.toString(v),()->a[i]=v); }
    public static void storeByte(byte[] a,int i,int v){ store("BASTORE",a==null?-1:a.length,i,Integer.toString(v),()->a[i]=(byte)v); }
    public static void storeChar(char[] a,int i,int v){ store("CASTORE",a==null?-1:a.length,i,Integer.toString(v),()->a[i]=(char)v); }
    public static void storeShort(short[] a,int i,int v){ store("SASTORE",a==null?-1:a.length,i,Integer.toString(v),()->a[i]=(short)v); }
    public static void storeLong(long[] a,int i,long v){ store("LASTORE",a==null?-1:a.length,i,Long.toString(v),()->a[i]=v); }
    public static void storeFloat(float[] a,int i,float v){ store("FASTORE",a==null?-1:a.length,i,Float.toString(v),()->a[i]=v); }
    public static void storeDouble(double[] a,int i,double v){ store("DASTORE",a==null?-1:a.length,i,Double.toString(v),()->a[i]=v); }
    public static void storeRef(Object[] a,int i,Object v){
        String value=v==null?"null":v.getClass().getName()+"@"+Integer.toHexString(System.identityHashCode(v));
        store("AASTORE",a==null?-1:a.length,i,value,()->a[i]=v);
    }

    @FunctionalInterface private interface Store { void run(); }
    private static void store(String opcode,int capacity,int index,String value,Store action) {
        try { action.run(); }
        catch (ArrayIndexOutOfBoundsException | NullPointerException | ArrayStoreException ex) {
            log("array_store_failure","opcode="+opcode+"; capacity="+capacity+"; index="+index+
                "; value="+value+"; exception="+ex.getClass().getName()+
                "; thread="+Thread.currentThread().getName()+"; threadId="+Thread.currentThread().getId()+
                "; stack="+stack(ex));
            throw ex;
        }
    }

    private static String stack(Throwable ex) {
        StringBuilder out=new StringBuilder();
        for(StackTraceElement f:ex.getStackTrace()){
            if(out.length()>0)out.append(" <- ");
            out.append(f.getClassName()).append('.').append(f.getMethodName()).append(':').append(f.getLineNumber());
            if(out.length()>5000)break;
        }
        return out.toString();
    }
    static void log(String event,String details) {
        Path target=file;
        String line="{\"time\":\""+Instant.now()+"\",\"event\":\""+escape(event)+
            "\",\"details\":\""+escape(details)+"\"}"+System.lineSeparator();
        if(target==null){System.err.print("[ViewpointRootCause] "+line);return;}
        synchronized(LOCK){
            try{Files.writeString(target,line,StandardCharsets.UTF_8,StandardOpenOption.CREATE,
                StandardOpenOption.WRITE,StandardOpenOption.APPEND);}
            catch(IOException e){System.err.println("[ViewpointRootCause] Report write failed: "+e);}
        }
    }
    private static String safe(String s){return s==null?"(null)":s;}
    private static String escape(String s){return s.replace("\\","\\\\").replace("\"","\\\"")
        .replace("\r","\\r").replace("\n","\\n").replace("\t","\\t");}
}
