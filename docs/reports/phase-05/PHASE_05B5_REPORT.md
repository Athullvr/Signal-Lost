# Signal Lost · Phase 05B.5 report

## Implemented interface

- **Title and connection.** An original laboratory still behind a two-line wordmark and four actions. Host and Join use separate forms with editable name, address and UDP port, authoritative validation/error messages, connection progress and cancel. New local addresses are suggested only from a non-loopback interface. An explicitly loopback-bound lobby is labeled as local to the current device.
- **Lobby.** Copyable session socket, lab identification, short mission briefing, count and supported player range, host badge, clipped-scroll roster, and host-only Start. Required additional players and outstanding admission are explained. The roster scrolls independently so Start and Leave stay visible. Long display names use an ellipsis if needed, with the full text available on hover.
- **Gameplay.** A peripheral signal count, round clock, charge/readout, contextual E prompt and hold bar. Station and relay feedback comes from the existing task ledger. Rescue and gate prompts share authoritative distance and local maze LOS including when the client has no hunter instance. Local display extrapolation is bounded below task completion, and station-rate/complete events or a checkpoint re-anchor samples. Blackout, capture, depletion and exit use words as well as color. Active menu settings stop local movement and hold input; the listen server continues the round. World labels remain attached to visible actors, fit against camera edges, and omit the local name in the complete-game presentation.
- **Lifecycle and settings.** Initialization status, countdown and a host-controlled return. Victory, Partial Escape, Defeat and Time Expired show team fragments, escapes, participants and elapsed time, plus authoritative participant outcomes and reason codes when available. Departed names come from the locked roster. Balanced/Low lighting and remote interpolation persist as local preferences. Windowed/fullscreen requests use native Godot settings. Keyboard focus, Tab navigation, buttons and control reference are present. Audio remains Phase 05C.

## Theme and asset provenance

[industrial_theme.gd](../../../ui/screens/industrial_theme.gd) builds a shared Godot Theme for panels, labels, fields, buttons, option menus, focus and progress. The display stack uses the engine's embedded default typeface with an emboldened heading variation. Ivory and muted gray carry text; amber marks focus and work, pale red marks danger, and muted green marks connected and extraction states. Calculated palette contrast against `#242B30` is 11.24:1 for primary text, 6.64:1 for secondary text, 6.33:1 for amber, 5.40:1 for danger and 7.64:1 for green. This is a calculation for the theme swatches. The interface uses solid or near-opaque backing under essential text. [Asset and font provenance](../../../assets/PROVENANCE.md)

[lab-backdrop.png](../../../assets/ui/lab-backdrop.png) was rendered from original Signal Lost tiles, lighting and sprites with a staged close-up on the open shortcut and no nameplates. The four references in `visual_refernce/` informed the warm focal light against dark industrial space, the spare left action rail and the HUD's peripheral placement. Their image pixels are absent from the title asset. Compared with [the baseline menu](../../screenshots/visual-baseline/01-menu.png), the title and primary actions now lead the eye. Compared with [the prototype terminal HUD](../../screenshots/visual-baseline/05-terminal-working.png) and [Phase 05B.4's working terminal](../../screenshots/phase-05b4-screenshots/01-survivor-terminal-working.png), the prompt is easy to find and leaves the center available for the scene.

**Correction pass.** The first rendered title reused a wide laboratory view with a visible `Host` nameplate. The revised, label-free close-up makes the technician and creature the focus. A ten-name roster initially pushed Leave below the fold; the final bounded roster scrolls independently above the actions, with dark backing under the connection column. The local name was removed from the world view and remote name/captive labels are constrained to the viewport.

## Rendered evidence

Godot `4.7.2.stable.arch_linux.ed1daf0bf`, OpenGL 4.6 Compatibility, Intel UHD Graphics (ADL-S GT0.5), Mesa 26.2.5. Godot MCP reported no display in its process. The normal graphical launch opened a **930×713** window. **1280×720 and 1920×1080** were rendered and inspected in exact-size, GPU-backed SubViewports on the graphical engine; those are render-size layout checks, while native desktop window behavior at those sizes remains manually unverified.

