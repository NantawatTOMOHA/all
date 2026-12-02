package pz.escapefromzomboidfirearms.server;

import java.nio.ByteBuffer;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayDeque;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.UUID;
import pz.escapefromzomboidfirearms.zb.ShotBodies;
import pz.escapefromzomboidfirearms.zb.ShotContacts;
import pz.escapefromzomboidfirearms.zb.ShotContactsPz;
import pz.escapefromzomboidfirearms.zb.ShotDamage;
import pz.escapefromzomboidfirearms.zb.ShotDamagePz;
import pz.escapefromzomboidfirearms.zb.ShotHitWire;
import pz.escapefromzomboidfirearms.zb.ShotProtocol;
import pz.escapefromzomboidfirearms.zb.ShotProtocol.Preparation;
import pz.escapefromzomboidfirearms.zb.ShotServer;
import pz.escapefromzomboidfirearms.zb.ShotSnapshot;
import pz.escapefromzomboidfirearms.zb.ShotSnapshot.Contact;
import pz.escapefromzomboidfirearms.zb.ShotSnapshot.Id;
import pz.escapefromzomboidfirearms.zb.ShotSnapshot.ImpactKey;
import pz.escapefromzomboidfirearms.zb.ShotTargets;
import pz.escapefromzomboidfirearms.zb.TarkovBallisticsData;
import pz.escapefromzomboidfirearms.zb.TarkovPenetrationData;
import se.krka.kahlua.vm.KahluaTable;
import zombie.characters.IsoPlayer;
import zombie.gameStates.ChooseGameInfo;
import zombie.inventory.InventoryItem;
import zombie.inventory.types.HandWeapon;
import zombie.iso.IsoWorld;
import zombie.network.GameServer;

/** The dedicated server's owner of live MP shots (ViewpointBallistics = live). One instance
 * per server session; every entry runs on the server's main thread behind GameServer.server.
 * It loads the same TW_Ballistics/TW_Penetration resources as the clients, keeps the armed
 * assembly of each player (pushed by server Lua from the shared TW identity), observes the
 * native shot before its listeners, admits the shooter's intent, flies the B4/B5 chain in
 * the server world and applies every contact once through ShotDamagePz on the server.
 */
final class ShotServerLive {
    /** Calibration: docs/pending/MP_SHOT_LIVE_RU.md (pose limits measured in the MP harness). */
    static final ShotServer.Limits LIMITS=new ShotServer.Limits(2.5,0.5,2.6,100,3,2_000_000_000L,64);
    record Arm(int weaponId,String fullType,String key,String revision,List<ShotSnapshot.Part> parts) { }
    /** PZ's own selection of a claimed round (marked HitInfo chances in its native miss packet). */
    record Vanilla(IsoPlayer shooter,HandWeapon weapon,List<Object> targets,List<Integer> chances) { }
    final String session=UUID.randomUUID().toString();
    final TarkovBallisticsData data;
    final TarkovPenetrationData penetration;
    final String dataHash;
    final ShotTargets targets=new ShotTargets();
    final ShotServerBodies bodies=new ShotServerBodies(targets);
    final ShotServerReplication replication;
    final ShotContactsPz world;
    final ShotContacts contacts;
    final ShotDamagePz nativeDamage;
    final ShotDamage damage;
    final ShotServer server;
    private final long started=System.nanoTime();
    private final ArrayDeque<String> outbound=new ArrayDeque<>();
    private final Map<Integer,Arm> arms=new HashMap<>();
    private final Map<Integer,Long> epochs=new HashMap<>();
    private final Set<Integer> ammoRefused=new HashSet<>();
    private Set<ImpactKey> batch=Set.of();
    private long reliefLogged,reliefQuiet,refusalLogged,refusalQuiet;
    String failure="none",lastFallback="none",lastMessageError="none",lastRefusal="none";
    long observed,evidence,hellos,messages,messageErrors,unarmed,applied,fallbacks,fallbackHits,marks,bodyContacts,refusals;

