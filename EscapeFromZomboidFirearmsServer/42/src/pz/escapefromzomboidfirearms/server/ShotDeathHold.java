package pz.escapefromzomboidfirearms.server;

import java.util.Iterator;
import java.util.LinkedHashMap;
import java.util.Map;
import java.util.function.Consumer;

/**
 * The death of a zombie a flown round killed waits one server tick for the round's hit message (Real Limbs).
 *
 * PZ's Hit runs die() at once on a server, and die() sends the death with the priority IMMEDIATE. The hit message leaves
 * later, by the server Lua's poll, with the priority HIGH. So the shooter's client always saw the death first: the zombie
 * was gone when the hit came, and whatever reads the part a round struck (Real Limbs) was never told about a killing round.
 * Vanilla has that order only for the other clients: its shooter runs the hit itself, before the death comes back.
 *
 * The order here: hold (before the Hit), settled (after it: a survivor is let go), the poll sends the hit message and finds
 * the outbound queue empty (drained), the next tick calls die. MAX_TICKS is the bound if the Lua stops polling: the zombie
 * must not stay undead, the order is the only thing lost then. Pure on its type (tools/check_reallimbs_hit.py).
 */
final class ShotDeathHold<T> {
    static final int MAX_TICKS=30;
    private static final class Entry {
        boolean settled,sent;
        int ticks;
    }
    private final Consumer<T> die;
    private final Map<T,Entry> held=new LinkedHashMap<>();
    long kept,released,timedOut;

    ShotDeathHold(Consumer<T> die) { this.die=die; }

    void hold(T target) {
        if (target!=null && !held.containsKey(target)) held.put(target,new Entry());
    }
    boolean held(T target) {
        return !held.isEmpty() && held.containsKey(target);
    }
    /** After the Hit: a target it did not kill is no longer held. */
    void settled(T target,boolean dead) {
        Entry entry=held.get(target);
        if (entry==null) return;
        if (!dead) { held.remove(target);return; }
        entry.settled=true;
        kept++;
    }
    /** The outbound queue is empty: every settled target's hit message has left. */
    void drained() {
        for (Entry entry:held.values()) if (entry.settled) entry.sent=true;
    }
    void tick() {
        if (held.isEmpty()) return;
        // die() may hold nothing new (a hold comes only from a flight's Hit), but it may reach held(): off the map first.
        Iterator<Map.Entry<T,Entry>> rows=held.entrySet().iterator();
        java.util.ArrayList<T> due=null;
        while (rows.hasNext()) {
            Map.Entry<T,Entry> row=rows.next();
            Entry entry=row.getValue();
            entry.ticks++;
            boolean late=entry.ticks>MAX_TICKS;
            if (entry.sent || late) {
                if (late && !entry.sent) timedOut++;
                if (due==null) due=new java.util.ArrayList<>();
                due.add(row.getKey());
                rows.remove();
            }
        }
        if (due==null) return;
        for (T target:due) {
            released++;
            die.accept(target);
        }
    }
    int size() { return held.size(); }
    String status() {
        return "deathsKept="+kept+" deathsReleased="+released+" deathsTimedOut="+timedOut+" deathsHeld="+held.size();
    }
}
