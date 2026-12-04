# Changelog

All notable changes to Quantum Terminal Live are documented here.
The project is procedural (no stock artwork), local-only (no network), and
ships a seamless 30-second 8K loop.

## [3.1.2] — 2026-10-21
### Added
- Live checkout: wired the active Stripe Payment Link
  (`https://buy.stripe.com/fZu4gA5KUdlP40deDr14403`, product "QUANTUM TERMINAL
  LIVE", €5.00 EUR) into the storefront, showcase, and README badge.
- Relabelled price $5 → €5 to match the EUR-denominated Stripe product.
### Changed
- Docs: Stripe setup and link wiring marked complete; documented the one
  remaining manual step (post-payment redirect to `success.html`).

## [3.2.0] — 2026-12-04
### Fixed
- Loop-seam integrity: several animated terms advanced at fractional loop
  rates and snapped at the 30-second wrap (near-field bokeh, depth dust,
  digital rain columns, comets, wall tracers, far bokeh, particles, twinkles,
  and the vault-seal readout). Wrap-around motion now runs at integer
  traversals per loop or uses a seamless ease-out/ease-back drift; the
  near-field bokeh also regains its scattered base positions instead of
  starting from the left edge of the screen.
- `QuantumScene.chrono` now normalizes synthetic time into the loop itself, so
  direct callers get loop-consistent readings (renderers were already safe).
- `QuantumLoopMaker` no longer silently continues when a frame cannot be
  encoded/appended; all failures now exit non-zero with a message.
- `RenderArtwork` / `RenderPreview` report bad arguments instead of crashing
  on force-unwrapped parses; `IconMaker` reports directory-creation failures.
- `QuantumCanvas.fallbackImage` rebuilt with canonical CoreGraphics APIs and
  no force-unwraps.
- `configure-aerial.py --remove` restores the newest playlists backup instead
  of the oldest.
- Live-app comment: activity reactivity now brightens the digital rain only;
  the seamless-loop fix removes the fractional speed-up.

### Changed
- CI runs the QuantumScene unit-test suite; `make test` added (it was listed
  in .PHONY but had no rule).
- `Makefile` bench target no longer compiles unused QuantumArtwork.swift.

### Added
- Live checkout: wired the active Stripe Payment Link
  (`https://buy.stripe.com/fZu4gA5KUdlP40deDr14403`, product "QUANTUM TERMINAL
  LIVE", €5.00 EUR) into the storefront, showcase, and README badge.
- Relabelled price $5 → €5 to match the EUR-denominated Stripe product.
### Changed
- Docs: Stripe setup and link wiring marked complete; documented the one
  remaining manual step (post-payment redirect to `success.html`).

## [3.1.1] — 2026-10-20
...

## [3.1.1] — 2026-10-20
### Added
- Storefront scaffold: a Matrix-themed landing page (`docs/index.html`),
  post-payment download page (`docs/success.html`) and stylesheet, ready to be
  hosted and wired to a Stripe Payment Link and a GitHub Release.
- `docs/SELLING.md` — an end-to-end runbook for the €5 `.store`-domain + Stripe flow.
### Changed
- README hero is now the full seamless 30-second loop (rendered from the `.mov`
  path), plus license/version/buy badges and a purchase section.

## [3.1.0] — 2026-10-20
### Added
- `RenderPreview` tool: renders a deterministic animated GIF straight from the
  live scene (ImageIO, no external deps). The README hero is now a real live
  view — a 10 s sample of the loop that sweeps into the 15 s red lockdown.
- About panel in the menu bar (version + build shown inline too).
- In-tree benchmark harness (`tools/Bench/main.swift`, `make bench`) so frame
  cost is reproducible from a fresh clone.
- CI runs the golden frame diff as an advisory step, so render drift is flagged
  on every push without gating (runner JPEG encoders may differ from local).

### Changed
- validate.sh now requires the animated preview, both goldens, and the new tool.

## [3.0.1] — 2026-10-20
### Added
- Dual golden reference frames: the idle scene (t=8) and the alert window
  (t=15.4) are both diffed byte-for-byte, so threat-state regressions are caught too.
- Distro packaging: `scripts/make-dmg.sh` and `make dmg` build an unsigned,
  drag-to-install DMG (verified mountable).
### Changed
- Benchmarked a memoized-color experiment; `copy(alpha:)` was measurably
  cheaper, so the straight implementation is kept.
- Docs: PUBLISHING.md now reflects that the movie is LFS-tracked by default;
  README documents DMG build and per-frame golden refresh.

## [3.0.0] — 2026-10-20
### Added
- Searchlight beam: a narrow rotating blade sweeping from the core once per loop, briefly illuminating the void.
## [2.9.0] — 2026-10-20
### Added
- Core pulse rings: expanding violet sonar rings from the core on each pulse beat.
- Lens flare: a horizontal violet glare streaming through the core with a bright hot spot.
- Wall tracers: faint diagonal packet streaks crossing the service aisles.
- Chromatic-aberration RGB split on the full-frame CRT glitch.

## [2.8.0] — 2026-10-20
### Added
- Near-field bokeh discs that pulse with activity-driven intensity (more dramatic when you're active).
- Volumetric light sweep, far echo radar, memory-dump strip, process table, full-frame glitch, activity-reactive rain, boot fade-in, graceful fallback, golden snapshot test, and intensity control.

## [2.7.0] — 2026-10-20
### Added
- Volumetric light sweep (one revolution per loop) and a far "echo" radar ring for another depth plane.
- Recessed memory-dump strip (`MEMDUMP 0x7F3A`) with continuously counting bytes.
- `PROC // SENTRY` process table under the threat telemetry.
- Brief full-frame CRT glitch every 15 s.
- Activity-reactive digital rain: the rain brightens and speeds up right after input, then settles.
- One-time boot fade-in on first launch.
- Graceful fallback: a missing master no longer crashes — the desktop shows a solid dark-green void.

### Changed
- Light sweep drawn as a single flat wedge to stay within the CPU budget.

## [2.6.0] — 2026-10-20
### Added
- Near-field bokeh and twinkling motes for a foreground depth plane.
- Neon intensity chooser (Vivid / Standard / Dim) in the menu bar.

## [2.5.0] — 2026-10-20
### Changed
- Palette shifted to pure Matrix green (`#00FF40`), violet replaced with mint, across both the scene and the 8K master.
- Digital rain split into two parallax layers (22 far + 6 near columns); depth rays batched into one path.

## [2.4.0] — 2026-10-20
### Added
- Infinite Matrix depth: receding light corridor, full-screen digital rain, parallax dust, radiating rays.

## [2.3.0] — 2026-10-20
### Added
- Menu-bar status item (pause/resume, idle dim, open Aerial, reveal, quit).
- Idle auto-dim (45% after 5 min), occlusion/battery/Low-Power throttling.
- Telemetry uptime row and vault-seal progress bar.

## [2.2.0 – 2.2.2] — 2026-10-20
### Added
- Hacker terminal styling: sentinel console, trace-route panel, code rain, packet ticker, DEFCON badge, intrusion alert, CRT scanlines.
### Fixed
- Live-app CPU regression (100% → ~40%) via a static-master layer, a ~3.3 MP geometry overlay, and a full-Retina text overlay.

## [2.0.0 – 2.1.0] — 2026-10-20
### Added
- Initial procedural 8K master (radar vault, horizon, pylons, data walls) and the seamless 30-second HEVC loop.
