# Phase 05E.3: The Hollow Woods

Date: 2026-12-25. Branch `phase-05e-environments`. Godot 4.7.2.stable.arch_linux.ed1daf0bf, Compatibility renderer, Intel UHD (ADL-S GT0.5).

## Git: the branch was pushed, not by this phase's commands

- During this phase something outside it created commits `f506d58`, `e093a66` and `2366619` (and `87769e1` for the Bunker shortly before).
- `2366619` reached `origin/phase-05e-environments` at 14:58:18 (`git ls-remote` confirms).
- The two clone-local guards, `remote.origin.pushurl` and `branch.phase-05e-environments.pushremote`, are no longer in `.git/config` (file modified 14:55:41).
- `master` and `origin/master` remain `4b7d0de`. No history was rewritten by this work. The configuration was left as found, pending the owner's decision.

## Status

Playable developer preview, **still gated** (`released=false`). Not accepted: no human in-motion review, listening test or LAN round.

## Implemented

- Original seamless soil, gravel, mud and plank floors; ragged undergrowth; tree crowns, shrubs, boulders, roots, fallen logs, fences.
- Five regions on the existing clearings: woodland, roofless cabin floor, field station, rocky ground, evacuation checkpoint.
- Field radio, signal mast and evacuation gate art, plus a timber barrier for the shortcut.
- Cold ambient, warm cabin spill, amber blackout lamps, ground mist, drifting leaves, pollen in the beam.
- Wind, blackout and generator loops; soil, gravel and timber footsteps; gate and signal cues.
- Preview: `godot --path . -- --development --preview-woods` on every peer.

No file under `gameplay/` or `networking/` changed. Generator parameters, collision, rules, packets, rates and ENet are as before. No new messages, noise events or dynamic mechanics.

## Terrain architecture

- `ui/woods_canopy.gd`: deterministic crowns on blocked cells and shrubs straddling path edges, drawn once per map below actors and objectives. Measured solid foliage overlap onto floor is at most 7.1 px (actor radius 9).
- `ui/woods_sectors.gd`: region identities and one `surface()` query used by both floor art and footsteps.
- Rectangular ambient-occlusion bands are disabled for the forest.
- Shared shader gained `wall_fade` (default 2–8 px, unchanged elsewhere; forest 6–30 px) so lamp light reaches into foliage. Actor and marker visibility is unaffected.

## Assets and provenance

| Assets | Generator |
| --- | --- |
| `assets/woods/woods_{atlas,regions,landmarks,canopy}.png` | `tools/generate_woods_assets.py` |
| `assets/audio/ambience/woods_{wind,blackout}.wav`; `assets/audio/sfx/woods_{generator,gate,signal}.wav`, `step_woods_{soil_0..2,gravel_0..1,timber_0..1}.wav` | `tools/generate_woods_audio.py` |

All procedural project originals (Python stdlib); no third-party material.

## Objective presentation

State colour is drawn as four corner beacons and a ring, so it stays visible when a player stands on the pad (the Bunker weakness). Durations and state transitions are unchanged. Barrier closed/open and gate locked/unlocked are separate drawings.

## Screenshots

`docs/phase-05e3-screenshots/`, 1280×720 gameplay zoom. **All are staged** by `tools/capture_05e3.gd` through the normal view; none come from a played round.

`01-dense-woodland`, `02-winding-path`, `03-abandoned-cabin`, `04-field-station`, `05-rocky-clearing`, `06-active-terminal`, `06b-active-relay`, `07-flashlight-mist`, `08-hunter-visible`, `08b-hunter-hidden-lamp-off`, `09-emergency-blackout`, `10-evacuation-gate-open`, `10a-evacuation-gate-locked`, `11-low-graphics`, `12-checkpoint-clearing`, `13-barrier-closed`, `14-barrier-open`.

## Comparison with the other environments

The forest reads as outdoors at a glance: irregular green canopy, soil and leaf litter, no panels or floor stencils. The Facility is cool blue concrete and the Bunker warm bolted concrete.

Corrections after the first captures: straight pale bands around thickets removed, edge shrubs added, pale boulders and stones darkened, a UI-like assembly cross replaced with tyre ruts, tape and cables subdued.

## Verification

| Check | Result |
| --- | --- |
| environment / audio / interface / actors_landmarks / lighting | 73 / 53 / 22 / 14 / 15, 0 failures |
| complete / hunter / arena / procedural / multi_environment / bunker | 1555 / 46 / 28 / 1855 / 1454 / 687, 0 failures |
| new `tests/woods_regression.gd` | 844, 0 failures |
| Python unit tests | 11 passed |
| Headless boot; graphical Balanced, `--low-lighting`, `--preview-woods` boots | no errors |

The forest suite covers sheets and clips, landmark states, digest and tile preservation, deterministic placement and rebuild, footstep/floor agreement, open-shortcut foliage, objective reachability, foliage overlap, audio bank lifecycle, headless isolation, Low effects flag and the release gate. Its hunter check is a sight smoke test only; hunter navigation is covered by the shared suites. It first failed at 11.6 px overlap; the crowns were shrunk.

`tests/multi_environment_regression.gd` had one assertion changed from "Woods bank pending" to "bank present, still gated".

## Multiplayer smoke (localhost, 4 players, rendered host)

`python3 tools/arena_bench.py --godot godot --world complete --players 4 --repeat 1 --warmup 5 --duration 30 --seed 2026 --port 31933 --render-host --full-presentation --environment 2`

- All seven checks passed; no errors; 0.0 px maximum position error over 20 matching ticks; clean exits.
- First map digest equals the forest digest for seed 2026.
- **Extraction was exercised:** 3 fragments, exit unlocked, outcome `PARTIAL_ESCAPE`; restart and lobby return ran.
- Peak client ENet 3301 B/s, host 9870 B/s, host tick P95 0.332 ms. One localhost run.
- Raw output: `benchmarks/results/2026-12-25/2366619…/complete-4-9a9cc644…/` (gitignored).

## Frame timing

| Scene | Conditions | p50 / p95 / p99 |
| --- | --- | --- |
| Static field station | offscreen 1280×720, Balanced, vsync off, uncapped, 900 frames | 4.52 / 6.18 / 6.36 ms (GPU p50 3.67, p95 5.90; 26 draws) |
| Smoke host | 880×675 viewport, 60 FPS cap, 1800 frames | 16.66 / 17.07 / 17.50 ms (at the cap) |

One earlier static run showed p95 8.28 and p99 13.58 ms; it did not recur in two later runs of the capture. Scenes differ between environments, so no cross-environment performance claim is made.

## Known limitations

- The lattice still shows: one-cell walls read as straight hedgerows with right-angle turns.
- The cabin floor is a crisp rectangle; clearings merge into large open areas; rocky ground is the weakest identity.
- Some small props (cases, signs, cables) read as icons.
- Dark away from the beam, especially in blackout.
- No vegetation sway; movement is leaves and mist only. Mist is very faint.
- Audio has not been listened to. No two-window manual round, physical LAN or performance matrix.

## Manual acceptance checklist

- [ ] Two-peer preview round: paths are readable while moving, and no foliage looks walkable.
- [ ] Cabin, field station, rocks and checkpoint are recognisable in play.
- [ ] Terminal, relay, barrier and gate states are clear with players on them.
- [ ] Hunter and teammates appear only under the existing visibility rules.
- [ ] Balanced and Low both look acceptable; blackout is playable.
- [ ] Listening test: wind, footsteps on three surfaces, generator, gate.
- [ ] Two-device LAN round to extraction.
