package pz.escapefromzomboidfirearms.server;

import java.lang.reflect.Method;
import java.lang.reflect.Field;
import java.lang.ref.WeakReference;
import java.util.ArrayDeque;
import java.util.List;
import java.util.HashMap;
import java.util.Map;
import java.util.HashSet;
import java.util.UUID;
import java.util.WeakHashMap;
import pz.escapefromzomboidfirearms.zb.ShotProtocol.NativeCounter;
import pz.escapefromzomboidfirearms.zb.ShotProtocol.NativeWitness;
import zombie.characters.IsoPlayer;
import zombie.inventory.types.HandWeapon;
import zombie.network.IConnection;
import zombie.network.packets.hit.PlayerHit;
import zombie.network.packets.hit.PlayerHitSquarePacket;
import zombie.network.GameServer;

/** Dedicated bootstrap with no render, Viewpoint, client patch or client exposer
 * dependencies. Diagnostic observations never manufacture an authority proof; the live
 * owner (ShotServerLive, sandbox ViewpointBallistics = live: 3 Viewpoint first person, 4 Viewpoint
 * and isometric) keeps its own native stream, pose checks, server flight and native
 * damage/replication adapters.
 */
public final class ShotServerRuntime {
    private static boolean started,abi,failed,diagnostics;
    private static int mode=2;
    private static String session="not-started",reason="not-started";
    private static long nativeEvents,duplicates,errors,frames;
    private record BoneFrame(long frame,long nanos,float delta) { }
    private record Observation(Object actor,NativeCounter counter,long epoch,HashSet<Long> seen,long[] high) { }
    private static final WeakHashMap<Object,BoneFrame> animations=new WeakHashMap<>();
    private static final WeakHashMap<Object,Boolean> wounds=new WeakHashMap<>();
    private static final WeakHashMap<Object,long[]> replication=new WeakHashMap<>();
    private static final Map<Integer,Observation> observations=new HashMap<>();
    private static final Map<Integer,Long> epochs=new HashMap<>();
    private static ShotServerLive live;
    private static boolean liveTried;
    private static String liveReason="live-off";
    private record Validated(Object packet,IConnection connection) { }
    private static final ThreadLocal<Validated> validated=new ThreadLocal<>();
    private static final class NativePacket {
        final Object packet;
        PlayerHit field;
        HandWeapon weapon;
        ShotServerLive.Vanilla fallback;
        int ordinal=-1;
        boolean square,used;
        NativePacket(Object packet) { this.packet=packet; }
    }
    private static final ThreadLocal<ArrayDeque<NativePacket>> nativePackets=ThreadLocal.withInitial(ArrayDeque::new);
    private static final class WitnessStream {
        final WeakReference<IsoPlayer> actor;
        final NativeCounter counter;
        final HashSet<Long> seen=new HashSet<>();
        final long base;
        long high;
        WitnessStream(IsoPlayer actor,long negotiatedBase) {
            if (negotiatedBase<256) throw new IllegalArgumentException("Witness epoch baseline");
            this.actor=new WeakReference<>(actor);base=high=negotiatedBase;counter=new NativeCounter(high);
        }
        boolean accept(int ordinal) {
            if (ordinal<0 || ordinal>255) return false;
            int delta=(ordinal-(int)(high&255)+256)&255;
            int window=ShotServerLive.LIMITS.reorderWindow();
            // Reject forward jumps before NativeCounter can mutate its high-water mark.
            if (delta<=128 && delta>window) throw new IllegalStateException("Native witness window");
            if (delta>128 && 256-delta>=window) return false;
            long serial=counter.observe(ordinal);
            if (Long.compareUnsigned(serial,base)<=0) return false;
            if (Long.compareUnsigned(serial,high)>0) high=serial;
            else if (Long.compareUnsigned(high-serial,window)>=0) return false;
            long fence=high;seen.removeIf(value->Long.compareUnsigned(fence-value,window)>=0);
            return seen.add(serial);
        }
    }
    // Mirrors the old engine-owned per-actor byte lifetime, but only stores values actually observed in native packets.
    private static final Map<Integer,WitnessStream> witnessStreams=new HashMap<>();
    private record WitnessAgreement(WeakReference<IsoPlayer> actor,WeakReference<IConnection> connection) { }
    private static final Map<Integer,WitnessAgreement> witnessAgreements=new HashMap<>();
    public static synchronized void negotiateWitness(IsoPlayer actor,long negotiatedBase) {
        IConnection connection=GameServer.getConnectionFromPlayer(actor);
        if (connection==null) return;
        int id=actor.getOnlineID();
        witnessStreams.put(id,new WitnessStream(actor,negotiatedBase));
        witnessAgreements.put(id,new WitnessAgreement(new WeakReference<>(actor),new WeakReference<>(connection)));
        observations.remove(id);
    }
    private static synchronized boolean agreedWitness(IsoPlayer actor,IConnection connection) {
        WitnessAgreement agreement=witnessAgreements.get((int)actor.getOnlineID());
        return agreement!=null && agreement.actor().get()==actor && agreement.connection().get()==connection;
    }
    private ShotServerRuntime() { }

