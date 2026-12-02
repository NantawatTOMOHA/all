package smartzoptimizer.szo;

import me.zed_0xff.zombie_buddy.Accessor;
import zombie.core.Core;
import zombie.iso.IsoWorld;
import java.lang.reflect.Field;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

public class Utils {
    public static final Field f_currentCell = Accessor.findField(IsoWorld.class,
        "currentCell",
        "CurrentCell"
    );

    public static final ExecutorService saveExecutor = Executors.newSingleThreadExecutor(r -> {
        Thread t = new Thread(r, "SmartZOptimizer-AsyncSave");
        t.setDaemon(true);
        return t;
    });

    public static boolean isGameStarted() {
        return IsoWorld.instance != null && Accessor.tryGet(IsoWorld.instance, f_currentCell, null) != null;
    }

    public static boolean isDebug() {
        var core = Core.getInstance();
        return core != null && core.getDebug();
    }

    public static void shutdown() {
        saveExecutor.shutdown();
    }
}
