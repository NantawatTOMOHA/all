package smartzoptimizer.szo;

import zombie.ai.State;
import zombie.ai.states.PathFindState;
import zombie.ai.states.WalkTowardState;
import zombie.characters.IsoZombie;

public class ZombieLODManager implements AutoCloseable {

    // ── 案3-Y: クラスロード時に実体化（null になる経路を構造上排除）───────
    static final ZombieLODManager INSTANCE = new ZombieLODManager();

    // ── 案2: instance() をクラスロード時にキャッシュ ───────────────────────
    private static final State S_PATHFIND    = PathFindState.instance();
    private static final State S_WALKTORWARD = WalkTowardState.instance();

    private static final int SKIP_INTERVAL = 5;

    static int frameCounter = 0;

    // ── 案1: AtomicInteger → int（メインスレッド単独アクセス）─────────────
    private int _active  = 0;
    private int _skipped = 0;

    private int snapActive  = 0;
    private int snapSkipped = 0;

    public ZombieLODManager() {}

    public void tick() {
        frameCounter++;
        snapActive  = _active;  _active  = 0;
        snapSkipped = _skipped; _skipped = 0;
    }

    public static boolean shouldSkip(IsoZombie z) {
        // Experimental chase LOD: only stagger a narrow, low-risk subset.
        // Never skip alerted, running, sound-attracted, lunging, or non-pathing zombies.
        if (z.target != null) {
            State targetState = z.getCurrentState();
            if (SmartZOptimizer.g_ActiveChaseLOD
                    && !z.alerted
                    && z.soundAttract <= 0f
                    && z.soundAttractTimeout <= 0f
                    && !z.running
                    && z.lungeTimer <= 0f
                    && (targetState == S_PATHFIND || targetState == S_WALKTORWARD)) {
                // Skip at most 1 of every 3 frames, staggered per instance to avoid
                // synchronizing a whole horde onto the same update frame.
                boolean chaseSkip = (Math.floorMod(frameCounter + System.identityHashCode(z), 3) != 0);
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

        // ── 案2: キャッシュ済みシングルトンと比較（フィールド参照1命令）────
        State cur = z.getCurrentState();
        if (cur == S_PATHFIND)    return notSkipped();
        if (cur == S_WALKTORWARD) return notSkipped();

        // ── 非活性: SKIP_INTERVAL フレームに1回のみ更新 ──────────────────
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
