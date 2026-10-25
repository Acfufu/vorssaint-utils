# AI connections: local phase-one validation

Date: 2026-10-23. Environment: Mac17,4, macOS 27.0.1; build target macOS 14, MacOSX26 SDK. Status: implemented and locally validated in the Developer variant. Not released or pushed.

## Delivered

- Native connection center in AI settings and from the Dynamic Island's AI page.
- Per-source switches, typed availability/error states, Gemini home selection and a loopback magpie port preference.
- Gemini legacy JSON and current JSONL usage accounting, native message identity, revisions, cached-input normalization, cancellation and private metadata-only storage.
- Opt-in GET-only magpie summary, recent-request and cached-quota access. Independent endpoint errors and separate gateway accounting scope; no configuration/model changes or provider credential import.
- Overview gateway card and native Developer inspection mode. New copy covers all 15 supported locales.

## Checks performed

| Check | Result |
| --- | --- |
| `VORSSAINT_BUILD_JOBS=2 ./build.sh --dev` | Passed; bundle assembled and locally signed; no compiler warnings |
| Developer executable `--selftest` | `SELFTEST OK` |
| `VORSSAINT_BUILD_JOBS=2 ./build.sh --test-suite=agents` | 879 checks passed |
| `./build/metrics-tests --suite=localization --suite=settings` | 8,352 localization + 534 settings checks passed |
| `git diff --check` | Passed |
| Native UI accessibility inspection | Production connection center opened; all five source switches and port/refresh controls present |
| Native Gemini switch off/on | Off hid the source path; on restored its no-current-usage status and source path |
| Native view captures | Connection center viewport and the production overview gateway card rendered and visually inspected |

The initial runs exposed a public-ledger field mismatch and insufficient cold-read time. The implementation now decodes public `rows` / `total` fields, and the ledger receives its own bounded 25-second request budget. These were repaired and revalidated; early failing snapshots are not counted as successful evidence.

## Real local source evidence

The isolated Developer inspection used real local files and `127.0.0.1:3425`; it did not use the mock HTTP protocol or generated usage data.

- **Gemini:** one real legacy document from 2026-04-07 decoded as one usage record totaling 6,371 tokens. This lies outside the existing 91-day accounting window, so the actual current UI correctly showed no usage and zero current-window records. No fresh Gemini inference or paid request was started to populate the interface.
- **magpie:** summary, request ledger and cached quotas all returned valid responses. The saved inspection captured 20 recent rows, a ledger total of 1,080, and 9 quota cards. These are a dated snapshot and can change as local activity continues.
- The magpie ledger included native-file records. They were labeled **Local logs**, and gateway numbers were not added to native totals. The gateway summary reported zero for its own current scope; that was retained rather than replaced with request-ledger totals.
- Some upstream quota cards themselves reported errors or no windows. Those remain visible as unreadable/not reported, even though the gateway endpoint is reachable. Successful HTTP access is not proof every upstream account is healthy.

Private inspection outputs are ignored build artifacts, not publication/customer evidence:

- `build/ai-connections-validation/live-inspection.json` — health and aggregate counts only.
- `build/ai-connections-validation/connections-native.png` — native connection-center viewport.
- `build/ai-connections-validation/island-gateway-native.png` — the same native gateway card used by the AI overview, hosted for inspection.

## Limits of this validation

The native captures are Developer inspection views, not screenshots proving physical camera-cutout positioning. A fresh real Gemini task and its continuous updates were not exercised; revision/update behavior was verified with fixtures and the decoder was checked against the real historical file. No production release, OS-level notch positioning across displays, VoiceOver session, long-running soak or minimum-version macOS runtime certification was performed. Those claims must not be inferred from compilation, selftest or these screenshots.

See [the connection contract](AI-AGENT-CONNECTIONS.md) for source semantics, payload shapes, failure behavior and the inspection command.

## Recovery improvements — 2026-10-23

This follow-up implements per-endpoint magpie retention, current endpoint errors, partial-availability status, failure backoff for partial connections, immediate retry on resume, 10-minute old-reading labels and original dates for earlier-day summaries. It also fixes Gemini last-success timestamps and deterministic, window-bounded retained counters after directory failures. Preview preferences now use a process-specific test namespace.

Validation on Mac17,4 / macOS 27.0.1, MacOSX26 SDK:

