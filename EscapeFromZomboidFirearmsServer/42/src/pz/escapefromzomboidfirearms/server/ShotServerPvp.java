package pz.escapefromzomboidfirearms.server;

import zombie.characters.Faction;
import zombie.characters.IsoGameCharacter;
import zombie.characters.IsoPlayer;
import zombie.core.math.PZMath;
import zombie.iso.areas.NonPvpZone;
import zombie.network.ServerOptions;

/** Who a server-owned bullet may hurt (animals always, as vanilla). B42.21 checks PvP on the attacking client only:
 * CombatManager.checkPVP returns IsoPlayer.getCoopPVP() on a server. A server flight has
 * no such client decision, so the server applies the same rules itself: the PVP option,
 * god mode, the safety system (both enabled blocks), non-PvP zones at either player and
 * one faction (a ranged hit, so faction PvP never applies). Zombies are always hittable.
 */
public final class ShotServerPvp {
    private ShotServerPvp() { }
    public static boolean allowed(IsoGameCharacter attacker,IsoGameCharacter target) {
        return reason(attacker,target)==null;
    }
    public static String reason(IsoGameCharacter attacker,IsoGameCharacter target) {
        // An animal is an IsoPlayer in B42 but never a PvP target: vanilla checkPVP allows it outright.
        if (target instanceof zombie.characters.animals.IsoAnimal) return null;
        if (!(target instanceof IsoPlayer victim) || target.isZombie()) return null;
        if (!(attacker instanceof IsoPlayer shooter)) return "attacker-not-player";
        if (victim.isGodMod()) return "target-god-mode";
        if (!ServerOptions.instance.pvp.getValue()) return "server-pvp-off";
        if (ServerOptions.instance.safetySystem.getValue() && shooter.getSafety().isEnabled() && victim.getSafety().isEnabled())
            return "safety";
        if (NonPvpZone.getNonPvpZone(PZMath.fastfloor(victim.getX()),PZMath.fastfloor(victim.getY()))!=null) return "target-non-pvp-zone";
        if (NonPvpZone.getNonPvpZone(PZMath.fastfloor(shooter.getX()),PZMath.fastfloor(shooter.getY()))!=null) return "shooter-non-pvp-zone";
        Faction own=Faction.getPlayerFaction(shooter),other=Faction.getPlayerFaction(victim);
        if (other!=null && own==other) return "same-faction";
        return null;
    }
}