    private ShotServerLive(TarkovBallisticsData data,TarkovPenetrationData penetration) {
        this.data=data;this.penetration=penetration;
        dataHash=data.gunplaySha256+":"+data.inputsSha256;
        replication=new ShotServerReplication(payload->queue(-2,"Hit",payload),this::dieHeld);
        world=new ShotContactsPz(()->IsoWorld.instance==null?null:IsoWorld.instance.currentCell,targets,
                s->GameServer.IDToPlayerMap.get((short)s.id().shooter()),this::fail,bodies);
        contacts=new ShotContacts(world);
        nativeDamage=new ShotDamagePz(world,penetration,ShotServerPvp::allowed,replication);
        // The protocol's ledger records each impact key once; ShotDamage consumes a one-use permit
        // for exactly the keys of the batch being committed (as the local SP integration does).
        ShotSnapshot.Ledger permitLedger=new ShotSnapshot.Ledger() {
            public boolean reserve(Id id,long expiry) { throw new UnsupportedOperationException("protocol reserves"); }
            public boolean nativeFire(Id id,int value) { throw new UnsupportedOperationException("protocol observes"); }
            public boolean impact(ImpactKey key) { return batch.remove(key); }
            public void finish(Id id,String reason) { }
        };
        damage=new ShotDamage(nativeDamage,permitLedger,this::admitted,this::fail);
        damage.enabled(true);
        ShotSnapshot.Damage committed=new ShotSnapshot.Damage() {
            public boolean ready() { return damage.ready(); }
            public List<ImpactKey> commit(ShotSnapshot shot,List<Contact> hits) throws Exception {
                if (!batch.isEmpty()) throw new IllegalStateException("Nested server damage batch");
                batch=new HashSet<>();
                // Body contacts of the server flight (each pellet its own), whether or not PZ still hurts the target.
                for (Contact c:hits) { batch.add(c.key());if (c.kind()==ShotSnapshot.TargetKind.CHARACTER) bodyContacts++; }
                try { var result=damage.commit(shot,hits);applied+=result.size();return result; }
                finally { batch=Set.of(); }
            }
        };
        ShotServer.Native adapter=new ShotServer.Native() {
            public boolean ready() { return world.ready() && nativeDamage.ready(); }
            public ShotSnapshot.Contacts contacts() { return contacts; }
            public ShotSnapshot.Damage damage() { return committed; }
            public void bodies(ShotSnapshot shot,List<ShotBodies.Body> reported) {
                bodies.register(shot,reported,GameServer.IDToPlayerMap.get((short)shot.id().shooter()));
            }
            public void finished(Id id) { bodies.finished(id);damage.finish(id); }
            public void relief(ShotSnapshot shot,String fields) {
                // One line a second at most: an automatic burst of a server full of shooters stays readable.
                long now=System.nanoTime();
                if (now-reliefLogged<1_000_000_000L && reliefLogged!=0) { reliefQuiet++;return; }
                reliefLogged=now;
                var id=shot.id();
                System.out.println("[TW-SHOT-MP] relief shot="+id.shooter()+"/"+id.epochText()+"/"+id.sequenceText()+" "+fields
                        +(reliefQuiet>0?" unlogged="+reliefQuiet:""));
                reliefQuiet=0;
            }
            public void diagnostics(ShotSnapshot shot,List<pz.escapefromzomboidfirearms.zb.ShotPenetration.Diagnostic> events) {
                for (var event:events) mark(shot,event);
            }
            public void fallback(int shooter,ShotServer.Evidence evidence,String reason) {
                if (evidence.fallback() instanceof Vanilla vanilla) vanilla(vanilla,reason);
            }
            public void refused(ShotProtocol.FireIntent fire,ShotProtocol.NativeFire proof,String reason) {
                refusals++;lastRefusal=reason;
                // The round differs between the two copies of the weapon: server Lua tells the shooter this copy's.
                if (reason.endsWith(":nativeAmmoType")) ammoRefused.add(fire.shot().id().shooter());
                // One line a second at most, like the relief line: a whole refused magazine stays readable.
                long now=System.nanoTime();
                if (now-refusalLogged<1_000_000_000L && refusalLogged!=0) { refusalQuiet++;return; }
                refusalLogged=now;
                var shot=fire.shot();var own=proof.prepared();
                System.out.println("[TW-SHOT-MP] refused "+reason+" shooter="+shot.id().shooter()+" weapon="+own.weapon().fullType()
                        +" ammo="+shot.nativeAmmoType()+"/"+own.nativeAmmoType()+" (client/server)"
                        +" assembly="+shot.weapon().assemblyRevision()+"/"+own.weapon().assemblyRevision()+" (client/server)"
                        +(refusalQuiet>0?" unlogged="+refusalQuiet:""));
                refusalQuiet=0;
            }
        };
        long salt=new java.security.SecureRandom().nextLong();
        server=new ShotServer(session,dataHash,salt,adapter,data,penetration,LIMITS,
                (recipient,message)->queue(recipient,"Wire",ShotProtocol.wire(message)),System::nanoTime);
        server.mode(ShotServer.Mode.LIVE);
    }
    /** The active main mod's own resources, as each client loads them (ShotOwner.loadActive). */
    static ShotServerLive create() throws Exception {
        var mod=ChooseGameInfo.getModDetails("EscapeFromZomboidFirearms");
        if (mod==null) throw new IllegalStateException("main mod inactive");
        for (String root:new String[]{mod.getVersionDir(),mod.getCommonDir(),mod.getDir()}) {
            if (root==null || root.isBlank()) continue;
            Path file=Path.of(root).resolve(TarkovBallisticsData.RESOURCE);
            if (!Files.isRegularFile(file)) continue;
            var flight=TarkovBallisticsData.load(file);
            var pen=TarkovPenetrationData.load(file.resolveSibling("TW_Penetration.bin"));
            if (!flight.gunplaySha256.equals(pen.gunplaySha256) || !flight.inputsSha256.equals(pen.inputsSha256))
                throw new IllegalStateException("B4/B5 source hashes differ");
            return new ShotServerLive(flight,pen);
        }
        throw new IllegalStateException("ballistics resource unavailable");
    }
    private boolean admitted(ShotSnapshot shot) { return server!=null && server.protocol().ledger().contains(shot.id()); }
    void fail(String reason) { if ("none".equals(failure)) failure=reason;System.out.println("[TW-SHOT-MP] live failure "+reason); }
    boolean ready() { return "none".equals(failure) && server.ready(); }
    double seconds() { return (System.nanoTime()-started)/1e9; }
    private void queue(int recipient,String command,String payload) {
        if (outbound.size()>=8192) { fail("outbound-capacity");return; }
        outbound.addLast(recipient+"|"+command+"|"+payload);
    }
    String poll() {
        if (!outbound.isEmpty()) return outbound.removeFirst();
        replication.deaths.drained();
        return "";
    }
    boolean deathHeld(Object character) { return character instanceof zombie.characters.IsoZombie zombie && replication.deaths.held(zombie); }
    private void dieHeld(zombie.characters.IsoZombie zombie) {
        try { zombie.die(); }
        catch (RuntimeException | LinkageError error) { System.out.println("[TW-SHOT-MP] held death: "+error); }
    }