- `VORSSAINT_BUILD_JOBS=2 ./build.sh --test-suite=agents`: **893 checks passed**.
- `./build/metrics-tests --suite=localization --suite=settings`: **8,352 + 534 checks passed**.
- Developer build and `--selftest`: passed. Relevant build/test logs contain no compiler warnings.
- HTTP-stub lifecycle tests: initial success, partial access denial retaining prior ledger, total outage preserving counters with current errors, pause/resume recovery, valid empty responses clearing rows, source changes clearing prior data, and stale/error precedence.
- Gemini fixtures: successive JSONL revisions, trailing partial line, committed bad line, recovery without duplicates, successful modification timestamps, pause/resume, and cache expiration after 91 days even when directory reads fail. These are fixture tests, not a fresh live Gemini inference.

The live-local probe again reached all three magpie endpoints, retrieving 20 recent rows, a ledger total of 1,283 and 9 quota cards on the final follow-up capture. These are dated, changing readings; the independent gateway summary remained zero. Gemini still had no current-window records; its real historical document decoded to 6,371 tokens. No paid inference was started and no external tool configuration was written.

Native outputs are ignored local build artifacts under `build/ai-connections-recovery/`:

- `connections-native.png`, `island-gateway-native.png`, `live-inspection.json`: real local read-only inspection.
- `simulated-offline-native.png` (360 points), `simulated-partial-native.png` (390), `simulated-stale-native.png` (500), `simulated-offline-wide-native.png` (600): production native card rendering with **simulated** failure/age state and retained live counters. Each visibly carries a SIMULATED label. These validate presentation, not a real outage or access denial. The previous-day timestamp is simulated too.

The first capture exposed duplicate compact error/old-reading labels. Those were removed before final Developer rebuild and recapture. Physical notch positioning, multiple displays, VoiceOver, a live new Gemini task, and long-running soak remain outside this validation. No push or release.

## Phase A implementation completion — 2026-10-23

The original planning document was updated first to distinguish initial design, delivered work and outstanding acceptance. A standalone interactive mockup was shown before native UI changes. It uses labeled example data; browser checks covered navigation, unknown fields, diagnosis states and 360/390/500/600-point widths without horizontal overflow.

Implemented in this follow-up:

- Explicit capability registry and separate observed capability evidence, including unsupported Gemini task/allowance events and unsupported app restoration.
- Machine-local single-root overrides for each original native source, wired into the same discovery, watching and accounting paths. Gemini retains its dedicated home-folder setting.
- Native reader I/O health and read times, directory-access errors, source-configuration guards and manual recheck. Health changes publish even without new usage records. These diagnostic fields stay out of the existing binary archive.
- Gemini JSONL committed-line cursor, bounded shared fingerprint validation, appended-only decoding and replay after replacement/truncation/boundary changes. Transactional failure retains last successful data.
- Default overview retained; native session navigation and details added. Local sessions and independent gateway requests stay separate. Unknown fields, cost provenance, event time, endpoint read time and quota reset dates are explicit.
- Developer-only live sample inspector uses the production readers on the newest file per enabled source, with isolated preferences. Its sample is not the full accounting history or a physical notch-position test.

Final automated checks:

| Check | Result |
| --- | --- |
| `./build.sh --test-suite=agents` | 914 checks passed |
| `./build/metrics-tests --suite=notch --suite=settings --suite=localization` | 66,328 + 534 + 8,352 checks passed |
| Combined checks above | 76,128 passed |

Early runs exposed test harness context, canonical temporary-directory paths and archive property-order expectations; these were corrected and rerun. The existing summary-cache comparison continues to assert cached totals independently of the new session projection, which has separate native-identity, source relationship, cost and no-double-count assertions. Interrupted compiles while source was changing are not passing evidence. The notch harness emitted an AppKit text-layout diagnostic; its checks still passed. This is not evidence of a VoiceOver session or a system accessibility setting change.

The final display correction uses a short localized “Unpriced” label for wholly unpriced local sessions or explicitly unpriced gateway rows. An absent gateway cost without an explicit unpriced flag remains “Not reported”. Native-log `session-unknown` provider values remain unchanged in the decoded contract but render as “Not reported” in both request details and the connection center; no provider is inferred from an agent/model name. The supplier projection has a regression assertion. All 15 connection catalogs include the short unpriced label.

