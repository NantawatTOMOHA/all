package smartzoptimizer.szo;

import me.zed_0xff.zombie_buddy.Patch;
import zombie.characters.IsoZombie;

/**
 * Connects the existing conservative LOD policy to the per-zombie update.
 *
 * The policy itself decides which zombies are safe to defer. Targeted,
 * alerted, sound-attracted, running, pathfinding, and combat zombies remain
 * full-rate unless the separately opt-in Active Chase LOD predicate matches.
 */
@Patch(className = "zombie.characters.IsoZombie", methodName = "update", warmUp = true)
public class Patch_IsoZombieUpdate {

    @Patch.OnEnter(skipOn = true)
    public static boolean enter(@Patch.This IsoZombie zombie) {
        if (!SmartZOptimizer.g_Enabled || zombie == null) {
            return false;
        }
        return ZombieLODManager.shouldSkip(zombie);
    }
}
