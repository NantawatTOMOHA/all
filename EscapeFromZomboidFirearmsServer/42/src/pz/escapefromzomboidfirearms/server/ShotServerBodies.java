package pz.escapefromzomboidfirearms.server;

import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import pz.escapefromzomboidfirearms.zb.ShotBodies;
import pz.escapefromzomboidfirearms.zb.ShotContacts.Capsule;
import pz.escapefromzomboidfirearms.zb.ShotContacts.Collider;
import pz.escapefromzomboidfirearms.zb.ShotContactsPz;
import pz.escapefromzomboidfirearms.zb.ShotSnapshot;
import pz.escapefromzomboidfirearms.zb.ShotSnapshot.Id;
import pz.escapefromzomboidfirearms.zb.ShotSnapshot.Segment;
import pz.escapefromzomboidfirearms.zb.ShotSnapshot.TargetKind;
import pz.escapefromzomboidfirearms.zb.ShotTargets;
import pz.escapefromzomboidfirearms.zb.TarkovBallistics;
import pz.escapefromzomboidfirearms.zb.TarkovBallistics.Vec3;
import zombie.characters.IsoGameCharacter;
import zombie.characters.IsoPlayer;
import zombie.characters.IsoZombie;
import zombie.network.GameServer;
import zombie.network.ServerMap;
import zombie.popman.animal.AnimalInstanceManager;

/** Character colliders of a server flight: the bodies the shooter drew, each kept only after
 * the server's own character agreed with it (ShotBodies.check). An unreported or refused
 * character is not traced by this flight; it is counted, never replaced by a guessed body. */
final class ShotServerBodies implements ShotContactsPz.Bodies {
    private record Entry(String identity,IsoGameCharacter character,ShotBodies.Body body,Vec3 min,Vec3 max) { }
    private final ShotTargets targets;
    private final ShotBodies.Limits limits;
    private final Map<Id,List<Entry>> shots=new HashMap<>();
    long reported,kept,refused;
    String lastRefusal="none";
    private long refusalLogged,refusalQuiet;
    ShotServerBodies(ShotTargets targets) { this(targets,null); }
    ShotServerBodies(ShotTargets targets,ShotBodies.Limits limits) { this.targets=targets;this.limits=limits; }