Fresh Gemini CLI validation was attempted twice in an empty temporary workspace using existing authentication and read-only approval mode: **75.11 seconds timeout**, then **120.16 seconds timeout** with extensions disabled and no matching MCP server allowed for that invocation. No successful response was observed; the second report found no authentication/quota error evidence. The cause remains undetermined. The process group was stopped at the deadline, and no persistent external configuration was changed. These attempts do **not** complete the fresh-task acceptance criterion. Reports: ignored local `build/phase-a-gemini-live-report.json` and `build/phase-a-gemini-live-2-report.json`.

The additional `--notch-presentation-test` run **failed** (`build/phase-a-notch-host.log`): 1,533 samples, 2 opening native resizes, 1,000 repeated updates, 1 file drop, 42 timer transitions; failures include missing intermediate hidden-reveal frames, hits in unrevealed content and simultaneous shortcut geometry/hit targets. This is separate from the passing 66,328 notch unit checks. The window host and presentation probe sources are unchanged from `8c1dbc02`; a baseline runtime comparison has not been performed, so this is recorded as an unresolved acceptance failure without assigning a cause. No claim of complete phase A or physical notch acceptance is made.

The native Developer inspector is a bounded, newest-file-per-source sample, independent of normal persistent accounting. A time-budget cutoff now reports “Partially available”, rather than an indefinite “Checking”. Native UI interaction checked the capability disclosure, session tab, detail sheet and Escape dismissal through macOS accessibility automation. A current single display has a 2x backing scale and a physical safe area; that metadata and native app screenshots do not constitute camera alignment, multi-display, different-scale, VoiceOver, minimum-OS or long-running soak acceptance.

Final `VORSSAINT_BUILD_JOBS=2 ./build.sh --dev` succeeded with no compiler warnings; `VorssaintDeveloper --selftest` returned **SELFTEST OK**. Final logs are ignored local `build/phase-a-final-{agents,ui-suites,developer,selftest}.log`. The binary is stamped `8c1dbc02-dirty`, reflecting the uncommitted source used to build; the local work commit follows validation.

Final native captures are under ignored `build/phase-a-final-native/`, produced with `--preview-agent-connections --capture-agent-connections … --with-magpie`. `live-inspection.json` reports 91 local sample sessions: Claude/Codex ready, Copilot no usage, OpenCode partial because of the bounded inspection. Gemini has zero current-window records; one historical document still decodes to 6,371 tokens outside the window. All three magpie endpoints were ready: 20 recent rows, ledger total 2,294 and 9 quota cards (changing local readings). The independent gateway summary reported zero and was not replaced with local usage.

`session-detail-native.png` visibly shows short “未定价”; `request-detail-native.png` shows supplier “未报告” and the independently reported cost/provenance. Native session lists cover 360/390/500/600 points in light/dark; inspected captures show no horizontal overlap. Detail sheets, request rows and the native island gateway card use production SwiftUI views with real read-only local data. These are native component/window captures, not proof of system-level notch placement. The interactive Developer inspector remains local only. No push, publication or release.

Final interactive check also reopened the newly built Developer window, expanded the capability matrix, opened the session tab, clicked a real Codex session and confirmed accessibility text contains supplier “未报告” and cost “未定价”. Escape dismissed the detail sheet and returned to the session list. Actual app screenshots are `connections-interaction.png` and `session-detail-interaction.png` in the final native folder. This validates exposed labels and interaction, not an actual VoiceOver user session.


## Phase A acceptance diagnosis — 2026-10-25

Starting point: local merge `1a5f250f` includes remote `4f510c07` and the earlier Phase A implementation `812c7b68`. The original host and probe had no upstream changes in this synchronization. Work remains local, with no publication or release. Earlier dated failures above remain part of the record.

### Gemini fresh-task boundary

The installed Gemini CLI **0.65.0** matched npm's current stable version. A bounded invocation in an empty temporary workspace, using plan mode, disabled extensions and no matching allowed MCP server, stopped at the browser-authentication consent prompt. It timed out after **75.11 seconds** without a model response; the owned process group was stopped. This identifies the current attempt as authentication-blocked, rather than evidence of a model request or reader failure. It does not retroactively establish the cause of the two older attempts.

