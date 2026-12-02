package smartzoptimizer.szo;

import me.zed_0xff.zombie_buddy.Patch;
import zombie.iso.objects.IsoDeadBody;
import zombie.inventory.ItemContainer;

import java.util.ArrayList;

/**
 * Patches BaseCraftingLogic.setContainers() to remove dead body containers
 * from the container list before the original method stores them.
 * Covers both crafting and building since both use BaseCraftingLogic.
 */
@Patch(className = "zombie.entity.components.crafting.BaseCraftingLogic", methodName = "setContainers")
public class Patch_BaseCraftingLogic_setContainers {

    @Patch.OnEnter
    public static void onEnter(
            @Patch.Argument(0) ArrayList<ItemContainer> containers) {

        if (!CorpseNoScanBridge.skipCorpseScan || containers == null) return;

        for (int i = containers.size() - 1; i >= 0; i--) {
            ItemContainer c = containers.get(i);
            if (c != null && c.getParent() instanceof IsoDeadBody) {
                containers.remove(i);
            }
        }
    }
}
