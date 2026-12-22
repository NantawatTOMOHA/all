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


    /**
     * Lightweight method-entry snapshot for the known Viewpoint capture chain.
     * It records runtime types, stable-per-run identity hashes, public online IDs,
     * collection/model-data sizes, and path-like string arguments only.
     */
    public static void recordMethodEntry(String owner, String method, String descriptor,
                                         Object receiver, Object[] args) {
        try {
            StringBuilder details = new StringBuilder("owner=").append(owner)
                .append("; method=").append(method).append("; descriptor=").append(descriptor)
                .append("; thread=").append(Thread.currentThread().getName());
            if (receiver != null) details.append("; receiver=").append(describe(receiver));
            if (args != null) {
                for (int i=0; i<args.length; i++) {
                    details.append("; arg").append(i).append('=').append(describe(args[i]));
                }
            }
            log("method_context", details.toString());
        } catch (Throwable ignored) {
            // Diagnostics must never break the game's model capture path.
        }
    }

    private static String describe(Object value) {
        if (value == null) return "null";
        Class<?> type = value.getClass();
        StringBuilder out = new StringBuilder(type.getName())
            .append('@').append(Integer.toHexString(System.identityHashCode(value)));
        String typeName = type.getName().toLowerCase();
        if (typeName.startsWith("zombie.characters.")) out.append(";characterClass=").append(type.getName());
        if (typeName.contains("modelscript")) out.append(";modelScriptClass=").append(type.getName());
        if (typeName.contains("skinningdata")) out.append(";skinningDataClass=").append(type.getName());
        if (type.isArray()) {
            out.append(";arrayLength=").append(java.lang.reflect.Array.getLength(value));
        } else if (value instanceof java.util.Collection<?> collection) {
            out.append(typeName.contains("modeldata") ? ";modelDataSize=" : ";collectionSize=")
                .append(collection.size());
        } else if (value instanceof java.util.Map<?,?> map) {
            out.append(typeName.contains("modeldata") ? ";modelDataSize=" : ";mapSize=")
                .append(map.size());
        } else if (typeName.contains("modeldata")) {
            try {
                java.lang.reflect.Method size = type.getMethod("size");
                if (size.getParameterCount() == 0) {
                    Object result = size.invoke(value);
                    if (result instanceof Number n) out.append(";modelDataSize=").append(n);
                }
            } catch (Throwable ignored) { }
        }
        try {
            java.lang.reflect.Method onlineId = type.getMethod("getOnlineID");
            if (onlineId.getParameterCount() == 0) {
                Object id = onlineId.invoke(value);
                if (id instanceof Number || id instanceof String) out.append(";entityId=").append(id);
            }
        } catch (Throwable ignored) { }
        if (typeName.contains("modelslotrenderdata") || typeName.contains("bakedposes")) {
            for (java.lang.reflect.Field field : type.getDeclaredFields()) {
                String fieldName = field.getName().toLowerCase();
                if (!fieldName.equals("modeldata") && !fieldName.equals("skins") &&
                    !fieldName.contains("cache")) continue;
                try {
                    field.setAccessible(true);
                    Object fieldValue = field.get(java.lang.reflect.Modifier.isStatic(field.getModifiers()) ? null : value);
                    if (fieldName.equals("modeldata")) {
                        Integer size = sizeOf(fieldValue);
                        if (size != null) out.append(";modelDataSize=").append(size);
                    } else if (fieldName.equals("skins")) {
                        if (fieldValue != null && fieldValue.getClass().isArray())
                            out.append(";skinsCapacity=").append(java.lang.reflect.Array.getLength(fieldValue));
                    } else if (fieldValue instanceof Boolean || fieldValue instanceof Number ||
                               fieldValue instanceof Enum<?> || fieldValue instanceof String) {
                        out.append(";cacheState=").append(field.getName()).append(':').append(fieldValue);
                    }
                } catch (Throwable ignored) { }
            }
        }
        if (value instanceof CharSequence text) {
            String s = text.toString();
            String lower = s.toLowerCase();
            if (lower.contains(".fbx") || lower.contains(".png") || lower.contains(".dds") ||
                lower.contains("workshop") || lower.contains("skin") || lower.contains("model"))
                out.append(";pathValue=").append(s.length() > 256 ? s.substring(0,256) : s);
        }
        return out.toString();
    }

    private static Integer sizeOf(Object value) {
        if (value == null) return null;
        if (value.getClass().isArray()) return java.lang.reflect.Array.getLength(value);
        if (value instanceof java.util.Collection<?> collection) return collection.size();
        if (value instanceof java.util.Map<?,?> map) return map.size();
        try {
            java.lang.reflect.Method size = value.getClass().getMethod("size");
            if (size.getParameterCount() == 0) {
                Object result = size.invoke(value);
                if (result instanceof Number n) return n.intValue();
            }
        } catch (Throwable ignored) { }
        return null;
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