The user then attempted interactive sign-in and reported the unsupported individual Code Assist client / migrate to Antigravity error. Google's [May 19 service announcement](https://developers.googleblog.com/an-important-update-transitioning-gemini-cli-to-antigravity-cli/) and [June 18 maintainer notice](https://github.com/google-gemini/gemini-cli/discussions/28017) confirm that individual-account access ended on June 18, 2026. A stable CLI upgrade or repeated personal OAuth login is not a remedy. Supported enterprise or paid API access is a separate prerequisite; no credentials, billing, external configuration or migration were changed here.

**Result: fresh Gemini task and successive live updates remain externally blocked.** The local reader remains useful for existing logs and supported Gemini CLI authentication paths. Antigravity is a separate future adapter assessment, not an automatically supported replacement. “No usage” in the connection center is a local-file result, not an account-login result.

### Native presentation comparison and fix

Environment: Mac17,4 / macOS 27.0.1, MacOSX26 SDK. Two actual displays were attached. The final AppKit query reported a built-in display at 1710×1107 points, safe-area top 33.5 points, and an external display at 2560×1440 points with no top safe area; both reported a 2× backing scale. `displayMoves=3` means three transitions between those two displays. The probes additionally construct simulated notch/capsule geometries; that does not mean those represent additional physical displays.

| Native check | Observed result |
| --- | --- |
| Unmodified upstream `4f510c07`, signed Developer bundle | Passed, 3,084 samples, 52.01 s |
| Merged `1a5f250f`, signed bundle / raw executable | Both passed, 2,932 / 3,099 samples |
| Historical concurrency replay: standard probe + selftest + native capture | All passed; probe 3,096 samples, 50.96 s |
| Native `--quick-access-clicks --glass` | Passed, including control rims and transparent gaps |
| Original full glass / fitted-capsule glass | Both failed: all nine floating-control hit checks rejected input |
| Extracted `--quick-access-motion --glass`, before fix | Failed in 10.33 s; every control reported `interactive=false`, `contains=false`, `hit=false` |
| Same focused probe, after fix | Passed in 8.47 s with all original hit assertions retained |
| Full glass / fitted-capsule glass after fix | Both passed, 62.67 / 56.63 s; 3 display moves each |
| Focused `--hidden-reveal`, diagnostic build | Three consecutive passes, 19.15 / 19.21 / 19.30 s |
| Lower-priority hidden reveal concurrent with native capture | Passed, 18.71 s; capture 17.36 s |

The confirmed glass failure was in **Developer probe sequencing**. Synchronous bitmap capture could occupy the main thread beyond the animation duration; the probe checked interaction before allowing SwiftUI's completion to run. The shared glass-reveal check now permits a bounded two-second run-loop wait for interaction, explicitly fails if it never becomes interactive, and then checks every center, rim, transparent gap and hover corridor. Shipping window-host and quick-access logic were not changed. The focused mode uses the same assertions as the full probe and supplies a short native regression command.

A separate pre-fix fitted-capsule run reproduced one historical “hidden reveal accepted clicks in unrevealed content” assertion. The new `--hidden-reveal` entry and failure context (elapsed time, visible/target height, geometry and interaction state) make that case independently diagnosable. Passing focused runs do **not** prove its intermittent cause is repaired. The original hidden-reveal and simultaneous-shortcut failure remains distinct from the confirmed glass sampling issue.

Evidence is local and ignored under `build/phase-a-acceptance-20261025/`: per-invocation `*.report.json`, `*.stdout.private`, `*.stderr.private`, baseline/build logs and native captures. The baseline worktree was archived after its results were retained in this folder. Private source files and credentials are not copied into this validation document.


### Native inspector interaction and final checks

Real native interaction found and fixed another Developer inspection issue: changing a source cleared native diagnostics, but the inspector had only performed its initial sample, leaving the four original sources at “Checking”. The inspector now handles the existing `onNativeRefresh` callback; preference changes on an injected connection service request it too. Reads coalesce, and generation/provider/root checks discard outdated results before publishing. The normal shared service keeps its existing `AgentUsageService` owner.

