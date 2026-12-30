# Dual Companion — Courtship & Relationship Guide (B42.23)

> This guide documents the intended player journey. It does not claim that the current v0.5.1 movement prototype already exposes these interactions in-game.

## Relationship map
- Player → Companion 1
- Player → Companion 2
- Companion 1 ↔ Companion 2 (Close Friends only)

The two player routes are independent. Companion-to-companion romance is forbidden by design.

## How to court each companion
1. Build trust: keep promises, rescue them, share supplies fairly, and avoid abandoning them in danger.
2. Build friendship: talk at varied times, cooperate on different tasks, help with injuries, and spend safe downtime together. Repeating one action is rate-limited.
3. Show romantic interest: choose a clearly marked romantic compliment or “Tell them how you feel”. Ordinary friendly dialogue never starts romance.
4. Make a proposal: the companion independently answers yes, no, or later. “Later” leaves the route pending; “no” does not erase friendship.
5. Respect boundaries: a companion may decline a scene even after accepting romance. Combat, injury, fear, fatigue, anger, and privacy can suppress or defer dialogue.
6. Court the second companion separately. No affection, proposal, or consent state is copied between companions.
7. Unlock Shared Life: both player-to-companion routes must be accepted. Group scenes additionally require no unresolved severe tension between companions.

## Dialogue types
- New acquaintances: neutral questions and cautious conversation.
- Friends: everyday talk, jokes, cooperation, and supportive lines.
- Companion close friends: banter, shared tasks, encouragement, disagreement, and reconciliation.
- Romance: companion-specific affection and couple dialogue after explicit acceptance.
- Shared Life: occasional scenes where all three participants have distinct speaker identities.
- Conflict/reconciliation: lines based on the relevant pair's own history.

## Abuse/corruption protections
- Duplicate events are rate-limited; daily caps limit farming.
- Relationship values are bounded 0–100.
- Stable persistent identities—not list order or Java wrappers—key saved edges.
- Companion-to-companion romance/affection/jealousy writes are rejected.
- Social logic never swaps Bridge.body or stock AI globals.

## Current implementation boundary
The guide and isolated social rules layer are not yet connected to a complete in-game courtship UI, dialogue selector/rendering, startup configuration, independent combat/jobs/inventory, or full Stay With Me parity. These remain release gates.
