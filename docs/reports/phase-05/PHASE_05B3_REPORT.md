# Signal Lost · Phase 05B.3 report

## Result

Implemented local flashlight lighting, wall and corner occlusion, blackout, and visibility gating through the normal laboratory view. Verified on Godot `4.7.2.stable.arch_linux.ed1daf0bf`, OpenGL 4.6 Compatibility, Mesa 26.2.5, Intel UHD Graphics (ADL-S GT0.5). The Phase 05B.2 atlas and camera treatment remain the foundation. No changes to gameplay, collision, generator, digests, protocol, snapshot cadence, tick rates or ENet configuration.

Compared the four unique source references in `visual_refernce/` with all nine [Phase 05A captures](../../screenshots/visual-baseline) and five [Phase 05B.2 captures](../../screenshots/phase-05b2-screenshots). The priorities were Darkwood's geometric cutoff, limited warm pools and dim surrounding rooms, and the SCP menu reference's localized industrial practicals. The new warm beam shades the existing floor grain and wall trim instead of tinting across the maze. Suit and hunter markers and the existing HUD still look like the prototype and are the responsibility of later stages.

## Implementation and Compatibility

Godot Compatibility offers PointLight2D and LightOccluder2D. For this grid, one CanvasItem shader replaces those nodes and the planned Low cone mesh. The same shader grades the existing atlas and clips light to the current occupancy grid in both modes. This gives a deterministic corner rule and a single-door refresh without maintaining a second map of occluder nodes, extra shadow passes, or a screen read. The HUD remains on its existing CanvasLayer. [Godot 4.7 CanvasItem shader reference](https://docs.godotengine.org/en/4.7/tutorials/shaders/shader_reference/canvas_item_shader.html) · [Godot 4.7 2D lighting](https://docs.godotengine.org/en/4.7/tutorials/2d/2d_lights_and_shadows.html)

- `LabLighting.set_map()` caches one nearest-filtered R8 texel per grid cell. A committed shortcut revision changes one image texel and uploads the small texture. World art, marker visibility and pose reset consume that revision in the same presentation update. Revision recovery freezes presentation. The first sight check after either commit uses the new grid.
- `lab_beam.gdshader` evaluates distance and flashlight angle with smooth radial and angular ramps. Only pixels in the local pool, cone or a nearby fixture query the grid. A bounded 12-step supercover march rejects solid cells, including exact diagonal pinches. The first hit wall face can receive a deliberate **8 world-pixel** maximum bevel highlight measured along the ray; this only applies to the target wall face. **Zero permitted spill onto traversable floor beyond an intervening wall**. At 930×713 the exact corner edge is hard and may have one raster-pixel aliasing. There is no shadow filtering footprint across adjacent floor.
- `is_actor_visible(display_pose, current_pose)` requires 72 px proximity or presence in the powered beam out to 220 px and ±33°, plus unobstructed Maze LOS to the drawn and latest poses. It gates the hunter, remote players and their attached name/captive markers. Station and exit world markers use the shader's own occlusion mask. Existing team exit direction still works. Pulses and real player silhouettes are out of scope. Pose data already exists on the client; this presentation filter is **not a server-side information-security boundary**.
- Blackout fades over about 220 ms. The textured floor and adjacent wall lips stay readable using the local pool with the flashlight disabled. Balanced permits up to two nearby red practical pools and illuminates a working station or unlocked extraction in normal operation, within the local visibility range. Low battery below the existing 15 s threshold dims the beam, and zero charge or an inactive character switches it off. No new gameplay timers or state are used.
- **Low mode** is available with `--low-lighting` after Godot's `--` delimiter. It skips the wall-face ray work and the optional fixture pools. Base darkness, the local radius, the 220 px directional beam, solid wall clipping and actor sight are identical in intent. The same shader and occupancy resource back both modes; there is no separate fallback geometry.

## Rendered evidence

Godot MCP reported no display in its runtime environment. An approved normal graphical launch ran the real `ui/main.tscn` and standard camera on a solo loopback session. The capture driver stages poses at seed 2026 and commits both shortcut changes using the production mutation method. Physics is paused after the session starts so each view can be repeated. Flashlight and blackout states are staged directly for capture. Requested 1280×720 was clamped by the desktop to **930×713**. The resulting screenshots are gameplay presentation evidence, not a human multiplayer or timed gameplay demonstration.

| Case | Balanced evidence |
|---|---|
| Normal directional illumination | [01 normal](../../screenshots/phase-05b3-screenshots/01-normal.png) |
| Beam into solid wall | [02 wall](../../screenshots/phase-05b3-screenshots/02-solid-wall.png) |
| Around a corner | [03 corner](../../screenshots/phase-05b3-screenshots/03-corner.png) |
| Hunter visible / hunter hidden | [04 visible](../../screenshots/phase-05b3-screenshots/04-visible-hunter.png) · [05 hidden](../../screenshots/phase-05b3-screenshots/05-hidden-hunter.png) |
| Shortcut closed, open, reclosed | [06 closed](../../screenshots/phase-05b3-screenshots/06-shortcut-closed.png) · [07 open](../../screenshots/phase-05b3-screenshots/07-shortcut-open.png) · [11 reclosed](../../screenshots/phase-05b3-screenshots/11-shortcut-reclosed.png) |
| Lamp disabled | [08 disabled](../../screenshots/phase-05b3-screenshots/08-disabled.png) |
| Emergency, unpowered / powered | [09 blackout](../../screenshots/phase-05b3-screenshots/09-blackout.png) · [12 powered](../../screenshots/phase-05b3-screenshots/12-blackout-powered.png) |
| Outer boundary | [10 exterior](../../screenshots/phase-05b3-screenshots/10-boundary.png) |
| Low quality sample | [Corner](../../screenshots/phase-05b3-screenshots/low/03-corner.png) · [Closed](../../screenshots/phase-05b3-screenshots/low/06-shortcut-closed.png) · [Open](../../screenshots/phase-05b3-screenshots/low/07-shortcut-open.png) · [Blackout](../../screenshots/phase-05b3-screenshots/low/09-blackout.png) |

**Correction after inspection.** The [initial blackout](../../screenshots/phase-05b3-screenshots/initial-blackout.png) had almost no visible emergency lighting beyond the immediate task pool. The revised shader permits a restrained wall-clipped practical just beyond that pool and fades the practicals with the blackout envelope. The [final blackout](../../screenshots/phase-05b3-screenshots/09-blackout.png) now has a red floor pool while retaining dark walls and the same hunter gate. The revised beam also has a longer radial falloff and a less hot core.

**Door pixel check.** At image point (818,370), on the far-side floor, closed/open/reclosed RGB was `27,34,38` → `139,140,119` → `27,34,38`. The 180×160 shutter/hunter crop from (680,310) had zero changed pixels closed versus reclosed. The rendered visibility query for the same poses returned false → true → false. The corner witness returned false. These observations supplement deterministic tests; they do not exhaust all angles, view sizes and map seeds.

## Verification and performance

| Check | Observed |
|---|---:|
| Python unit tests | 11 passed |
| New lighting regression | 15 passed |
| Arena / procedural | 28 / 1,855 passed |
| Hunter / complete | 46 / 1,555 passed |
| Headless main-scene boot / smoke | Both exit 0 |
| Protocol and gameplay scope | Zero changes under `gameplay/`, `networking/` or `project.godot` |

The procedural suite retained its three frozen seed-0 digests. Lighting regressions cover the diagonal pinch, closed/open/reclosed visibility, blocked committed pose despite an interpolated visible pose, off-cone and ambient radius bounds, low battery and depletion, blackout and restoration, digest invariance, and no headless shader allocation.

Standalone, 360 frame-post-draw intervals per mode, with the normal 60 FPS engine limit and a fixed shutter view after the staged captures. Screenshot readbacks were outside the measurement window.

| Mode / run | P50 ms | P95 ms | P99 ms | Max ms |
|---|---:|---:|---:|---:|
| Balanced, 930×713, single process | 16.657 | 17.073 | 17.582 | 20.552 |
| Low, 930×713, single process | 16.671 | 16.958 | 17.159 | 17.355 |
| Phase 04C, seven-player X11, historical | 16.661 | 17.080 | 17.663 | 20.657 |

Neither standalone result establishes the 16.67 ms P95 target at 1080p. This also does not establish that either mode is faster under live multiplayer load. No new seven-player rendered-host, traffic, or physical Wi-Fi measurements were made. The historical Phase 04C host tick P95 was 0.351 ms and peak client ENet traffic was 4,290.6 B/s. The standalone driver freezes physics; these metrics are unavailable in that fixture.

## Files and handoff

- [ui/lab_lighting.gd](../../../ui/lab_lighting.gd) owns the local lighting state, texture revision and actor gate. [ui/shaders/lab_beam.gdshader](../../../ui/shaders/lab_beam.gdshader) lights the existing materials and masks world-space markers.
- [ui/arena_view.gd](../../../ui/arena_view.gd) wires world position, heading, lamp state and committed events, gates the actor draws and keeps world markers beneath actor rendering. [ui/laboratory_view.gd](../../../ui/laboratory_view.gd) binds materials to world and landmark layers.
- [tests/lighting_regression.gd](../../../tests/lighting_regression.gd) adds deterministic cases. [tools/capture_05b3.gd](../../../tools/capture_05b3.gd) reproduces the screenshots and the frame-interval sample. Evidence and this report are linked in [PROGRESS.md](../../PROGRESS.md).

For 05B.4 use ArenaView's existing interpolated pose accessors and keep the **whole** sprite group (including shadows, outlines, labels and effects) behind `is_actor_visible(display_pose, current_pose)` for nonlocal actors. Use the current map/revision hook and marker material for model-scale world indicators. Names and status indicators should follow the same visibility decision. Avoid adding a hard light or separate visibility system to actor scenes. Larger sprites may warrant clipping their silhouette edge to visible floor; the current test gates markers by anchor. Thin bevel rims and crisp diagonal shadows remain visible. Existing HUD can overlap the staged player label near the window edge, deferred to 05B.5. Routine interactive movement through multiple turns at depleted charge and independent manual multiplayer are still pending.

Run the capture from a graphical terminal. The normal output is `/tmp/signal-05b3-capture`; add `--low-lighting` after `--development` for `/tmp/signal-05b3-capture-low`. A real manual check can use `godot --path . -- --development`, Host Game, Start Round, then approach a wall, walk around a corner, and toggle F. The active solo development blackout schedule is unchanged.

~~~bash
godot --path . --resolution 1280x720 --script res://tools/capture_05b3.gd -- --development
~~~

Subsequent seven-player rendered-host validation, with the MCP runtime stopped and `McpBridge` absent from `project.godot`:

~~~bash
python3 tools/arena_bench.py --godot godot --world complete --players 7 --repeat 3 --warmup 5 --duration 30 --seed 2026 --render-host
~~~

Match actual viewport, GPU/driver, focus and workload to the comparison run. Keep this report's standalone render timings separate.
