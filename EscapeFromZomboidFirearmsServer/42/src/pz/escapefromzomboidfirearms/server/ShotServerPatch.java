package pz.escapefromzomboidfirearms.server;

import me.zed_0xff.zombie_buddy.Patch;
import zombie.network.GameServer;

/** Every inlined reference is public, including the declaring runtime class. */
public final class ShotServerPatch {
    @Patch(className="zombie.network.packets.hit.PlayerHitPacket",methodName="processServer",strictMatch=true)
    public static class NativeAttack {
        @Patch.OnEnter
        public static void enter(@Patch.This Object packet,@Patch.Argument(1) zombie.core.raknet.UdpConnection connection) {
            if (!GameServer.server) return;
            ShotServerRuntime.nativePacketBegin(packet,connection);
        }
        @Patch.OnExit(onThrowable=Throwable.class)
        public static void exit(@Patch.This Object packet) {
            if (GameServer.server) ShotServerRuntime.nativePacketEnd(packet);
        }
    }
    @Patch(className="zombie.network.packets.hit.PlayerHitPacket",methodName="isConsistent",strictMatch=true)
    public static class NativeValidated {
        @Patch.OnExit
        public static void exit(@Patch.This Object packet,@Patch.Argument(0) zombie.network.IConnection connection,
                @Patch.Return(readOnly=true) boolean consistent) {
            if (GameServer.server) ShotServerRuntime.nativeValidated(packet,connection,consistent);
        }
    }
    @Patch(className="zombie.Lua.LuaEventManager",methodName="triggerEvent",strictMatch=true)
    public static class NativeEvent {
        @Patch.OnEnter
        public static void enter(@Patch.Argument(0) String event,@Patch.Argument(1) Object actor,@Patch.Argument(2) Object weapon) {
            if (GameServer.server) ShotServerRuntime.nativeEvent(event,actor,weapon);
        }
    }
    @Patch(className="zombie.core.skinnedmodel.animation.AnimationPlayer",methodName="Update",strictMatch=true)
    public static class Bones {
        @Patch.OnExit
        public static void exit(@Patch.This Object animation,@Patch.Argument(0) float dt) {
            if (!GameServer.server) return;
            ShotServerRuntime.animationUpdated(animation,dt);
        }
    }
    // The exact wound zone (ShotDamageScope) and the both-hands damage of a live hit come from the
    // main mod's own PatchShotDamage.Wound/BothHands: its JAR loads on the dedicated server too. A
    // second copy here consumed the one-use zone first and skipped DamageFromWeapon (mplive-05).
    // A zombie a flown round killed dies a tick later, after the round's hit message (ShotDeathHold).
    @Patch(className="zombie.characters.IsoGameCharacter",methodName="die",strictMatch=true)
    public static class HeldDeath {
        @Patch.OnEnter(skipOn=true)
        public static boolean enter(@Patch.This Object character) {
            if (!GameServer.server) return false;
            return ShotServerRuntime.deathHeld(character);
        }
    }
    @Patch(className="zombie.characters.NetworkPlayerAI",methodName="syncDamage",strictMatch=true)
    public static class DamageSync {
        @Patch.OnEnter
        public static void enter(@Patch.This Object ai) {
            if (!GameServer.server) return;
            ShotServerRuntime.replication(ai,false);
        }
    }
    @Patch(className="zombie.characters.NetworkPlayerAI",methodName="syncHealth",strictMatch=true)
    public static class HealthSync {
        @Patch.OnEnter
        public static void enter(@Patch.This Object ai) {
            if (!GameServer.server) return;
            ShotServerRuntime.replication(ai,true);
        }
    }
}