The native regression switched Gemini off and back on while sampling was in progress. After the replacement sample, Claude/Codex returned to available, OpenCode to partially available when its bounded read reached the deadline, and Copilot to no usage. Gemini restored its source path and no-current-usage state. A partial bounded sample is retained as partial, not relabeled fully available. The earlier failed native state is retained in `native/source-state.private.txt`; the recovered state is in `native/refreshed-source-state.private.txt`.

Additional native checks exercised capability disclosure, a real Codex session detail and Escape dismissal. The detail showed unknown supplier/account/state as “Not reported” and cost as “Unpriced”. Real local captures sampled 100 sessions, Gemini zero current-window records and 6,371 tokens from its historical document only. No magpie service was listening on port 3425 in this run; all three endpoint states and the native card correctly showed offline. Earlier successful gateway snapshots remain historical evidence, not current availability claims.

Final related suites: **66,424 notch + 914 agents + 536 settings + 8,397 localization + 480 metrics = 76,751 checks passed**. The notch harness emitted its known AppKit text-layout diagnostic without failing checks. The native interaction above covers the inspector refresh change; the unit count alone is not evidence of that UI flow. Developer builds, selftest, bundle signature verification and diff/link checks are recorded alongside the native logs.

Acceptance remains partial: Gemini fresh inference requires a supported authorized account/API path; the intermittent hidden-reveal assertion still lacks a confirmed cause/fix. Both attached displays had 2× backing scale, so 1×/mixed-scale display behavior remains unverified. Complete physical camera alignment and interactions, full-screen/Spaces transitions, VoiceOver, Reduce Motion/Transparency settings, minimum-version macOS and long-running soak are not certified by these tests. Phase B/C did not begin.

The final manual recheck refreshed source read times and repopulated the session list with newly read Codex usage; opening its detail and pressing Escape passed again. `native/connections-refreshed-interaction.png`, `native/sessions-refreshed-interaction.png` and `native/session-detail-refreshed-interaction.png` are actual app-window captures after source switching/recheck. `native/manual-recheck-state.private.txt` retains the observed native accessibility state. These are local sample evidence, not a new Gemini task or an actual VoiceOver user session.

The final build log is `final-validated-build.log` (no compiler warnings), followed by `final-validated-selftest.log` (`SELFTEST OK`) and successful strict deep bundle-signature verification. The built source stamp is `1a5f250f-dirty`; the local work commit follows validation. The temporary implicit-strong-capture warning in an intermediate inspection build was fixed and rebuilt before this final gate. No debug-only log statements or test assertions were removed to obtain a pass.

## Hidden-reveal acceptance continuation — 2026-10-25

The user explicitly kept Gemini fresh inference as an external blocker and authorized completing feasible local acceptance. This continuation starts at local checkpoint `e683345c`. The dated unresolved hidden-reveal status above is superseded by the diagnosis below; the Gemini boundary is unchanged.

### Reproduction and cause

The first isolated `--hidden-reveal` run reproduced both historical hidden-reveal assertions. Its first opening reported **1.014458 s elapsed**, **230.7587 pt visible height**, **228 pt target height**, and noninteractive floating controls. The point the old probe called unrevealed was 226 pt below the top, already inside the visible spring overshoot.

Temporary diagnostics separated presentation, ordering and run-loop durations and tested a point 8 pt below the currently visible bottom. A normal diagnostic run passed. Changing only the requested observation wait from 80 ms to 350 ms reproduced the old failure in **all nine openings**; all nine target-bottom points were visible and hit, while all nine outside points rejected input. This confirms a **Developer probe observation error**, not evidence of a shipping window-mask defect. A run-loop deadline does not limit work already executing in that turn, and an overshoot is not a missing initial animation frame.

The fix observes immediately after ordering in and repeatedly during the early reveal, requires a zero-height motion start plus observed intermediate and unrevealed-hit checks for every opening, and evaluates hits against the actual visible bounds before and after the read. It additionally checks the surface below its current bottom, allowing legitimate floating controls in that area. Missing observations still fail; no retry converts them into a pass. Existing repeated-open, interrupted-open, withdrawal, hover, anchoring and nonanimated assertions remain. Shipping `NotchWindowHost` and quick-access animation/input code are unchanged.

`--hidden-reveal-delayed` retains the same early checks, adds six deliberate 350 ms late observations, and preserves the interrupted second opening. Its first post-fix run passed in **24.18 s**, with **93 samples, 87 intermediate/unrevealed checks and six delays**. This is the native regression seam; the existing argument tests also exercise the new dispatch mode. Temporary diagnostic logging and its environment override were removed before final validation.