    /** Server Lua publishes the shared TW identity of each player's TW weapon in hand. */
    void arm(IsoPlayer player,HandWeapon weapon,KahluaTable params) {
        int shooter=player.getOnlineID();
        if (weapon==null || params==null) { arms.remove(shooter);return; }
        Object key=params.rawget("key"),revision=params.rawget("revision"),rows=params.rawget("parts");
        if (!(key instanceof String k) || !(revision instanceof String r) || !(rows instanceof KahluaTable list)) { arms.remove(shooter);return; }
        ArrayList<ShotSnapshot.Part> parts=new ArrayList<>();
        for (int i=1;list.rawget(i)!=null;i++) {
            if (!(list.rawget(i) instanceof KahluaTable p) || !(p.rawget("path") instanceof String path)
                    || !(p.rawget("tpl") instanceof String tpl) || !(p.rawget("id") instanceof Number id)) { arms.remove(shooter);return; }
            parts.add(new ShotSnapshot.Part(path,tpl,Integer.toUnsignedString(id.intValue())));
        }
        arms.put(shooter,new Arm(weapon.getID(),weapon.getFullType(),k,r,List.copyOf(parts)));
    }
    /** Shooter's handshake. clientShot is the shooter's own last native shot byte; the server
     * accepts it only within the reorder window ahead of the last byte it received. */
    String hello(IsoPlayer player,String challenge,int clientShot) throws Exception {
        if (!ready() || !ShotProtocol.NativeWitness.challenge(challenge) || challenge.length()>128) return "";
        int shooter=player.getOnlineID();
        int seen=ShotServerRuntime.lastWitness(player);
        int ahead=((clientShot&255)-seen+256)&255;
        // +256: the unwrapped serial of this epoch's base byte is never 0 (NativeCounter rejects 0).
        long base=256+(ahead<=LIMITS.reorderWindow()?clientShot&255:seen);
        server.disconnect(shooter);
        long epoch=epochs.merge(shooter,1L,Long::sum);
        var hello=server.connect(shooter,epoch,base,challenge);
        if (hello==null) return "";
        ShotServerRuntime.negotiateWitness(player,hello.nativeBase());
        hellos++;
        return ShotProtocol.wire(hello);
    }
    boolean message(IsoPlayer player,String payload) {
        // One malformed or refused client message never closes the owner for the other players.
        try { messages++;return server.protocol().receive(player.getOnlineID(),ShotProtocol.unwire(payload)); }
        catch (Exception error) { messageErrors++;lastMessageError=error.getClass().getSimpleName();return false; }
    }
    void disconnect(int shooter) { server.disconnect(shooter);arms.remove(shooter);ammoRefused.remove(shooter); }
    boolean streaming(IsoPlayer player) { return server.streaming(player.getOnlineID()); }
    /** True once after an intent of this player was refused for its round (server Lua answers with this copy's round). */
    boolean takeAmmoRefused(IsoPlayer player) { return ammoRefused.remove((int)player.getOnlineID()); }
    void observeNative(Object field,Object weapon,int nativeByte,Vanilla fallback) {
        if (field instanceof zombie.network.fields.hit.Player wielder && weapon instanceof HandWeapon gun && gun.isAimedFirearm()
                && wielder.getPlayer()!=null) observe(wielder.getPlayer(),gun,nativeByte,fallback);
    }
    /** A legacy marked miss without negotiated witness retains PZ's fallback, never custom-flight authority. */
    void unwitnessed(Vanilla fallback) {
        if (fallback!=null) vanilla(fallback,"native-witness-unavailable");
    }
    /** A received ordinal outside the forward window cannot poison high or leave a live stream silently stranded. */
    void resyncWitness(IsoPlayer player,Vanilla fallback) {
        server.disconnect(player.getOnlineID());
        unwitnessed(fallback);
    }
    /** One world/vehicle contact of the server flight for every client's ImpactMarks.remote: the shot's
     * muzzle, the contact in its metric frame, its outcome and the sprite of the struck object. */
    void mark(ShotSnapshot shot,pz.escapefromzomboidfirearms.zb.ShotPenetration.Diagnostic event) {
        var c=event.contact();
        if (c.kind()==ShotSnapshot.TargetKind.CHARACTER || c.kind()==ShotSnapshot.TargetKind.UNLOADED) return;
        // The encoder is shared with the shooter-side owner of a server without the mod's Java.
        try { queue(-2,"Mark",ShotHitWire.mark(shot,event,targets.resolve(c.key().target())));marks++; }
        catch (Exception error) { fail("mark:"+error); }
    }
    /** Marked entries (chance 1000..1100) exist only in the miss packet of a round a live client claimed. */
    static Vanilla claimed(zombie.network.fields.hit.Player wielder,HandWeapon gun) {
        ArrayList<Object> targets=new ArrayList<>();ArrayList<Integer> chances=new ArrayList<>();
        // PZArrayList.iterator() throws in B42.21: indexed reads only.
        var list=wielder.getHitList();
        for (int i=0;i<list.size();i++) {
            var hit=list.get(i);
            if (hit==null || hit.chance<1000 || hit.chance>1100 || hit.getObject()==null) continue;
            targets.add(hit.getObject());chances.add(hit.chance-1000);
        }
        return targets.isEmpty()?null:new Vanilla(wielder.getPlayer(),gun,List.copyOf(targets),List.copyOf(chances));
    }
    /** PZ's path for a claimed round the server will not fly: PZ's hit roll on the client's chance,
     * its firearm damage roll and range multiplier, its Hit, and the same replicated hit fields. */
    void vanilla(Vanilla v,String reason) {
        fallbacks++;lastFallback=reason+" targets="+v.targets().size();
        int max=Math.max(1,v.weapon().getMaxHitCount()),tried=0;
        for (int i=0;i<v.targets().size() && tried<max;i++) {
            tried++;
            if (!(v.targets().get(i) instanceof zombie.characters.IsoGameCharacter target) || target==v.shooter() || target.isDead()
                    || target.isGodMod() || target.isInvulnerable() || !ShotServerPvp.allowed(v.shooter(),target)) continue;
            if (zombie.core.random.Rand.Next(100)>v.chances().get(i)) continue;
            float min=v.weapon().getMinDamage(),max2=v.weapon().getMaxDamage();
            float damage=min==max2?min:zombie.core.random.Rand.Next(min,max2),range=v.weapon().isRangeFalloff()?2f:1f;
            try {
                int id=target.getOnlineID();
                float applied=target.Hit(v.weapon(),v.shooter(),damage,false,range);
                replication.vanilla(v.shooter(),v.weapon(),target,id,applied,range);
                fallbackHits++;
            } catch (Exception error) { fail("fallback:"+error);return; }
        }
        System.out.println("[TW-SHOT-MP] fallback "+lastFallback+" hits="+fallbackHits);
    }
    /** Player.attack OnEnter: the native shot reached the server, before OnWeaponSwingHitPoint. */
    void observe(IsoPlayer actor,HandWeapon weapon,int nativeByte,Vanilla vanilla) {
        if (!ready() || !server.streaming(actor.getOnlineID())) {
            // A claimed round the owner cannot fly any more still gets PZ's own hit.
            if (vanilla!=null) vanilla(vanilla,ready()?"no-stream":"owner-not-ready");
            if (ready()) server.nativeShot(actor.getOnlineID(),nativeByte);
            return;
        }
        observed++;
        Arm arm=arms.get((int)actor.getOnlineID());
        if (arm==null || arm.weaponId()!=weapon.getID() || !arm.fullType().equals(weapon.getFullType())) {
            unarmed++;server.nativeShot(actor.getOnlineID(),nativeByte);
            if (vanilla!=null) vanilla(vanilla,"unarmed");
            return;
        }
        try {
            var ammo=weapon.getAmmoType();
            Preparation prepared=prepare(arm,weapon,ammo==null?"":ammo.getItemKey());
            if (prepared==null) { unarmed++;server.nativeShot(actor.getOnlineID(),nativeByte);if (vanilla!=null) vanilla(vanilla,"unprepared");return; }
            var facing=actor.getForwardDirection();
            var pose=new ShotServer.ServerPose(actor.getX(),actor.getY(),actor.getZ(),facing.x,facing.y);
            if (server.observe(actor.getOnlineID(),nativeByte,new ShotServer.Evidence(prepared,pose,System.nanoTime(),seconds(),vanilla))) evidence++;
            else if (vanilla!=null && !server.streaming(actor.getOnlineID())) vanilla(vanilla,"stream-closed");
        } catch (Exception error) { fail("observe:"+error); }
    }
    /** The same derivation as the shooter's ShotOwner.prepare, from the server's own item. */
    Preparation prepare(Arm arm,HandWeapon weapon,String nativeAmmo) throws Exception {
        TarkovBallisticsData.Profile profile=null;
        for (var p:data.profiles.values()) if (nativeAmmo.equals(p.pzFullType()) || nativeAmmo.equals(p.ownFullType())) {
            if (profile!=null && !profile.ammoTpl().equals(p.ammoTpl())) return null;
            profile=p;
        }
        if (profile==null || data.ammo.get(profile.ammoTpl()).inert() || !data.weapons.containsKey(arm.key())) return null;
        List<String> tpls=arm.parts().stream().map(ShotSnapshot.Part::tpl).toList();
        if (tpls.stream().anyMatch(t->!data.modifiers.containsKey(t))) return null;
        var ammo=data.ammo.get(profile.ammoTpl());
        float factor=data.assemblySpeedFactor(arm.key(),tpls),dispersion=data.shotgunDispersion(arm.key(),tpls);
        var record=new ShotSnapshot.Weapon(weapon.getID(),weapon.getFullType(),arm.key(),data.weapons.get(arm.key()).tpl(),arm.revision(),0);
        return new Preparation(dataHash,record,arm.parts(),profile.ammoTpl(),nativeAmmo,profile.key(),ammo,factor,
                ammo.initialSpeed()*factor,dispersion,freeze(weapon));
    }
    static ShotSnapshot.NativeWeapon freeze(HandWeapon weapon) throws Exception {
        ByteBuffer buffer=ByteBuffer.allocate(262144);
        weapon.saveWithSize(buffer,false);
        byte[] bytes=Arrays.copyOf(buffer.array(),buffer.position());
        int version=IsoWorld.getWorldVersion();
        InventoryItem view=InventoryItem.loadItem(ByteBuffer.wrap(bytes),version);
        if (!(view instanceof HandWeapon copy) || copy==weapon || !copy.getFullType().equals(weapon.getFullType()))
            throw new IllegalStateException("server weapon snapshot");
        return new ShotSnapshot.NativeWeapon(version,bytes);
    }
    void tick() {
        replication.deaths.tick();
        if (!ready() && server.flights()==0) return;
        try { server.tick(seconds()); }
        catch (Exception error) { fail("tick:"+error); }
    }
    String status() {
        return "liveReady="+ready()+" failure="+failure+" "+server.status()+" observed="+observed+" evidence="+evidence
                +" unarmed="+unarmed+" applied="+applied+" fallbacks="+fallbacks+" fallbackHits="+fallbackHits+" bodyContacts="+bodyContacts
                +" lastFallback={"+lastFallback+"} refusals="+refusals+" lastRefusal={"+lastRefusal+"} marks="+marks+" hellos="+hellos+" messages="+messages+" messageErrors="+messageErrors
                +" lastMessageError="+lastMessageError+" arms="+arms.size()
                +" "+bodies.status()+" "+replication.status()+" outbound="+outbound.size()+" dataHash="+dataHash;
    }
}