    public static synchronized void start() {
        if (!GameServer.server || started) return;started=true;
        session=UUID.randomUUID().toString();
        try {
            ClassLoader loader=ShotServerRuntime.class.getClassLoader();
            Class<?> field=Class.forName("zombie.network.fields.hit.Player",false,loader);
            Class<?> weapon=Class.forName("zombie.inventory.types.HandWeapon",false,loader);
            field.getMethod("attack",weapon,boolean.class);
            field.getMethod("getPlayer");
            Class<?> packet=Class.forName("zombie.network.packets.hit.PlayerHitPacket",false,loader);
            packet.getMethod("processServer",zombie.network.PacketTypes.PacketType.class,zombie.core.raknet.UdpConnection.class);
            packet.getMethod("isConsistent",IConnection.class);
            if (packet.getDeclaredField("packets").getType()!=List.class) throw new NoSuchFieldException("Native packet list");
            Class<?> player=Class.forName("zombie.characters.IsoPlayer",false,loader);
            player.getMethod("getOnlineID");player.getMethod("getNetworkCharacterAI");
            Class<?> ai=Class.forName("zombie.characters.NetworkPlayerAI",false,loader);
            ai.getMethod("getRelatedPlayer");ai.getMethod("syncDamage");ai.getMethod("syncHealth");
            weapon.getMethod("getAmmoType");weapon.getMethod("getCurrentAmmoCount");
            weapon.getMethod("isRoundChambered");weapon.getMethod("getID");weapon.getMethod("getFullType");
            Class<?> animation=Class.forName("zombie.core.skinnedmodel.animation.AnimationPlayer",false,loader);
            animation.getMethod("Update",float.class);animation.getMethod("isReady");
            animation.getMethod("isBoneTransformsNeedFirstFrame");animation.getMethod("getBoneTransformsTimeDelta");
            abi=true;reason="live-off";
        } catch (Throwable error) { failed=true;reason="server-ABI:"+error.getClass().getSimpleName(); }
        System.out.println("[TW-SHOT-MP] bootstrap "+status());
    }
    private static Object call(Object target,String name) throws Exception { return target.getClass().getMethod(name).invoke(target); }
    private static int integer(Object target,String name) throws Exception { return ((Number)call(target,name)).intValue(); }
    private static double number(Object target,String name) throws Exception { return ((Number)call(target,name)).doubleValue(); }
    private static Object field(Object object,String name) throws ReflectiveOperationException {
        for (Class<?> type=object.getClass();type!=null;type=type.getSuperclass()) {
            try { Field value=type.getDeclaredField(name);value.setAccessible(true);return value.get(object); }
            catch (NoSuchFieldException absent) { }
        }
        throw new NoSuchFieldException(name);
    }
    public static void nativeValidated(Object packet,IConnection connection,boolean consistent) {
        if (!GameServer.server) return;
        if (consistent && connection!=null) validated.set(new Validated(packet,connection));else validated.remove();
    }
    public static void nativePacketBegin(Object packet,IConnection connection) {
        NativePacket context=new NativePacket(packet);nativePackets.get().push(context);
        Validated proof=validated.get();validated.remove();
        if (!GameServer.server || proof==null || proof.packet()!=packet || proof.connection()!=connection) return;
        try {
            Object value=field(packet,"packets");
            if (!(value instanceof List<?> list) || list.size()!=1) return;
            Object nested=field(list.getFirst(),"playerHitPacket");
            if (!(nested instanceof PlayerHit hit) || !(hit instanceof PlayerHitSquarePacket) || hit.getHitCount()!=0) return;
            IsoPlayer actor=hit.getPlayer();HandWeapon weapon=hit.getHandWeapon();
            if (actor==null || weapon==null || !weapon.isAimedFirearm() || GameServer.getConnectionFromPlayer(actor)!=connection) return;
            context.field=hit;context.weapon=weapon;context.square=true;
            context.fallback=ShotServerLive.claimed(hit,weapon);
            boolean agreed=agreedWitness(actor,connection);
            int found=-1;boolean malformed=false;
            var metadata=new java.util.ArrayList<Integer>();
            var rows=hit.getHitList();
            for (int i=0;i<rows.size();i++) {
                var row=rows.get(i);if (row==null) continue;
                // Private fallback is captured above. No project metadata may reach processWielder or observers.
                if (row.chance>=1000 && row.chance<=1100) { metadata.add(i);continue; }
                int ordinal=NativeWitness.ordinal(row.chance);
                if (ordinal<0) continue;
                if (row.getObject()!=actor || found!=-1) malformed=true;
                metadata.add(i);
                found=ordinal;
            }
            for (int i=metadata.size()-1;i>=0;i--) rows.remove((int)metadata.get(i));
            if (agreed && !malformed && found>=0) {
                context.ordinal=found;
            }
        } catch (ReflectiveOperationException|RuntimeException error) {
            System.out.println("[TW-SHOT-MP] native witness unavailable "+error.getClass().getSimpleName());
        }
    }
    public static void nativePacketEnd(Object packet) {
        var stack=nativePackets.get();NativePacket context=stack.peek();
        if (context==null || context.packet!=packet) { nativePackets.remove();return; }
        stack.pop();if (stack.isEmpty()) nativePackets.remove();
    }
    public static void nativeEvent(String event,Object actor,Object weapon) {
        if (!GameServer.server || !"OnWeaponSwingHitPoint".equals(event)) return;
        NativePacket context=nativePackets.get().peek();
        if (context==null || context.used || context.field==null || context.field.getPlayer()!=actor || context.weapon!=weapon) return;
        context.used=true;
        if (context.ordinal<0) { if (live!=null && context.square) live.unwitnessed(context.fallback);return; }
        synchronized (ShotServerRuntime.class) {
            IsoPlayer player=context.field.getPlayer();int id=player.getOnlineID();
            WitnessStream stream=witnessStreams.get(id);
            if (stream==null || stream.actor.get()!=player) return;
            try { if (!stream.accept(context.ordinal)) { duplicates++;return; } }
            catch (IllegalArgumentException error) { return; }
            catch (IllegalStateException error) {
                // Keep the last safe witness base. Closing only this live stream lets existing Lua request Rehello.
                try { if (live!=null) live.resyncWitness(player,context.fallback); }
                catch (RuntimeException|LinkageError failure) {
                    System.out.println("[TW-SHOT-MP] native witness resync unavailable "+failure.getClass().getSimpleName());
                }
                return;
            }
            // The original validated native event is executing now; observe still requires the existing native preparation.
            observe(context.field,context.weapon,false,(byte)context.ordinal,1);
        }
    }
    public static synchronized int lastWitness(IsoPlayer actor) {
        WitnessStream stream=witnessStreams.get((int)actor.getOnlineID());
        return stream!=null && stream.actor.get()==actor?(int)(stream.high&255):0;
    }
    public static synchronized void options(int value,boolean debug,boolean enabled) {
        if (!GameServer.server) return;
        start();int next=value>=1 && value<=4?value:1;
        // 3 and 4 are the same live owner; only its isometric policy differs.
        if (liveMode(next)!=liveMode(mode)) liveTried=false;
        mode=next;diagnostics=abi && !failed && debug && enabled;
        if (!diagnostics) { animations.clear();wounds.clear(); }
        if (!liveMode(mode)) { live=null;liveReason=mode==2?"live-off:shadow":"live-off";return; }
        if (live==null && !liveTried && abi) {
            liveTried=true;
            try { live=ShotServerLive.create();liveReason="live"; }
            catch (Throwable error) { live=null;liveReason="live-unavailable:"+error.getClass().getSimpleName();
                System.out.println("[TW-SHOT-MP] live unavailable "+error); }
            System.out.println("[TW-SHOT-MP] live "+status());
        }
        if (live!=null) live.server.isometric(mode==4);
    }
    private static boolean liveMode(int value) { return value==3 || value==4; }
    static boolean liveReady() { return live!=null && live.ready(); }
    /** Called BEFORE Player.attack's native OnWeaponSwingHitPoint listeners.
     * This captures the original ammo type, never an AmmoList reread after fire. */
    public static synchronized void observe(Object field,Object weapon,boolean pvp,byte shot,int count) {
        if (!GameServer.server) return;
        if (!started) start();
        // The live owner keeps its own native stream; a diagnostic observer failure cannot close it.
        NativePacket context=nativePackets.get().peek();
        if (live!=null && weapon!=null && count>=1) live.observeNative(field,weapon,shot&255,
                context!=null && context.field==field && context.weapon==weapon?context.fallback:null);
        if (!abi || failed || mode==1 || weapon==null || count<1) return;
        try {
            if (!Boolean.TRUE.equals(call(weapon,"isAimedFirearm"))) return;
            Object actor=call(field,"getPlayer");if (actor==null) return;
            int shooter=integer(actor,"getOnlineID");
            Observation stream=observations.get(shooter);
            if (stream==null || stream.actor()!=actor) {
                long epoch=epochs.getOrDefault(shooter,0L)+1;
                if (epoch==0) throw new IllegalStateException("Native epoch exhausted");
                epochs.put(shooter,epoch);
                // Native byte is not a globally unique ID. The first observation
                // establishes a base, and no wire admission exists in this seam.
                int previous=((shot&255)+255)&255;
                stream=new Observation(actor,new NativeCounter(previous),epoch,new HashSet<>(),new long[]{previous});observations.put(shooter,stream);
            }
            long serial=stream.counter().observe(shot&255);
            long high=stream.high()[0];
            if (Long.compareUnsigned(serial,high)>0) {
                if (Long.compareUnsigned(serial-high,64)>0) throw new IllegalStateException("Native observation gap");
                stream.high()[0]=serial;
            } else if (Long.compareUnsigned(high-serial,64)>=0) throw new IllegalStateException("Native observation age");
            long fence=stream.high()[0];stream.seen().removeIf(value->Long.compareUnsigned(fence-value,64)>=0);
            if (!stream.seen().add(serial)) { duplicates++;return; }
            nativeEvents++;
            if (diagnostics) {
                Object ammo=call(weapon,"getAmmoType");
                System.out.println("[TW-SHOT-MP] native session="+session+" epoch="+Long.toUnsignedString(stream.epoch())
                        +" shooter="+shooter+" serial="+Long.toUnsignedString(serial)+" nativeByte="+(shot&255)
                        +" weapon="+integer(weapon,"getID")+" type="+call(weapon,"getFullType")
                        +" ammo="+(ammo==null?"unavailable":call(ammo,"getItemKey"))+" count="+integer(weapon,"getCurrentAmmoCount")
                        +" chamber="+call(weapon,"isRoundChambered")+" phase=before-native-listeners live="+liveReady());
                probeNearby(actor);
            }
        } catch (Throwable error) { errors++;failed=true;reason="native-observer:"+error.getClass().getSimpleName();
            System.out.println("[TW-SHOT-MP] observer disabled "+reason); }
    }
    public static synchronized void animationUpdated(Object animation,float dt) {
        if (!GameServer.server) return;
        if (diagnostics && animation!=null && Float.isFinite(dt)) animations.put(animation,new BoneFrame(++frames,System.nanoTime(),dt));
    }
    /** Counts native replication entry only; it does not send another packet or
     * claim that the owning client received/applied one. */
    public static synchronized void replication(Object ai,boolean health) {
        if (!GameServer.server) return;
        if (!diagnostics || ai==null) return;
        try {
            Object target=call(ai,"getRelatedPlayer");
            if (!wounds.containsKey(target)) return;
            long[] counts=replication.computeIfAbsent(target,key->new long[2]);counts[health?1:0]++;
            System.out.println("[TW-SHOT-MP] native-sync target="+identity(target)+" method="+(health?"syncHealth":"syncDamage")
                    +" damageCalls="+counts[0]+" healthCalls="+counts[1]+" clientReceipt=UNKNOWN");
        } catch (Throwable error) { System.out.println("[TW-SHOT-MP] native-sync probe ERROR="+error.getClass().getSimpleName()); }
    }
    private static boolean authorized(Object actor) throws Exception {
        return GameServer.server && diagnostics && actor!=null && Boolean.TRUE.equals(actor.getClass().getMethod("isAccessLevel",String.class).invoke(actor,"admin"));
    }
    public static synchronized boolean probe(Object admin) {
        if (!GameServer.server) return false;
        try { if (!authorized(admin)) return false;probeNearby(admin);return true; }
        catch (Throwable error) { System.out.println("[TW-SHOT-MP] probe failed "+error.getClass().getSimpleName());return false; }
    }
    private static void probeNearby(Object actor) throws Exception {
        // B42.21 IsoCell.getObjectList() is a Set (no get(int)); iterate it (vp-mp-native-11-m5).
        Object cell=call(actor,"getCell"),objects=call(cell,"getObjectList");int sampled=0;
        if (!(objects instanceof Iterable<?> iterable)) throw new IllegalStateException("object list not iterable");
        for (Object target : iterable) {
            if (sampled>=64) break;
            if (target==null || !(target.getClass().getName().equals("zombie.characters.IsoZombie")
                    || target.getClass().getName().equals("zombie.characters.IsoPlayer"))) continue;
            double dx=number(target,"getX")-number(actor,"getX"),dy=number(target,"getY")-number(actor,"getY");
            if (dx*dx+dy*dy>32*32) continue;sampled++;
            Object animation=call(target,"getAnimationPlayer");BoneFrame frame=animation==null?null:animations.get(animation);
            long[] sync=replication.get(target);
            System.out.println("[TW-SHOT-MP] bones target="+target.getClass().getSimpleName()+" id="+identity(target)
                    +" ready="+(animation==null?false:call(animation,"isReady"))
                    +" firstFrame="+(animation==null?"UNKNOWN":call(animation,"isBoneTransformsNeedFirstFrame"))
                    +" frame="+(frame==null?"UNKNOWN":frame.frame())
                    +" ageNs="+(frame==null?"UNKNOWN":System.nanoTime()-frame.nanos())
                    +" boneDelta="+(animation==null?"UNKNOWN":call(animation,"getBoneTransformsTimeDelta"))
                    +" current=UNKNOWN health="+number(target,"getHealth")+" bodyHealth="+bodyHealth(target)
                    +" syncDamageCalls="+(sync==null?"UNKNOWN":sync[0])+" syncHealthCalls="+(sync==null?"UNKNOWN":sync[1])
                    +" replication=UNKNOWN");
        }
        System.out.println("[TW-SHOT-MP] probe sampled="+sampled+" radiusCells=32 live=false");
    }
    private static String identity(Object target) throws Exception {
        try { return String.valueOf(call(target,"getOnlineID")); }
        catch (NoSuchMethodException ignored) { return target.getClass().getSimpleName()+"@"+System.identityHashCode(target); }
    }
    private static String bodyHealth(Object target) {
        try { Object body=call(target,"getBodyDamage");return String.valueOf(call(body,"getOverallBodyHealth")); }
        catch (Exception error) { return "UNKNOWN"; }
    }
    /** Exactly one native Hit on an explicitly marked disposable QA target.
     * It measures the common Hit entry used by ShotDamagePz, not its full zone /
     * penetration adapter. Native replication stays UNKNOWN until client logs.
     * Never retries a mutation that threw after a possible native side effect. */
    public static synchronized String wound(Object admin,Object target) {
        if (!GameServer.server) return "REFUSED not-dedicated";
        try {
            if (!authorized(admin) || target==null || target==admin || wounds.containsKey(target)) return "REFUSED authorization/target/repeat";
            Object md=call(target,"getModData");
            Object marker=md.getClass().getMethod("rawget",Object.class).invoke(md,"TWShotMpFixture");
            if (!Boolean.TRUE.equals(marker) || Boolean.TRUE.equals(call(target,"isGodMod"))
                    || Boolean.TRUE.equals(call(target,"isInvulnerable")) || Boolean.TRUE.equals(call(target,"isDead"))) return "REFUSED fixture/protection";
            Object weapon=call(admin,"getPrimaryHandItem");
            ClassLoader loader=ShotServerRuntime.class.getClassLoader();
            Class<?> w=Class.forName("zombie.inventory.types.HandWeapon",false,loader),c=Class.forName("zombie.characters.IsoGameCharacter",false,loader);
            if (!w.isInstance(weapon) || !Boolean.TRUE.equals(call(weapon,"isAimedFirearm"))) return "REFUSED weapon";
            Class<?> combat=Class.forName("zombie.CombatManager",false,loader);
            Class<?> moving=Class.forName("zombie.iso.IsoMovingObject",false,loader);
            if (!Boolean.TRUE.equals(combat.getMethod("checkPVP",moving,moving,boolean.class).invoke(null,admin,target,false))) return "REFUSED PVP/safezone";
            double before=number(target,"getHealth"),damage=number(weapon,"getMinDamage");String bodyBefore=bodyHealth(target);
            if (!Double.isFinite(damage) || damage<=0) return "REFUSED native damage";
            Method hit=c.getMethod("Hit",w,c,float.class,boolean.class,float.class);
            wounds.put(target,true);
            Object hitResult=hit.invoke(target,weapon,admin,(float)damage,false,1f);
            String result="wound target="+identity(target)+" before="+before+" after="+number(target,"getHealth")
                    +" bodyBefore="+bodyBefore+" bodyAfter="+bodyHealth(target)+" hitResult="+hitResult
                    +" nativeHitCalls=1 replication=UNKNOWN path=ShotDamagePz.Hit-entry-only";
            System.out.println("[TW-SHOT-MP] "+result);return result;
        } catch (Throwable error) { String result="wound ERROR="+error.getClass().getSimpleName()+" retry=false replication=UNKNOWN";
            System.out.println("[TW-SHOT-MP] "+result);return result; }
    }
    public static synchronized String status() {
        if (!GameServer.server) return "abi=false live=false ready=false reason=not-dedicated";
        boolean ready=liveReady();
        return "session="+session+" mode="+mode+" abi="+abi+" live="+(live!=null)+" ready="+ready
            +" native="+nativeEvents+" duplicates="+duplicates+" errors="+errors+" diagnostics="+diagnostics
            +" reason="+(ready?"ready":live!=null?"live-not-ready:"+live.failure:failed?reason:liveReason)
            +(live==null?"":" {"+live.status()+"}"); }
    /** Live owner entries for server Lua (ShotServerLua); all inert unless the owner is live. */
    public static synchronized boolean ready() { return GameServer.server && liveReady(); }
    public static synchronized String hello(Object player,String challenge,int clientShot) {
        if (!GameServer.server || live==null || !(player instanceof zombie.characters.IsoPlayer p)) return "";
        try { return live.hello(p,challenge,clientShot); }
        catch (Throwable error) { live.fail("hello:"+error);return ""; }
    }
    public static synchronized boolean message(Object player,String payload) {
        if (!GameServer.server || live==null || !(player instanceof zombie.characters.IsoPlayer p)) return false;
        return live.message(p,payload);
    }
    public static synchronized boolean streaming(Object player) {
        return GameServer.server && live!=null && player instanceof zombie.characters.IsoPlayer p && live.streaming(p);
    }
    public static synchronized boolean takeAmmoRefused(Object player) {
        return GameServer.server && live!=null && player instanceof zombie.characters.IsoPlayer p && live.takeAmmoRefused(p);
    }
    public static synchronized void arm(Object player,Object weapon,Object params) {
        if (!GameServer.server || live==null || !(player instanceof zombie.characters.IsoPlayer p)) return;
        live.arm(p,weapon instanceof zombie.inventory.types.HandWeapon w?w:null,params instanceof se.krka.kahlua.vm.KahluaTable t?t:null);
    }
    public static synchronized void tick() { if (GameServer.server && live!=null) live.tick(); }
    /** ShotServerPatch.HeldDeath: a flown round's hit message has not left yet (ShotDeathHold). */
    public static synchronized boolean deathHeld(Object character) { return GameServer.server && live!=null && live.deathHeld(character); }
    public static synchronized String poll() { return GameServer.server && live!=null?live.poll():""; }
    public static synchronized void disconnect(int shooter) {
        if (!GameServer.server) return;
        witnessStreams.remove(shooter);witnessAgreements.remove(shooter);observations.remove(shooter);epochs.remove(shooter);
        if (live!=null) live.disconnect(shooter);
    }
    public static synchronized void reset() {
        if (!GameServer.server) return;
        observations.clear();epochs.clear();animations.clear();wounds.clear();replication.clear();session=UUID.randomUUID().toString();diagnostics=false;
        witnessStreams.clear();witnessAgreements.clear();validated.remove();nativePackets.remove();
        live=null;liveTried=false;liveReason=liveMode(mode)?"live-reset":"live-off";
    }
}