### Current local checks

Evidence for this continuation is ignored under `build/phase-a-hidden-reveal-20261025/`. `baseline`, `timing` and `delayed-red` retain the red/control evidence; later native invocations have separate result and output files. The reproducible sequential driver is `run_native_regressions.py` in that directory.

- Developer build: no compiler warnings; source stamp `e683345c-dirty`.
- Selftest: `SELFTEST OK`; strict deep bundle-signature verification passed.
- **76,752 checks passed:** notch 66,425; agents 914; settings 536; localization 8,397; metrics 480. The notch harness again emitted its existing AppKit text-layout diagnostic without a failed check.

The native result matrix and interaction evidence below record the final checks for this continuation.

| Native command | Result |
| --- | --- |
| `--hidden-reveal` | Passed, 19.46 s; 85 intermediate/unrevealed checks |
| `--hidden-reveal-delayed` | Passed, 24.18 s; 93 samples, six deliberate late observations |
| `--notch-presentation-test` | Passed, 50.62 s; 3,058 full-probe samples |
| `--notch-presentation-test --capsule-fit` | Passed, 46.93 s; 2,722 samples |
| `--notch-presentation-test --glass` | Passed, 59.20 s; 2,976 samples |
| `--notch-presentation-test --capsule-fit --glass` | Passed, 57.49 s; 2,654 samples |
| `--quick-access-clicks --glass` | Passed, 2.28 s; native WindowServer center/rim/gap routing |
| `--profile-only` | Passed, 76.14 s; 7,079 samples, 288 transitions, six menu-bar heights |
| `--mission-control` | Passed, 13.32 s; real Mission Control entry/exit, concealment, frame changes and restoration |

Each full-probe run included 1,000 repeated updates, one file drop, 42 timer transitions and three moves between the two attached displays. A fresh AppKit query confirmed 1710×1107-point built-in / 2560×1440-point external displays, both 2×, with safe-area tops 33.5 / 0 pt. Reduce Motion, Reduce Transparency and Increase Contrast were false; their system settings were not changed. The probes construct additional simulated geometries on those real displays, not additional physical hardware.

### Native keyboard and window evidence

The freshly built isolated inspector read real local files: Claude, Codex and OpenCode were available; Copilot and Gemini had no current usage; magpie displayed unconnected endpoints. The first real Codex session showed 24M tokens, project `vorssaint-utils`, model `gpt-6-astra`, activity time 14:21, and unknown supplier/account/state plus unpriced cost. These are bounded inspection readings, not proof of a new Gemini request or the complete persistent ledger.

Actual keyboard input verified focusing the native tab group, Right + Space selecting Sessions, Tab focusing the first Codex row, Space opening its detail, and Escape dismissing it and restoring focus to that row. Reopening from the restored focus also passed. Accessibility text and the native sheet screenshot were inspected; this is keyboard/accessibility-API coverage, not a VoiceOver speech session.

The inspector entered macOS full screen through its green window control and returned with Escape, preserving the source and session views. Control-Command-F did not toggle this minimal inspector, so that shortcut is not certified. Its content intentionally remains a fixed 540-point inspection viewport in full screen. This verifies the inspector's window round trip; the separate Mission Control probe verifies production notch-host concealment and restoration. Neither is a comprehensive island-over-full-screen-app / Spaces test.

Current actual window captures and accessibility traces are under `native/` in this continuation's evidence directory: `connections.png`, `sessions.png`, `session-detail.png`, `fullscreen.png`, `fullscreen-restored.png` and `keyboard-*.private.txt`. The interactive detail remains open locally. No mock data or image reconstruction was used for these captures.

**Acceptance status:** the reproduced hidden-reveal failures, glass hit checks, local display geometry matrix, Mission Control behavior and bounded native keyboard/window interactions are closed for this Mac. Gemini fresh inference and successive live Gemini updates remain externally blocked by user direction. Phase A is not universally certified: physical camera pixel alignment, island behavior over arbitrary full-screen apps/Spaces, 1×/mixed-scale displays, VoiceOver speech, alternate system accessibility settings, minimum-version macOS and long-running soak remain unverified. Phase B/C were not started. No push or release.
