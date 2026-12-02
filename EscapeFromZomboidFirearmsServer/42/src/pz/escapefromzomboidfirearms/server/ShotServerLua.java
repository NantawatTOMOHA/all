package pz.escapefromzomboidfirearms.server;

import me.zed_0xff.zombie_buddy.Exposer;
import zombie.network.GameServer;

/** Server Lua entries. Diagnostics stay admin/debug-only; the live owner's handshake,
 * messages, armed assemblies, ticks and outbound rows exist only on a dedicated server. */
@Exposer.LuaClass
public final class ShotServerLua {
    public static void options(int mode,boolean debug,boolean diagnostics) {
        if (!GameServer.server) return;
        ShotServerRuntime.options(mode,debug,diagnostics);
    }
    public static String status() {
        if (!GameServer.server) return "abi=false live=false ready=false reason=not-dedicated";
        return ShotServerRuntime.status();
    }
    public static boolean ready() {
        if (!GameServer.server) return false;
        return ShotServerRuntime.ready();
    }
    public static boolean probe(Object admin) {
        if (!GameServer.server) return false;
        return ShotServerRuntime.probe(admin);
    }
    public static String wound(Object admin,Object target) {
        if (!GameServer.server) return "REFUSED not-dedicated";
        return ShotServerRuntime.wound(admin,target);
    }
    public static String hello(Object player,String challenge,double clientShot) {
        if (!GameServer.server) return "";
        return ShotServerRuntime.hello(player,challenge,(int)clientShot);
    }
    public static boolean message(Object player,String payload) {
        if (!GameServer.server) return false;
        return ShotServerRuntime.message(player,payload);
    }
    public static boolean streaming(Object player) {
        if (!GameServer.server) return false;
        return ShotServerRuntime.streaming(player);
    }
    public static boolean takeAmmoRefused(Object player) {
        if (!GameServer.server) return false;
        return ShotServerRuntime.takeAmmoRefused(player);
    }
    public static void arm(Object player,Object weapon,Object params) {
        if (!GameServer.server) return;
        ShotServerRuntime.arm(player,weapon,params);
    }
    public static void tick() {
        if (!GameServer.server) return;
        ShotServerRuntime.tick();
    }
    public static String poll() {
        if (!GameServer.server) return "";
        return ShotServerRuntime.poll();
    }
    public static void disconnect(double shooter) {
        if (!GameServer.server) return;
        ShotServerRuntime.disconnect((int)shooter);
    }
    public static void reset() {
        if (!GameServer.server) return;
        ShotServerRuntime.reset();
    }
}
