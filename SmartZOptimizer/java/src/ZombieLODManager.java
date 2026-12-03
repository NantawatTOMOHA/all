package smartzoptimizer.szo;

import zombie.ai.State;
import zombie.ai.states.PathFindState;
import zombie.ai.states.ZombieIdleState;
import zombie.characters.IsoZombie;

public class ZombieLODManager implements AutoCloseable {

    // ── 案3-Y: クラスロード時に実体化（null になる経路を構造上排除）───────
    static final ZombieLODManager INSTANCE = new ZombieLODManager();

    // ── 案2: instance() をクラスロード時にキャッシュ ───────────────────────
    private static final State S_PATHFIND   = PathFindState.instance();
    private static final State S_ZOMBIEIDLE = ZombieIdleState.instance();

    private static final int SKIP_INTERVAL = 5;
    private static final int METRICS_INTERVAL = 300;

    static int frameCounter = 0;

    // ── 案1: AtomicInteger → int（メインスレッド単独アクセス）─────────────
    private int _active  = 0;
    private int _skipped = 0;

    private int snapActive  = 0;
    private int snapSkipped = 0;

    public ZombieLODManager() {}

    public void tick() {
        frameCounter++;
        // Preserve interval totals for the 300-frame metrics report.
        if (frameCounter % METRICS_INTERVAL == 0) {
            snapActive = _active;
            snapSkipped = _skipped;
            _active = 0;
            _skipped = 0;
        }
    }

    public static boolean shouldSkip(IsoZombie z) {
        // Experimental targeted-pathfinding LOD: skip only 1 of every 4 updates
        // for non-running zombies while they are calculating a path to a target.
        // Keep WalkToward, sprinting, sound-attracted, and lunge/combat updates full-rate.
        if (z.target != null) {
            if (SmartZOptimizer.g_ActiveChaseLOD
                    && z.soundAttract <= 0f
                    && z.soundAttractTimeout <= 0f
                    && !z.running
                    && z.lungeTimer <= 0f
                    && z.getCurrentState() == S_PATHFIND) {
                // Stagger per instance so a whole horde does not update on the same frame.
                boolean chaseSkip = (Math.floorMod(frameCounter + System.identityHashCode(z), 4) == 0);
                if (chaseSkip) INSTANCE._skipped++;
                else INSTANCE._active++;
                return chaseSkip;
            }
            return notSkipped();
        }
        if (z.alerted                   ) return notSkipped();
        if (z.soundAttract        > 0f  ) return notSkipped();
        if (z.soundAttractTimeout > 0f  ) return notSkipped();
        if (z.running                   ) return notSkipped();
        if (z.lungeTimer          > 0f  ) return notSkipped();

        // Be conservative: defer only the verified idle state. Every transition,
        // traversal, reaction, attack, knockdown, and unknown state stays full-rate.
        State cur = z.getCurrentState();
        if (cur != S_ZOMBIEIDLE) return notSkipped();

        // ── Idle-only LOD: update once every SKIP_INTERVAL frames ─────────
        boolean skip = (frameCounter % SKIP_INTERVAL) != 0;
        // 案3-Y: INSTANCE 直接参照（null チェック不要）
        if (skip) INSTANCE._skipped++;
        else      INSTANCE._active++;
        return skip;
    }

    /** 活性ゾンビ（スキップしない）をカウントして false を返す */
    private static boolean notSkipped() {
        INSTANCE._active++;
        return false;
    }

    // ── 統計（Lua UI 用）──────────────────────────────────────────────────
    public int getFrameCounter() { return frameCounter; }
    public int getGPURuns()      { return 0; }
    public int getActive()       { return snapActive; }
    public int getSkipped()      { return snapSkipped; }
    public int getLOD0()         { return snapActive; }
    public int getLOD1()         { return snapSkipped; }
    public int getLOD2()         { return 0; }

    @Override public void close() {}
}
