# Phase 08D.1 closure · Repository and product showcase

## Repository discrepancy

The working directory and Git root are both the Signal Lost checkout. The session started clean on `phase-05e-environments` at `a1bd13d`, two commits ahead of cached `origin/phase-05e-environments` (`0a36323`). The existing README and most of the earlier documentation consolidation were tracked on the development branch. During the phase the cached development upstream advanced to `a1bd13d` via an external push recorded in its reflog. At closure, local HEAD matched the cached upstream. The remote README blob matched both revisions. The local `master` was 12 commits behind cached `origin/master` (`c46e708`). Relative to that cached default branch, the development checkout was 17 commits ahead and one behind.

The GitHub connector confirmed that the repository defaults to `master`, that the default-branch README request returned 404, and that `phase-05e-environments` served a README. Cached `origin/master` still has the historical reports at the root. A direct Git remote query failed DNS resolution in the shell, so the commit counts use cached tracking refs. The branch selected in GitHub explains the different view.

## Presentation and organization

The product [README](../../../README.md) leads with the original game-rendered Facility artwork and presents the vision, gameplay, installation, technical architecture, and measured performance. The [gallery](../../screenshots/README.md) uses original game screenshots and identifies staged sessions, the simulated Android touch layout, and gated development maps. The [documentation index](../../README.md) connects the product vision, roadmap, contributor guidance, testing guides, and historical evidence. Four historical benchmark reports moved under Phases 03 and 04, and their relative links were updated. Benchmark code and ignored raw results remain under `benchmarks/`.

Recording was attempted through the existing staged Godot capture workflow. The environment could open neither an X11 nor a Wayland display. Gameplay demonstrations for movement and flashlight, pursuit, objectives, shortcuts, rescue, and extraction, plus the trailer, remain deferred. The [media directory](../../media/README.md) records the planned captures.

## Distribution audit

Seven captures containing private addresses and their import sidecars, four third-party references and their sidecars, a JPEG duplicate with a Markdown extension, and local MCP connection state were moved to ignored `.local-evidence/`. Their original bytes remain available locally. Public guides now use reserved example addresses or instruct testers to read the host address from the lobby. Historical references to machine-local source files now use repository-relative links. Existing Git history still contains previous versions of these paths. Review access to historical material and invalidate any reusable credential separately before broader distribution.

The audit found three byte-identical copies in the remaining screenshot archive. They were retained as phase evidence. Empty local editor-template and tool directories were identified and left in place. Build products, raw benchmark results, generated caches, signing material, and local MCP state are excluded from normal source tracking or packaging as applicable. The LAN bundle now excludes local evidence, tooling state, and builds. Future selection-round screenshots write to the ignored benchmark results path. Existing runtime assets, gameplay, networking, and audio were untouched. The export configuration changes only add exclusions.

## Verification

- The root README is readable and rendered locally with MD4C’s GitHub dialect. Tables, image references, headings, and the Mermaid code block rendered as expected. GitHub’s Mermaid renderer will process the block when the changes are published.
- Relative Markdown file and image targets were checked. The featured screenshots were visually reviewed and the historical captures screened for address text.
- Existing build files match their pre-edit SHA-256 inventory. All six entries in the v0.9.0 manifest match their files. The manifest mixes paths relative to `build/dist/` and the repository root.
- Godot `4.7.2.stable.arch_linux.ed1daf0bf` passed a headless startup smoke. Python unit tests passed 12/12. Godot MCP reported no active session and `McpBridge` is absent from `project.godot`.
- A temporary LAN archive was checked for exclusion of private evidence, MCP state, raw benchmark results, and generated builds. No release package was rebuilt.

## Resulting source tree

The following tree shows the actual source and documentation layout at the end of the phase. Runtime directories and historical screenshot subtrees are collapsed.

```text
.
├── .gitignore
├── AGENTS.md
├── CHANGELOG.md
├── README.md
├── project.godot
├── export_presets.cfg
├── assets/
├── benchmarks/
├── docs/
│   ├── ANDROID_MULTIPLAYER_GUIDE.md
│   ├── ANDROID_PREPARATION.md
│   ├── ARCHITECTURE.md
│   ├── BENCHMARK_RESULTS.md
│   ├── BENCHMARK_SPEC.md
│   ├── CONTRIBUTING.md
│   ├── DEVELOPMENT.md
│   ├── GAMEPLAY_GUIDE.md
│   ├── GAME_DESIGN.md
│   ├── GAME_VISION.md
│   ├── IMPLEMENTATION_PLAN.md
│   ├── LAN_TEST_GUIDE.md
│   ├── NETWORKING.md
│   ├── PROGRESS.md
│   ├── README.md
│   ├── REMOTE_MULTIPLAYER_TAILSCALE.md
│   ├── ROADMAP.md
│   ├── TECHNICAL_REPORT.md
│   ├── media/README.md
│   ├── reports/
│   │   ├── README.md
│   │   ├── phase-03/
│   │   ├── phase-04/
│   │   ├── phase-05/
│   │   ├── phase-06/
│   │   └── phase-08/PHASE_08D1_CLOSURE_REPORT.md
│   └── screenshots/README.md and historical capture directories
├── gameplay/
├── networking/
├── tests/
├── tools/
└── ui/
```

Local-only directories include `build/`, `.local-evidence/`, `.godot/`, `benchmarks/results/`, and Python caches. No project license file was found.

## Git status and handoff

The working tree has unstaged edits and deletions plus untracked documentation. The package guard and screenshot output path changes belong with the documentation and hygiene edits. The directory moves appear as delete/add pairs until staged. GitHub will show the new presentation on the development branch after an owner-approved commit and push. The default view also requires the updated work to reach `master` through an approved integration. This phase issued no commit, push, merge, default branch change, or history rewrite.

Feature development is frozen. Phase 07B should start with the default v5 packages and the [remote Tailscale guide](../../REMOTE_MULTIPLAYER_TAILSCALE.md). Phase 07C should run the [offline LAN plan](../../LAN_TEST_GUIDE.md), including seven simultaneous players, and report application payload, transport bytes, IP capture, packet frequency, and latency separately. Windows native runtime, physical Android runtime, remote Tailscale, and physical Wi-Fi acceptance remain pending.
