package pz.escapefromzomboidfirearms.server;

import java.util.function.Consumer;
import zombie.CombatManager;
import pz.escapefromzomboidfirearms.zb.ShotDamagePz;
import pz.escapefromzomboidfirearms.zb.ShotHitWire;
import pz.escapefromzomboidfirearms.zb.ShotSnapshot;
import pz.escapefromzomboidfirearms.zb.ShotSnapshot.Contact;
import zombie.characters.IsoGameCharacter;
import zombie.characters.IsoPlayer;
import zombie.characters.IsoZombie;
import zombie.characters.animals.IsoAnimal;
import zombie.inventory.types.HandWeapon;
import zombie.network.fields.hit.Hit;

/** After the server applied a hit through PZ's own damage path, every client receives the
 * same native hit fields PZ relays for a client-reported hit: the target's hit reaction and
 * state (Character/Zombie/Player fields), the hit force and direction, damage and range
 * (WeaponHit), its fall. Clients run those fields through the native packet's own parse and
 * process, without its attack(): the round, muzzle flash and tracer already came with the
 * shooter's native shot. A player's wound and bleeding reach the victim by PZ's syncDamage.
 * Payload: kind byte (0 zombie, 1 player, 2 animal) + the target's online ID before the hit (short) + the
 * packet's native write(), and on a zombie the part the round struck (ShotHitWire.HitPart), Base64. A zombie the hit killed
 * keeps its ID for this message: its die(), and with it PZ's death sync, waits for the message (ShotDeathHold).
 */
final class ShotServerReplication implements ShotDamagePz.Replication {
    static final int ZOMBIE=ShotHitWire.ZOMBIE, PLAYER=ShotHitWire.PLAYER, ANIMAL=ShotHitWire.ANIMAL, MAX_BYTES=ShotHitWire.MAX_BYTES;
    private final Consumer<String> sink;
    final ShotDeathHold<IsoZombie> deaths;
    long sent,skipped;
    String last="none";
    ShotServerReplication(Consumer<String> sink,Consumer<IsoZombie> die) { this.sink=sink;deaths=new ShotDeathHold<>(die); }
    @Override public void beforeHit(IsoGameCharacter target) {
        if (target instanceof IsoZombie zombie) deaths.hold(zombie);
    }
    @Override public void afterHit(IsoGameCharacter target) {
        if (target instanceof IsoZombie zombie) deaths.settled(zombie,zombie.isDead());
    }
    @Override public void hit(ShotSnapshot shot,Contact contact,IsoGameCharacter attacker,IsoGameCharacter target,int targetId,
            HandWeapon view,float damage,float range) throws Exception {
        if (!(attacker instanceof IsoPlayer shooter)) { skipped++;last="attacker-not-player";return; }
        // The packet names the shooter's real weapon (clients resolve it in the shooter's hands); the
        // detached damage copy only carried this contact's scaled stats.
        HandWeapon weapon=shooter.getPrimaryHandItem() instanceof HandWeapon held && held.getID()==shot.weapon().id()?held:null;
        if (weapon==null) { skipped++;last="weapon-not-in-hands";return; }
        Hit hit=ShotHitWire.fields(damage,target,contact.bodyPart());
        // A player's scoped wound was synced inside DamageFromWeapon; send() resyncs after the Tarkov bleeding.
        send(shooter,weapon,target,targetId,hit,damage,ShotHitWire.part(shot,contact,target.isDead()));
    }
    /** A fallback hit by PZ's own path (no Tarkov contact): the same native fields to every client. */
    void vanilla(IsoPlayer shooter,HandWeapon weapon,IsoGameCharacter target,int targetId,float damage,float range) throws Exception {
        Hit hit=new Hit();
        hit.set(target.getHitForce(),target.getHitDir().x,target.getHitDir().y,
                new CombatManager.HitData((byte)0,false,false,false,true),false,damage);
        send(shooter,weapon,target,targetId,hit,damage,null);
    }
    private void send(IsoPlayer shooter,HandWeapon weapon,IsoGameCharacter target,int targetId,Hit hit,float damage,ShotHitWire.HitPart part) throws Exception {
        // The encoder is shared with the shooter-side owner of a server without the mod's Java.
        String payload=ShotHitWire.hit(shooter,weapon,target,targetId,hit,part);
        if (payload==null) { skipped++;last="target-kind";return; }
        if (target instanceof IsoPlayer victim && !(target instanceof IsoAnimal)) victim.getNetworkCharacterAI().syncDamage();
        sink.accept(payload);
        sent++;last="target="+targetId+" dead="+target.isDead()+" damage="+damage+" reaction="+target.getHitReaction();
    }
    String status() { return "hitsReplicated="+sent+" hitsNotReplicated="+skipped+" lastReplication={"+last+"} "+deaths.status(); }
}