| Screen | 930×713 native capture |
|---|---|
| Title | [Main menu](../../screenshots/phase-05b5-screenshots/01-main-menu.png) |
| Connection | [Host](../../screenshots/phase-05b5-screenshots/02-host-session.png) · [Join](../../screenshots/phase-05b5-screenshots/03-join-session.png) |
| Lobby | [Live two-peer lobby](../../screenshots/phase-05b5-screenshots/04-localhost-lobby.png) · [Ten names](../../screenshots/phase-05b5-screenshots/15-ten-name-lobby.png) · [Scrolled to bottom](../../screenshots/phase-05b5-screenshots/16-roster-scrolled.png) |
| Gameplay | [Live HUD](../../screenshots/phase-05b5-screenshots/05-gameplay-hud.png) · [Terminal](../../screenshots/phase-05b5-screenshots/06-terminal.png) · [Relay](../../screenshots/phase-05b5-screenshots/07-coop-relay.png) · [Blackout](../../screenshots/phase-05b5-screenshots/08-blackout.png) · [Exit unlocked](../../screenshots/phase-05b5-screenshots/09-exit-unlocked.png) |
| Outcomes | [Victory](../../screenshots/phase-05b5-screenshots/10-victory.png) · [Partial escape](../../screenshots/phase-05b5-screenshots/11-partial-escape.png) · [Defeat](../../screenshots/phase-05b5-screenshots/12-defeat.png) · [Time expired](../../screenshots/phase-05b5-screenshots/13-time-expired.png) |
| Display and controls | [Settings](../../screenshots/phase-05b5-screenshots/14-settings.png) |

Across resolutions: [720p title](../../screenshots/phase-05b5-screenshots/720p/01-main-menu.png) · [720p relay](../../screenshots/phase-05b5-screenshots/720p/07-coop-relay.png) · [720p roster bottom](../../screenshots/phase-05b5-screenshots/720p/16-roster-scrolled.png) · [1080p title](../../screenshots/phase-05b5-screenshots/1080p/01-main-menu.png) · [1080p HUD](../../screenshots/phase-05b5-screenshots/1080p/05-gameplay-hud.png) · [1080p partial escape](../../screenshots/phase-05b5-screenshots/1080p/11-partial-escape.png) · [1080p roster bottom](../../screenshots/phase-05b5-screenshots/1080p/16-roster-scrolled.png). The ten-name fixtures keep both actions on-screen while scrolling from the top to the bottom of the roster.

**Live and staged evidence.** The capture program tested keyboard Tab from Host to Join and sent a mouse click into Host and Create Lobby. A separate headless process opened the normal Join form and connected via ENet on loopback. Both peers entered the active phase, observed a host-forced expiry, returned to the lobby, and started a second round. The lobby and initial gameplay shots show that live session. Terminal, relay, blackout, unlocked exit, the four individually framed results and the ten-name roster are staged UI coverage. The restart discovered an existing presentation defect where pooled sprites retained their peer IDs after their animation entries were cleared. The renderer now restores missing per-peer animation state, with a regression reproducing reuse. Final live reruns had no script errors; existing GLX/NVIDIA warnings preceded successful Intel rendering.

## Validation

| Suite | Result |
|---|---:|
| Interface | 22 passed |
| Lighting | 15 passed |
| Actors and landmarks | 14 passed |
| Complete gameplay | 1,555 passed |
| Procedural | 1,855 passed |
| Hunter | 46 passed |
| Arena | 28 passed |
| Python | 11 passed |
| Graphical launch, headless main boot, headless smoke | Passed |

The procedural frozen checksums match the Phase 05B.4 baseline. No changes landed in `gameplay/`, `networking/` or `project.godot`. Rendered benchmark dispatch is still the same world-only path; headless benchmarks bypass the UI and its textures. The existing regression that checks countdown, expiry and return now observes the replacement UI nodes.

## Files and handoff

- [ui/main.gd](../../../ui/main.gd) mounts the interface alongside the unmodified Session scene and gates local movement while menus are open.
- [Session interface](../../../ui/screens/session_interface.gd), [round HUD](../../../ui/screens/round_hud.gd), [shared theme](../../../ui/screens/industrial_theme.gd) implement the views. [ArenaView](../../../ui/arena_view.gd) exposes lighting quality and constrains world label placement. [LabActors](../../../ui/lab_actors.gd) repairs cached animation state on restart.
- [Interface regression](../../../tests/interface_regression.gd), [procedural regression](../../../tests/procedural_regression.gd), [capture driver](../../../tools/capture_05b5.gd) and the updated [05B.3 capture driver](../../../tools/capture_05b3.gd) exercise the new node paths and state. Art and provenance live under [assets/](../../../assets/PROVENANCE.md).

Reproduce the GPU capture from a graphical terminal:

~~~bash
godot --path . --resolution 1280x720 --script res://tools/capture_05b5.gd -- --development
godot --path . --script res://tools/capture_05b5.gd -- --development --720
godot --path . --script res://tools/capture_05b5.gd -- --development --1080
~~~

The capture driver saves into `/tmp/signal-05b5`, `/tmp/signal-05b5-720`, or `/tmp/signal-05b5-1080`. For native validation on a suitable desktop, launch `godot --path . --resolution 1920x1080 -- --development`, select fullscreen in Settings if the compositor clamps the window, verify actual size and run through menu, lobby and the HUD with independent controls. Repeat at 1280×720 and inspect the ten-slot roster at native text size. The label treatment and still background warrant a final composition review with the full gameplay view in 05B.6. The 05B.7 performance matrix and physical LAN acceptance are unmeasured. No physical LAN or sustained performance claim is made here.
