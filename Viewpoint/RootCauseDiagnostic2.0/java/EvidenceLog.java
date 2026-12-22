package viewpoint.diagnostic;

import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.*;
import java.time.Instant;

final class EvidenceLog {
    private static volatile Path output;
    private EvidenceLog() {}
    static synchronized void initialize() {
        if (output != null) return;
        String configured = System.getProperty("viewpoint.diag.dir", "Zomboid/Logs/ViewpointDiagnostic");
        output = Paths.get(configured).toAbsolutePath().resolve("diagnostic.jsonl");
        try { Files.createDirectories(output.getParent()); }
        catch (IOException e) { System.err.println("[VP-DIAG] Cannot create report directory: " + e); }
    }
    static synchronized void event(String type, String level, String... pairs) {
        if (output == null) initialize();
        StringBuilder b = new StringBuilder("{");
        field(b, "timestamp", Instant.now().toString()); comma(b);
        field(b, "event", type); comma(b); field(b, "evidence", level);
        for (int i=0; i+1<pairs.length; i+=2) { comma(b); field(b, pairs[i], pairs[i+1]); }
        b.append('}');
        try { Files.writeString(output, b + System.lineSeparator(), StandardCharsets.UTF_8,
                StandardOpenOption.CREATE, StandardOpenOption.APPEND); }
        catch (IOException e) { System.err.println("[VP-DIAG] Write failed: " + e); }
    }
    private static void comma(StringBuilder b) { b.append(','); }
    private static void field(StringBuilder b, String k, String v) {
        quote(b,k); b.append(':'); quote(b,v == null ? "null" : v);
    }
    private static void quote(StringBuilder b, String s) {
        b.append('"');
        for (char c : s.toCharArray()) {
            switch(c) { case '"' -> b.append("\\\""); case '\\' -> b.append("\\\\");
                case '\n' -> b.append("\\n"); case '\r' -> b.append("\\r");
                case '\t' -> b.append("\\t"); default -> { if(c < 32) b.append(String.format("\\u%04x",(int)c)); else b.append(c); } }
        }
        b.append('"');
    }
}
