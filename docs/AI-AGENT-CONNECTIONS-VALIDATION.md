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
