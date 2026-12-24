# SIGNAL LOST progress

**Current phase:** Phase 01 complete. Phase 02 awaits explicit authorization.

## Completed

- Inspected the workspace before edits. It contained no project files. Git did not recognize the empty .git directory as a repository.
- Created [AGENTS.md](AGENTS.md), [GAME_DESIGN.md](GAME_DESIGN.md), [ARCHITECTURE.md](ARCHITECTURE.md), [BENCHMARK_SPEC.md](BENCHMARK_SPEC.md), [IMPLEMENTATION_PLAN.md](IMPLEMENTATION_PLAN.md), and this handoff.
- Defined phase budgets, gates, benchmark evidence standards, and reversible gameplay defaults. No implementation or performance measurements were produced.

## Confirmed direction

- Godot 4.x and GDScript for a native desktop build on Omarchy. Participating authoritative listen server, Godot ENet over UDP, local Wi-Fi, and hybrid snapshot/event replication.
- Four to ten players including host. Explicit seven-player validation. A one-player benchmark is a local simulation baseline separate from normal lobby rules.
- Versioned seeded base maps and authoritative transactional maze changes. Three themes share a ruleset. Presentation effects are local.
- Start with 60 Hz simulation, 30 Hz input sends, and 20 Hz snapshots as configurable hypotheses. Use the baseline to evaluate more complex approaches.

## Defaults and open decisions

- Direct-IP joining, locked roster and no mid-round reconnect, shared fragments, a slower solo task fallback, and bounded capture windows are reversible defaults. Captives stay eligible until rescued or eliminated. Partial escape covers a mixture of escaped and lost players.
- Pin the Godot release, freeze generator PRNG and layout test vectors, and verify ENet channel configuration and telemetry in Phase 02.
- Measure engine and RPC overhead, choose recovery interval and connection timeouts, and tune input buffering, interpolation, quantization, and send rates after the baseline. Evaluate delta and interest management only if measurements justify them.
- Plan access to real Wi-Fi peers, the seven-player session, traffic capture, and controlled impairment. Device availability and environment capabilities are unverified.

## Risks and blockers

Host rendering may compete with simulation. Maze changes can invalidate paths or collide with recovery unless revisions and reachability checks are tested together. Limited test equipment or Wi-Fi isolation can block representative network validation. Visual polish and all required mechanics share a tight schedule.

No Phase 01 blocker. Git history is unavailable in this workspace. Runtime prerequisites and measurements are pending.

## Next action

On authorization, start **Phase 02 — Environment Validation and Testing Harness**. Check installed Godot and tooling, pin the engine version, validate a graphical and headless process, and run the two-peer ENet smoke test. Record available Wi-Fi topology and metrics, then complete the runner and generator contract fixtures before Phase 03.
