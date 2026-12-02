package smartzoptimizer.szo;

import me.zed_0xff.zombie_buddy.Exposer;

@Exposer.LuaClass
public class CorpseNoScanBridge {

    static {
        System.out.println("[SmartZOptimizer] CorpseNoScanBridge loaded.");
    }

    /** true = exclude dead body containers from craft/build recipe scanning */
    public static volatile boolean skipCorpseScan = true;

    public static void setSkipCorpseScan(boolean v) {
        skipCorpseScan = v;
    }

    public static boolean getSkipCorpseScan() {
        return skipCorpseScan;
    }
}
