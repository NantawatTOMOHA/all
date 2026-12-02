package smartzoptimizer.szo;

import me.zed_0xff.zombie_buddy.Patch;
import zombie.GameTime;
import zombie.characters.IsoZombie;

@Patch(
    className  = "zombie.characters.IsoZombie",
    methodName = "updateInternal"
)
public class Patch_IsoZombie_updateInternal {

    @Patch.OnEnter(skipOn = true)
    public static boolean onEnter(@Patch.This Object self) {
        if (!SmartZOptimizer.g_Enabled) return false;

        IsoZombie z = (IsoZombie) self;
        boolean skip = ZombieLODManager.shouldSkip(z);

        if (skip) {
            // updateInternal() 内の IsoGameCharacter.updateInternal() が
            // stateEventDelayTimer を getThirtyFPSMultiplier() 分だけ減算する処理を補完。
            // スキップ時にここで同量を減算することで
            // 待機→徘徊タイマーがスキップ率（75%）によって4倍に延びる問題を解消する。
            float timer = z.getStateEventDelayTimer();
            if (timer > 0f) {
                float delta = GameTime.getInstance().getThirtyFPSMultiplier();
                z.setStateEventDelayTimer(timer - delta);
            }
        }

        return skip;
    }
}
