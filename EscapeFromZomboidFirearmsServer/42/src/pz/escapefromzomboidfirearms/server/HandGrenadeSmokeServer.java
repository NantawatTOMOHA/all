package pz.escapefromzomboidfirearms.server;

import me.zed_0xff.zombie_buddy.Exposer;
import me.zed_0xff.zombie_buddy.Patch;
import pz.escapefromzomboidfirearms.zb.HandGrenadeSmokeSight;
import zombie.iso.IsoObject;
import zombie.iso.objects.IsoFire;
import zombie.network.GameServer;

/** Dedicated smoke LOS only; no client Viewpoint, sound or rendering classes. */
@Exposer.LuaClass
public final class HandGrenadeSmokeServer {
    private HandGrenadeSmokeServer() { }
    public static boolean ready() { return GameServer.server && HandGrenadeSmokeSight.supported(); }
    public static void smokeVision(boolean on,boolean active) {
        if (!GameServer.server) return;
        HandGrenadeSmokeSight.configure(on,active);
    }
    public static boolean smokeCloud(String id,double x,double y,double z,double radius) {
        return GameServer.server && HandGrenadeSmokeSight.cloud(id,x,y,z,radius);
    }
    public static void smokeDrop(String id) {
        if (GameServer.server) HandGrenadeSmokeSight.drop(id);
    }
    @Patch(className="zombie.characters.IsoGameCharacter",methodName="CanSee",strictMatch=true)
    public static final class Perception {
        @Patch.OnExit
        public static void exit(@Patch.This Object actor,@Patch.Argument(0) Object target,@Patch.Return(readOnly=false) boolean value) {
            if (!GameServer.server) return;
            value=HandGrenadeSmokeSight.perception(actor,target,value);
        }
    }
    @Patch(className="zombie.characters.IsoZombie",methodName="spotted",strictMatch=true)
    public static final class Spotting {
        @Patch.OnEnter(skipOn=true)
        public static boolean enter(@Patch.This Object actor,@Patch.Argument(0) Object target,@Patch.Argument(1) boolean forced) {
            if (!GameServer.server) return false;
            return HandGrenadeSmokeSight.spotting(actor,target);
        }
    }
    public static void stampSmoke(IsoFire fire) {
        if (!GameServer.server) return;
        HandGrenadeSmokeSight.stamp(fire);
    }
    @Patch(className="zombie.iso.objects.IsoFire",methodName="TestVision",strictMatch=true)
    public static final class Vision {
        @Patch.OnExit
        public static void exit(@Patch.This IsoFire fire,@Patch.Argument(0) zombie.iso.IsoGridSquare from,
                @Patch.Argument(1) zombie.iso.IsoGridSquare to,@Patch.Return(readOnly=false) IsoObject.VisionResult value) {
            if (!GameServer.server) return;
            value=HandGrenadeSmokeSight.vision(fire,value);
        }
    }
    @Patch(className="zombie.iso.objects.IsoFire",methodName="addToWorld",strictMatch=true)
    public static final class Load {
        @Patch.OnExit
        public static void exit(@Patch.This IsoFire fire) {
            if (!GameServer.server) return;
            HandGrenadeSmokeSight.loaded(fire);
        }
    }
}
