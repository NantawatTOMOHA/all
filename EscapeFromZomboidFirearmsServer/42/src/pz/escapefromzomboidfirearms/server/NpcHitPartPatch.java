package pz.escapefromzomboidfirearms.server;

import me.zed_0xff.zombie_buddy.Patch;
import pz.escapefromzomboidfirearms.zb.ShotNpcHitPart;
import zombie.characters.BodyDamage.BodyPartType;
import zombie.network.GameServer;

/** Server scan namespace; the side-neutral core contains no patch annotations. */
@Patch(className="zombie.Lua.LuaEventManager",methodName="triggerEvent",strictMatch=true)
public final class NpcHitPartPatch {
    @Patch.OnEnter
    public static void enter(@Patch.Argument(0) String event,@Patch.Argument(1) Object target,
            @Patch.Argument(2) Object attacker,@Patch.Argument(value=3,readOnly=false) Object part,
            @Patch.Argument(4) Object weapon) {
        if (!GameServer.server) return;
        if (part instanceof BodyPartType original) {
            int selected=ShotNpcHitPart.eventPart(event,target,weapon,BodyPartType.ToIndex(original));
            part=BodyPartType.FromIndex(selected);
        }
    }
}
