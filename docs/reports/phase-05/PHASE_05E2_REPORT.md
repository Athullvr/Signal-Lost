# Phase 05E.2: The Forgotten Bunker

Date: 2026-12-25. Branch `phase-05e-environments`, HEAD `265f33d`, uncommitted working tree. Nothing was committed or pushed, and the push guards are unchanged. Godot 4.7.2.stable.arch_linux.ed1daf0bf, Compatibility renderer, Intel UHD (ADL-S GT0.5). Forest work was not started.

## Status

The Bunker is playable and visually distinct, but **still gated** (`released=false`). Release needs a human in-motion review, a listening test and a two-device LAN round.

## Completed

- Original tile, sector-prop and landmark sheets; thick bolted concrete walls; diamond plate, drain channels, hazard thresholds, mechanical shutter.
- Five sector identities on the existing rooms, blast-door frames at room entrances, corridor support ribs and sparse amber lamps.
- Warm ambient and beam, amber practical light on the nearest visible fixture (Balanced only), amber blackout lamps.
- Military console, signal station and blast-door art for the existing terminal, relay and exit states.
- Ventilation, blackout and transformer loops, concrete and plate footsteps, shutter and radio cues.
- Developer preview: `godot --path . -- --development --preview-bunker` on every peer.

No file under `gameplay/` or `networking/` changed in this phase. Generation, collision, rules, event timing, packet layout, frequencies and ENet settings are as 05E.1 left them, so no new generation study was run beyond the existing suites.

## Assets and provenance

| Assets | Generator |
| --- | --- |
| `assets/bunker/bunker_atlas.png` (1024×1024), `bunker_regions.png` (288×288), `bunker_landmarks.png` (288×144) | `tools/generate_bunker_assets.py` |
| `assets/audio/ambience/bunker_{vent,blackout}.wav`, `assets/audio/sfx/bunker_{transformer,door,radio}.wav`, `step_bunker_concrete_0..2.wav`, `step_bunker_plate_0..1.wav` | `tools/generate_bunker_audio.py` |

All are procedural project originals (Python stdlib). No third-party material.

## Rendering and audio architecture

The 05E.1 local `Presentation.Profile` selects sheets, loops, footstep banks, door and completion clips, ambient, beam, practical and blackout colours. `ui/bunker_sectors.gd` extends the laboratory sector layout and never writes to the map. Actors, landmarks and effects keep the existing visibility mask. Audio reuses the same bounded voice pools and swaps banks when the synchronized environment changes. No new network messages.

## Sectors and objectives

| Sector | Identifying content |
| --- | --- |
| Communications | Radio desk, monitor bank, signal rack, map table, cables |
| Barracks | Cots, lockers, bench, boots and loose items |
| Supply | Crates, fuel drums, racks, ammunition tins, inventory bay |
| Power | Generator, switchgear, transformer, vent, oil and cable bundles |
| Checkpoint | Partition, surveillance console, warning board, sandbags, barrier arm |

Terminal = military console; relay = signal restoration station; shortcut = reinforced shutter; extraction = blast door. State names, durations and rules are unchanged.

## Screenshots

`docs/phase-05e2-screenshots/`, 1280×720 gameplay zoom. **All are staged**: real session state is positioned by `tools/capture_05e2.gd` and drawn through the normal view. None come from a played round.

`01-communications`, `02-barracks`, `03-supply-depot`, `04-maintenance`, `05-reinforced-corridor`, `06-active-terminal`, `06b-active-relay`, `07-emergency-blackout`, `08a-blast-door-locked`, `08-blast-door-extraction`, `09-hunter-visible`, `09b-hunter-hidden-lamp-off`, `10-low-graphics`, `11-checkpoint`, `12-shutter-closed`, `13-shutter-open`.

## Visual review against the laboratory

Compared with `docs/phase-05e-screenshots/facility-research.png`, the Bunker reads as a different place: warm amber instead of blue-grey, heavy bolted walls, hazard thresholds and military props.

Correction after the first capture: boxed floor arrows looked like gameplay markers and became worn bay corners; a crack baked into one floor variant repeated visibly and became a patched repair; ambient was raised so concrete, props and sector stencils read outside the beam.

## Verification

| Check | Result |
| --- | --- |
| environment / audio / interface / actors_landmarks / lighting | 73 / 53 / 22 / 14 / 15, 0 failures |
| complete / hunter / arena / procedural / multi_environment | 1555 / 46 / 28 / 1855 / 1454, 0 failures |
| new `tests/bunker_regression.gd` | 687, 0 failures |
| Python unit tests | 11 passed |
| Headless boot; graphical boot Balanced and `--low-lighting` | no errors |
| Preview flags through `main.tscn` (host, rehost) | Bunker with flags, Facility without |
| `McpBridge` in `project.godot` | absent |

The bunker suite covers sheet and clip loading, landmark state art, deterministic placement and rebuild, unchanged tiles and digest, shutter independence, dressing on unreserved floor, all five identities, audio bank switching without added voices, headless isolation and the closed release gate. Low mode has screenshot and boot evidence only.

`tests/multi_environment_regression.gd` had one assertion changed: it expected an empty Bunker art bank and now expects that only for Woods.

## Multiplayer smoke (localhost, 4 players, rendered host)

`python3 tools/arena_bench.py --godot godot --world complete --players 4 --repeat 1 --warmup 5 --duration 30 --seed 2026 --port 31929 --render-host --full-presentation --environment 1`

- All checks passed (roster, movement and convergence, map agreement, round lifecycle, client and host disconnect, instrumentation); no errors; maximum position error 0.0 px over 20 matching ticks.
- The first map digest equals the Bunker digest for seed 2026 and differs from the Facility one.
- Start, outcome, restart and return to lobby ran. The outcome was `TIME_EXPIRED`; **extraction was not reached** in a Bunker round.
- Peak client ENet 3265 B/s, host 9642 B/s, host tick P95 0.401 ms. These are localhost figures from one run on a dirty tree.
- Raw output: `benchmarks/results/2026-12-25/265f33d…/complete-4-aa9f9200…/` (gitignored).

Idle `godot-mcp-runtime` server processes were running on the machine; no MCP gameplay session was started.

## Frame timing

| Scene | Conditions | p50 / p95 / p99 |
| --- | --- | --- |
| Static supply depot | offscreen 1280×720, Balanced, vsync off, uncapped, 900 frames | 4.59 / 6.24 / 6.49 ms (GPU p50 2.38, p95 4.71; 15 draws) |
| Smoke host | 880×675 viewport, 60 FPS cap, 1800 frames | 16.66 / 17.10 / 17.36 ms (at the cap) |

The laboratory acceptance figures used a different scene, so no comparison is claimed.

## Known limitations

- Adjacent chambers merge into large halls, so sector boundaries are soft. Barracks is the weakest identity, and the staged barracks frame shows no stencil for it.
- Areas outside the beam remain very dark; some props are hard to make out.
- A player standing on a pad covers most of the objective art.
- Audio loads and switches correctly; nobody has listened to it.
- The `--preview-bunker` path was checked headless with one peer; no two-window manual round, no physical LAN test, no full performance matrix.

## Lessons for the forest

- Capture a room before building every prop; the first frames exposed problems invisible in the sheets.
- Never bake a recognisable mark into a floor variant.
- Avoid arrows and boxed symbols on floors; they read as UI.
- Check that room generation gives visibly separate spaces before relying on sectors for identity.
