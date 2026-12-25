# SIGNAL LOST game design

*Find the signal. Survive the hunt. Leave no one behind.*

Four to ten players explore a dark top-down maze, recover a signal, and escape a roaming creature over local Wi-Fi. Rounds target eight minutes. The following tuning values are reversible prototype defaults.

## Lobby and round lifecycle

1. The host creates a LAN lobby and selects laboratory, bunker, or forest. Clients join by host LAN address. A roster shows readiness. The human host occupies one of ten slots and can start when four to ten players are ready. Address and port entry is sufficient for launch. LAN discovery is optional.
2. The host locks the roster and sends the round ID, seed, theme, generator version, and configuration. Peers verify the base map digest and acknowledge readiness. On mismatch, disconnect, or load timeout, abort the start and return the remaining roster to the lobby with a reason.
3. Spawn the crew at separated, walkable locations across the map. The host starts a 480-second clock. Players explore, recover fragments, rescue captives, and reach extraction before time expires.
4. Resolve the round when all non-eliminated players have escaped, all players are eliminated, or time expires. Expiry marks players still inside as lost. Captives whose rescue windows are still open remain eligible survivors, so an early escape does not end their rescue opportunity. Zero escaped players is a team loss, some escaped is a partial escape, and the entire starting roster escaping is a full rescue. Show each player's outcome and reason plus team fragments and elapsed time.
5. The host can return the group to the lobby for a new seed. Round-in-progress joins and reconnects are deferred. A disconnected active or captured player is recorded as lost. Preserve terminal outcomes when escaped or eliminated players disconnect. Host departure ends the session with a visible reason.

## Player play and progression

- **Active.** Walk, sprint, toggle a directional flashlight, and hold an interact input near tasks, teammates, or extraction. Sprinting gains distance at the cost of louder footsteps. Flashlights use a limited charge while on and start full. At zero charge they turn off. A faint local visibility radius keeps traversal readable.
- **Captured.** The hunter moves the player to a reachable holding point chosen by the host. Movement and interactions are disabled. Show the rescue timer and reveal the holding point to the team. The default rescue window is 45 seconds.
- **Rescued.** One active teammate holds interact within reach and line of sight for three seconds. Leaving range, releasing interact, or being captured cancels the hold. The player returns to active at the holding point with two seconds of capture immunity. If the rescue window expires first, the captive is eliminated. When no active teammate remains, outstanding capture timers can still resolve.
- **Escaped or eliminated.** The outcome is final. Players have a results or spectator view with no ability to affect the round.

Tasks use a shared objective roster. Recover one fragment per station by operating controls within reach and line of sight. Use a timed single-player repair for basic stations and two simultaneous operators at separate controls for one cooperative station. If fewer than two players remain active and a dual-control station is still required, switch it to a slower single-operator hold. Required stations stay available until completed. Machinery generates noise during activation. The host grants each fragment to the team once and unlocks extraction after the last fragment. Each active player must reach and interact with the unlocked gate to escape.

## Hunter and hazards

| State | Host behavior and transitions |
| --- | --- |
| Patrol | Follow reachable waypoints. Investigate the strongest audible in-game noise or pursue a visible active player. |
| Investigate | Move to the noise source or last known player position. Pursue on visual contact. Return to patrol after searching for a bounded time. |
| Pursue | Chase a visible active player. Investigate the last known location after losing sight for a grace period. Capture within validated contact range when line of sight is clear and immunity has expired. |
| Capture | Apply one capture, place the captive at a valid holding point, then resume patrol after a short cooldown. |

Sprint footsteps, machinery, and selected interactions emit host-side noise with a source, strength, and lifetime. Walls occlude vision. Captures and path changes use the current collision layout. The host schedules temporary emergency blackouts that suppress ambient lights while personal flashlights remain usable. Advertise blackout transitions through local light and audio cues.

## Maps and difficulty

| Theme | Readable identity |
| --- | --- |
| Abandoned laboratory | Cold fluorescents, glass partitions, and equipment silhouettes |
| Underground bunker | Amber emergency lights, reinforced doors, and service corridors |
| Forgotten forest | Moonlight, root-lined paths, and fog between trees |

All themes use the same seeded, versioned grid rules. Place distinct starts, tasks, holding points, and extraction on reachable cells. Mark candidate dynamic doors and route switches at generation time. Before committing a change, check authoritative positions and a trial grid for paths from every active player to the remaining task interaction cells, relevant captive holding points, and extraction. Reject occupied closures and any mutation that removes required routes. Only the host commits revisions.

Choose difficulty at round start from the locked roster. Start with three, four, and five tasks for 4–5, 6–7, and 8–10 players respectively. Increase hunter hearing and shorten the minimum time between blackout opportunities modestly across those bands. Keep rescue timings constant initially. Validate that the eight-minute clock allows realistic completion at each band.

Phase 04A makes the laboratory playable with placeholder geometry. A three-second countdown precedes the eight-minute exploration round. Expiry ends the round and the host can return the connected roster to the lobby. The marked exit and generated objective, hiding and hunter sites are placement candidates for later gameplay. The bunker and forest have reserved presentation entries.


## Presentation and scope

Use local fog and restricted sight, dynamic flashlight cones and shadows, distinct character silhouettes, animated hunter movement, flickering lights, sparse particles, and subtle pursuit effects. Use positional ambience, machinery, and hunter cues locally. Keep readiness, clock, battery, team fragments, rescue prompts, and results legible. Use original or appropriately licensed assets and record provenance. Tier effects to preserve frame time.

The required release includes all three themes, real-time movement, sprint, hunter behavior and simulated noise, limited flashlight visibility and battery, blackouts, safe maze changes, tasks and fragments, capture and rescue, extraction, timing, individual and team outcomes, and roster-based difficulty. Unique abilities, competitive 4v4, player-controlled hunter, advanced physics, online matchmaking, and complex progression are deferred.
