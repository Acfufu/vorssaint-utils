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
