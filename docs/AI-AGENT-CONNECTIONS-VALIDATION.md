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
