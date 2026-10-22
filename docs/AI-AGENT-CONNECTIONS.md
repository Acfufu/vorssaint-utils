# AI agent connections

The Dynamic Island's AI page keeps its existing overview cards. Its **Connections** button opens the native connection center. The same controls live under **Settings → Dynamic Island → AI agents**.

## Local readers

Claude, Codex, OpenCode and Copilot retain their existing readers, account behavior and preferences. Gemini CLI adds usage accounting from `~/.gemini/tmp/*/chats/session-*.json` and `session-*.jsonl`. Choose another Gemini home folder in the connection center when necessary; choose the home containing `tmp`, not an individual chat file. This folder preference stays on this Mac and is excluded from settings backups.

Gemini replies are identified by native session/message IDs. Repeated records and token patches replace the same reply rather than adding it again. File metadata caches avoid decoding unchanged files; rewritten or replaced files replace their previous contribution. Malformed or partially rewritten documents retain the last valid counters and show a read error. Records are rebuilt on launch and do not change the existing binary archive format. Only model IDs, response IDs, times, project folder names and counters are retained; prompts, replies and tool arguments are not copied into the usage store.

Gemini's prompt count includes cached input. The adapter subtracts that subset before assigning non-cached input, and counts thoughts once in billed output. Equal counters on different messages remain separate responses. This follows the [official CLI recording format](https://github.com/google-gemini/gemini-cli/blob/main/packages/core/src/services/chatRecordingService.ts), rather than treating every message as a cumulative session checkpoint.

Gemini does not manufacture task start/end or allowance events from usage records. Unsupported limits remain absent, and inactivity is not task completion.

## Read-only magpie bridge

The bridge is **off by default**. Enable it in Connections, with magpie running on this Mac. The address is restricted to `127.0.0.1`; the default port is `3425`. The port is machine-specific and excluded from settings backups. No provider credentials are imported, no model/configuration is changed, and the client refuses HTTP redirects.

The client uses only:

- `GET /v1/magpie/usage?period=today` — today's summary.
- `GET /v1/magpie/usage/requests?period=today&limit=20&offset=0` — up to 20 recent requests.
- `GET /v1/magpie/quotas?kept=1` — cached quota windows; does not ask vendors to refresh accounts.

Each endpoint has its own result. A restricted summary does not hide accessible requests or quotas. HTTP success with unrelated JSON is an invalid response. A timeout, access denial and invalid port/response are shown separately. Failed connections back off; **Check again** retries explicitly. Last successful data remains visible on disconnection with its timestamp and connection status. Cached quota timestamps are shown when available; a reading older than ten minutes is marked old. Account login identifiers and raw server error messages are not retained or displayed.

The summary and ledger can have different scopes in magpie: the request ledger may also include native file records. Those rows are labeled **Local logs**; they are not presented as evidence of a request having traversed the gateway. Recent requests use the public ledger's lowercase `rows` and `total` fields.

Cached summary/quota reads have a five-second request budget. The request ledger gets 25 seconds because a cold native-session index can take longer to build; the overall resource timeout is 30 seconds. These asynchronous reads are cancellable and do not block the main thread.

Magpie figures are an **independent scope, excluded from local totals**. Its ledger may include native log history already counted by Vorssaint. This first phase deliberately avoids adding overlapping aggregates or guessing request identities across tools. Request completion does not trigger a task-completion notice. Model/profile switching and unified request-level reconciliation are outside this phase.

## Lifecycle and verification

Source switches control discovery and reading. Turning the AI section off or locking/pausing the island stops background work; late responses cannot republish an old source generation. Local file discovery is refreshed every 15 seconds; gateway polling starts at 30 seconds and backs off on failure. The main thread does not scan or parse session files.

Developer builds include an isolated native inspection mode that renders the production connection center using real local sources without starting the app's unrelated hardware services or changing normal preferences:

```sh
VORSSAINT_BUILD_JOBS=2 ./build.sh --dev
open -n "build/stage.noindex/Vorssaint (Developer).app" --args --preview-agent-connections --with-magpie
```

Add `--capture-agent-connections /absolute/output/directory` to save a native view capture and a report containing only source health and aggregate counts, then exit. This is a Developer inspection window, not proof of OS-level notch positioning, screen permissions or a production release.

Behavioral coverage is part of `./build.sh --test-suite=agents`: both Gemini formats, revision replacement, cached-input accounting, file replacement/failure, source shutdown, gateway contracts, partial permissions, invalid responses and localized copy. The existing settings and localization suites cover backup boundaries and language coverage. Real source availability and native presentation must still be checked on the machine used for verification.

## Adapter contract for maintainers

**Scope / trigger.** Adding a file reader or gateway endpoint changes the boundary between discovery, normalization, accounting and UI. Keep decoding in `GeminiReader` / `MagpieReadOnlyClient`; views consume typed `AgentConnectionsSnapshot` values.

**Signatures.** `GeminiReader.records(_:jsonLines:since:)` returns stable identity/usage pairs. `GeminiReader.Scanner.read(root:now:shouldContinue:)` replaces per-file readings and checks cancellation between files. `MagpieReadOnlyClient.read(base:using:now:)` returns three independent endpoint results. `AgentConnectionsService.synchronize()`, `pause()`, `stop()` and `refresh(force:)` own lifecycle and publication generations.

**Payload and preferences.** Public request-page fields are `rows` / `total` (the private Go `usage.RequestPage` uses different struct names). Summary uses `calls`, `input`, `output`, `cache_read`, `cache_write`, `cost`, `unpriced`. Quotas use `{object:"list",data:[...]}`; a card may have no windows, an error, or an old/missing `readAt` / `asOf`. Do not retain `user`, provider account identifiers or raw errors. `notchAgentsGemini` defaults on; `notchAgentsMagpie` defaults off. `notchAgentsGeminiRoot` and `notchAgentsMagpiePort` stay machine-local.

**Validation and errors.**

| Input/result | Required behavior |
| --- | --- |
| Repeated native message ID | Replace its contribution |
| Same token counts, different message IDs | Count both responses |
| Cached input greater than prompt, negative counters, malformed complete document | Reject; retain last valid file reading and expose failure |
| JSONL trailing incomplete line | Wait for the next committed revision |
| Missing/disabled folder | Show not found/off; do not manufacture usage |
| HTTP 401/403 | Mark only that endpoint access denied |
| Non-JSON/unrelated successful HTTP response | Mark invalid |
| Timeout/disconnection | Mark unavailable; preserve last successful payload with age |
| Source switch/pause during reading | Cancel subsequent file reads/network work; reject old generation publication |

**Good/base/bad cases.** A current Gemini JSONL reply with a native ID is a normal usage record. An unchanged legacy JSON file is a cached base case. A half-written JSON rewrite is a failed read, not zero usage. A magpie summary denied while its ledger succeeds is a partial connection, not a failed entire bridge.

**Required assertions.** `AgentConnectionTests` covers independent equal counters, JSONL replacement, downward correction, cached-input/thought normalization, native identity propagation, archive exclusion, file replacement, incomplete writes, cancellation, disable/pause/stop, public ledger decoding, GET-only cached quotas, partial access, response validation, error/identity removal and every supported locale. Keep the existing `agents`, `settings` and `localization` suites green, then build and selftest the application separately.

**Wrong vs correct.** Do not decode the private Go request-page struct by capitalized names or add its aggregate to native logs. Decode the public `usageapi.Ledger` fields and display its independent source scope. Do not turn an old Gemini record into today's activity to make a preview look populated; preserve the 91-day range and report historical decoder validation separately.
