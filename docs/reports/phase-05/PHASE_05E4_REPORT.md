# Phase 05E.4: Map selection and multiplayer integration

Date: 2026-12-25. Branch `phase-05e-environments`. Godot 4.7.2.stable.arch_linux.ed1daf0bf, Compatibility renderer.

## Git state

The two clone-local push guards were missing at the start of this phase. With the owner's approval they were restored (`remote.origin.pushurl`, `branch.phase-05e-environments.pushremote`); dry-run pushes then failed on both paths. External automation still commits locally (`a9baa11`, `c3dad58`); those were not pushed. `origin/phase-05e-environments` stays at `2ffa228`, which includes the earlier unrequested push. `master` was not touched. The guards do not stop the automation itself.

## Selection interface

- Three cards in the session lobby: name, preview, description, 4–10 players and a selected marker. The host reaches the lobby directly after host configuration; no selector was added to the host form.
- Previews are crops of our own staged captures, resized to 240×160 (`assets/ui/env_{facility,bunker,woods}.png`).
- Cards are standard buttons: mouse, focus and `ui_accept`.
- Two columns at 820 px and wider; below that the cards sit under the lobby and the page scrolls.
- Guests see the host's choice highlighted and cannot click.

## Availability gates

| Build / launch | Facility | Bunker, Woods |
| --- | --- | --- |
| Normal | selectable | shown disabled, "awaiting acceptance" |
| `-- --development` (every peer) | selectable | selectable, marked "preview" |

`--preview-bunker` and `--preview-woods` (with `--development`) now preselect once; the host can still change it. To release a map in 05E.5, set `released = true` in `gameplay/environment_registry.gd`. No architectural change is needed, but the tests that assert the closed gates must be updated with it. Neither map is marked accepted.

## Synchronization

- Default is Facility. The choice persists on return to lobby and is locked once a round starts.
- One new **lobby-only** reliable message, `["environment", id]`: 36 bytes of application payload per guest. Sent on change, and to a joiner only when the choice is not Facility, so default Facility lobbies send what they did before. No steady-state message.
- World init is unchanged (524 bytes at 4 players for all three) and remains authoritative: ID, generator version, seed, canonical digest, acknowledgment barrier and checkpoint recovery as in 05E.1.
- Guests ignore the message outside the lobby, with a wrong shape or with an unknown ID; the host ignores it from guests.
- A guest without `--development` sees a warning if the host picks a preview, and world init rejects the round.

## Lifecycle

- The terrain view tracks the active environment itself, so a `null` map between rounds no longer affects the next switch, and clears cosmetic caches on every profile change.
- Audio also stops and unbinds positional voices on a bank change and drops the forest footstep cache on reset.
- Headless still loads no presentation resources.

## Small visual corrections

Bunker terminal and relay gained corner state lamps; forest mist is slightly stronger; a few stones now break up the shrub edges (overlap still 7.1 px). No landmark redesign. No collision, geometry or rule change.

## Screenshots

The [public captures](../../screenshots/phase-05e4-screenshots/) came from a scripted `tools/selection_rounds.gd` session. Raw lobby captures with private addresses are local evidence. Re-running the tool writes to the ignored `benchmarks/results/phase05e4-screenshots/` directory. Original capture names:
`01-lobby-host-facility`, `03-lobby-host-bunker`, `04-lobby-guest-bunker`, `06-lobby-host-woods`, `07-lobby-guest-woods`, `02/05/08/09-round-*`, `20-lobby-narrow`.

Captured window size 930×713 (project viewport 880×675 under compositor scaling); narrow case 833×1042 from a requested 720×900. Larger and smaller sizes, and fullscreen, were not captured.

## Regression results

| Check | Result |
| --- | --- |
| environment / audio / interface / actors_landmarks / lighting | 73 / 53 / 22 / 14 / 15, 0 failures |
| complete / hunter / arena / procedural | 1555 / 46 / 28 / 1855, 0 failures |
| multi_environment / bunker / woods | 1454 / 687 / 844, 0 failures |
| new `tests/selection_regression.gd` | 34, 0 failures |
| Python unit tests | 11 passed |
| Headless and graphical boots (Balanced, Low, preview flag) | no errors |

One assertion setup in `multi_environment_regression.gd` now clears the fake outbox after selection, because the lobby notice precedes world init.

## Multiplayer switching

`godot --path . --script tools/selection_rounds.gd -- --development`: one process, host and guest on separate multiplayer roots over real ENet, both with the full main scene. Rounds: Facility → Bunker → Woods → Facility, chosen through the cards. Every check passed: lobby agreement, digest agreement, selection lock, matching atlas, canopy, ambience and footstep bank on both peers, no ambience or machinery or canopy left in the lobby, selection kept. Rounds were ended by the host after about a second, so this verifies switching, not full play. Audio checks are by stream state, not listening.

A separate 4-player Bunker smoke (`arena_bench.py … --environment 1`) passed all seven checks with three client processes; outcome `TIME_EXPIRED`.

## Outstanding for 05E.5

- [ ] Manual two-peer review of Bunker and Woods, including a listening test.
- [ ] Two-device LAN rounds, switching maps between them, with extraction.
- [ ] Manual mouse and keyboard pass over the lobby, including fullscreen.
- [ ] Full multiplayer performance matrix per released map.
- [ ] Release flags and matching test updates.
- [ ] Decide on the Git automation.
