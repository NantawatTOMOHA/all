package pz.escapefromzomboidfirearms.server;

import zombie.network.GameServer;

/** Side-neutral archive, dedicated-only bootstrap. */
public final class Main {
    public static void main(String[] args) {
        if (!GameServer.server) return;
        ShotServerRuntime.start();
    }
}