    /** The server's character of a reported body: players and zombies by their maps, animals by AnimalInstanceManager
     * (their own ID space; an animal ID may equal a player's or a zombie's, the kind tells them apart). */
    static IsoGameCharacter resolve(int kind,int onlineId) {
        if (kind==ShotBodies.PLAYER) return GameServer.IDToPlayerMap.get((short)onlineId);
        if (kind==ShotBodies.ANIMAL) return AnimalInstanceManager.getInstance().get((short)onlineId);
        return ServerMap.instance==null?null:ServerMap.instance.zombieMap.get((short)onlineId);
    }
    /** The reported kind is the server character's own (an IsoAnimal is an IsoPlayer in B42, never a PLAYER body). */
    static boolean sameKind(int kind,IsoGameCharacter character) {
        boolean animal=character instanceof zombie.characters.animals.IsoAnimal;
        return kind==ShotBodies.ANIMAL?animal:kind==ShotBodies.PLAYER?character instanceof IsoPlayer && !animal
                :kind==ShotBodies.ZOMBIE && character instanceof IsoZombie;
    }
    synchronized void register(ShotSnapshot shot,List<ShotBodies.Body> bodies,IsoGameCharacter shooter) {
        ArrayList<Entry> rows=new ArrayList<>();
        for (ShotBodies.Body body:bodies) {
            reported++;
            IsoGameCharacter character=resolve(body.kind(),body.onlineId());
            boolean clientOwned=character instanceof IsoZombie z && (z.getOwner()!=null || z.getOwnerPlayer()!=null);
            ShotBodies.Limits effective=ShotBodies.serverLimits(body.kind(),clientOwned,limits);
            String refusal=character==null?"body-unknown":character==shooter?"body-shooter"
                    :!sameKind(body.kind(),character)?"body-kind"
                    :ShotBodies.check(body,shot.pose().muzzlePz(),character.getX(),character.getY(),character.getZ(),effective);
            if (refusal!=null) {
                refused++;lastRefusal=refusal;
                long now=System.nanoTime();
                if (refusalLogged==0 || now-refusalLogged>=1_000_000_000L) {
                    double rootDistM=Double.NaN;
                    if (character!=null) {
                        double dx=(body.root().x()-character.getX())*TarkovBallistics.METRES_PER_CELL;
                        double dy=(body.root().y()-character.getY())*TarkovBallistics.METRES_PER_CELL;
                        rootDistM=Math.hypot(dx,dy);
                    }
                    System.out.println("[TW-SHOT-MP] body refused reason="+refusal+" kind="+body.kind()
                            +" id="+body.onlineId()+" owned="+clientOwned
                            +String.format(java.util.Locale.ROOT," rootDistM=%.2f limitM=%.2f",rootDistM,effective.rootMetres())
                            +(refusalQuiet>0?" unlogged="+refusalQuiet:""));
                    refusalLogged=now;refusalQuiet=0;
                } else {
                    refusalQuiet++;
                }
                continue;
            }
            float[] lo={Float.MAX_VALUE,Float.MAX_VALUE,Float.MAX_VALUE},hi={-Float.MAX_VALUE,-Float.MAX_VALUE,-Float.MAX_VALUE};
            for (ShotBodies.Zone zone:body.zones()) for (Vec3 p:new Vec3[]{zone.a(),zone.b()}) {
                float r=zone.radius();
                lo[0]=Math.min(lo[0],p.x()-r);lo[1]=Math.min(lo[1],p.y()-r);lo[2]=Math.min(lo[2],p.z()-r);
                hi[0]=Math.max(hi[0],p.x()+r);hi[1]=Math.max(hi[1],p.y()+r);hi[2]=Math.max(hi[2],p.z()+r);
            }
            rows.add(new Entry(targets.identity(character),character,body,new Vec3(lo[0],lo[1],lo[2]),new Vec3(hi[0],hi[1],hi[2])));
            kept++;
        }
        if (shots.size()>=2048) shots.clear();
        shots.put(shot.id(),List.copyOf(rows));
    }
    synchronized void finished(Id id) { shots.remove(id); }
    synchronized void clear() { shots.clear(); }
    synchronized int active() { return shots.size(); }
    @Override public synchronized void colliders(ShotSnapshot shot,Segment segment,IsoGameCharacter attacker,List<Collider> out) {
        List<Entry> rows=shots.get(shot.id());
        if (rows==null) return;
        Vec3 a=segment.from(),b=segment.to();
        for (Entry row:rows) {
            if (row.character()==attacker) continue;
            if (Math.max(a.x(),b.x())<row.min().x() || Math.min(a.x(),b.x())>row.max().x()
                    || Math.max(a.y(),b.y())<row.min().y() || Math.min(a.y(),b.y())>row.max().y()
                    || Math.max(a.z(),b.z())<row.min().z() || Math.min(a.z(),b.z())>row.max().z()) continue;
            // A body the shooter reported dead (the death fall) is not refused; it stops the round like
            // any corpse contact, and the damage adapter refuses a dead target - the server never hurts or XP's it.
            boolean corpse=row.character().isDead();
            for (ShotBodies.Zone zone:row.body().zones()) {
                out.add(new Collider(row.identity(),TargetKind.CHARACTER,new Capsule(zone.a(),zone.b(),zone.radius()),zone.ragdoll(),zone.body(),
                        "native-body",(corpse?"corpse/":"")+"reported-by-shooter/server-checked/"+(row.body().kind()==ShotBodies.PLAYER?"player"
                                :row.body().kind()==ShotBodies.ANIMAL?"animal":"zombie")));
            }
        }
    }
    synchronized String status() {
        return "bodiesReported="+reported+" bodiesKept="+kept+" bodiesRefused="+refused+" lastBodyRefusal="+lastRefusal+" bodyShots="+shots.size();
    }
}
