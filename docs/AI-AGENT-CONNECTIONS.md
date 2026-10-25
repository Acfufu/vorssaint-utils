# AI agent connections

The Dynamic Island's AI page keeps its existing overview cards. Its **Connections** button opens the native connection center. The same controls live under **Settings → Dynamic Island → AI agents**.

## Local readers

Claude, Codex, OpenCode and Copilot retain their existing readers, account behavior and preferences. Gemini CLI adds usage accounting from `~/.gemini/tmp/*/chats/session-*.json` and `session-*.jsonl`. Choose another Gemini home folder in the connection center when necessary; choose the home containing `tmp`, not an individual chat file. This folder preference stays on this Mac and is excluded from settings backups.

Gemini replies are identified by native session/message IDs. Repeated records and token patches replace the same reply rather than adding it again. File metadata caches avoid decoding unchanged files; rewritten or replaced files replace their previous contribution. Malformed or partially rewritten documents retain the last valid counters and show a read error. Records are rebuilt on launch and do not change the existing binary archive format. Only model IDs, response IDs, times, project folder names and counters are retained; prompts, replies and tool arguments are not copied into the usage store.

Gemini's prompt count includes cached input. The adapter subtracts that subset before assigning non-cached input, and counts thoughts once in billed output. Equal counters on different messages remain separate responses. This follows the [official CLI recording format](https://github.com/google-gemini/gemini-cli/blob/main/packages/core/src/services/chatRecordingService.ts), rather than treating every message as a cumulative session checkpoint.

Gemini does not manufacture task start/end or allowance events from usage records. Unsupported limits remain absent, and inactivity is not task completion.

### Gemini authentication and current availability

This adapter reads local files; it does not sign in to Gemini or verify an account's ability to start a new request. “No usage” means no readable usage within the accounting window, not a successful authentication check.

Google [ended Gemini CLI access through individual Google accounts on June 18, 2026](https://developers.googleblog.com/an-important-update-transitioning-gemini-cli-to-antigravity-cli/). Code Assist Standard/Enterprise and paid API-key paths remain separate supported options. An individual-account sign-in error directing the user to Antigravity is therefore not resolved by changing Vorssaint's log folder or retrying personal OAuth. Existing Gemini logs remain readable; Antigravity requires its own format and capability assessment and is not covered by the Gemini adapter.

For fresh-task acceptance, record the CLI version, supported authentication path and an actual successful model response before checking new log revisions. Stop at authentication consent or an unsupported-client error; never count a timeout, historical record or fixture as a new task. Vorssaint does not migrate external configurations, import keys or enable paid access during this check.

## Read-only magpie bridge

The bridge is **off by default**. Enable it in Connections, with magpie running on this Mac. The address is restricted to `127.0.0.1`; the default port is `3425`. The port is machine-specific and excluded from settings backups. No provider credentials are imported, no model/configuration is changed, and the client refuses HTTP redirects.

The client uses only:

- `GET /v1/magpie/usage?period=today` — today's summary.
- `GET /v1/magpie/usage/requests?period=today&limit=20&offset=0` — up to 20 recent requests.
- `GET /v1/magpie/quotas?kept=1` — cached quota windows; does not ask vendors to refresh accounts.

Each endpoint has its own result. A restricted summary does not hide accessible requests or quotas. HTTP success with unrelated JSON is an invalid response. A timeout, access denial and invalid port/response are shown separately. Partial connections are labeled separately from fully available connections. Partial and failed connections back off; **Check again** retries explicitly. Each endpoint independently retains its last successful payload and successful timestamp on failure, while showing the newest access/connection error. A successful empty response clears that endpoint’s retained rows. An endpoint succeeding does not refresh another endpoint’s timestamp. Cached readings older than ten minutes show an old-reading label; earlier-day summaries display their original date instead of “Today”. Age labels update while the view remains open, including when polling is paused. Changing the port or source configuration clears retained data from the previous connection. Cached quota timestamps are shown when available; a reading older than ten minutes is marked old. Account login identifiers and raw server error messages are not retained or displayed.

The summary and ledger can have different scopes in magpie: the request ledger may also include native file records. Those rows are labeled **Local logs**; they are not presented as evidence of a request having traversed the gateway. Recent requests use the public ledger's lowercase `rows` and `total` fields.

Cached summary/quota reads have a five-second request budget. The request ledger gets 25 seconds because a cold native-session index can take longer to build; the overall resource timeout is 30 seconds. These asynchronous reads are cancellable and do not block the main thread.

Magpie figures are an **independent scope, excluded from local totals**. Its ledger may include native log history already counted by Vorssaint. This first phase deliberately avoids adding overlapping aggregates or guessing request identities across tools. Request completion does not trigger a task-completion notice. Model/profile switching and unified request-level reconciliation are outside this phase.

## Lifecycle and verification

Source switches control discovery and reading. Turning the AI section off or locking/pausing the island stops background work; late responses cannot republish an old source generation. Local file discovery is refreshed every 15 seconds; gateway polling starts at 30 seconds and backs off on failure. The main thread does not scan or parse session files. Resuming a paused connection retries the gateway immediately; a canceled generation cannot overwrite the resumed connection. Gemini’s last update reflects successfully decoded file revisions, including after malformed rewrites or directory failures; cached records still expire after 91 days on error paths.

Developer builds include an isolated native inspection mode that renders the production connection center using real local sources without starting the app's unrelated hardware services or changing normal preferences:

```sh
VORSSAINT_BUILD_JOBS=2 ./build.sh --dev
open -n "build/stage.noindex/Vorssaint (Developer).app" --args --preview-agent-connections --with-magpie
```

Inspection preferences use a process-specific test domain so simultaneous preview windows remain independent. Manual recheck and source changes run another bounded newest-file sample through `onNativeRefresh`; rapid changes coalesce into one follow-up read. Results publish only for the current generation, providers and root configuration, using the configuration captured before reading. This prevents a disabled source or an older directory sample from republishing and avoids leaving native diagnostics at “Checking” after a switch. The normal shared service retains its existing refresh owner.

Add `--capture-agent-connections /absolute/output/directory` to save a native view capture and a report containing only source health and aggregate counts, then exit. Adding `--capture-recovery-scenarios` also captures 360/390/500/600-point gateway cards for simulated offline, partial-access and previous-day/stale states. These images visibly say **SIMULATED** and reuse live counters only to exercise presentation; they are not real gateway outage evidence. This is a Developer inspection window, not proof of OS-level notch positioning, screen permissions or a production release.

Behavioral coverage is part of `./build.sh --test-suite=agents`: both Gemini formats, revision replacement, cached-input accounting, file replacement/failure, source shutdown, gateway contracts, partial permissions, invalid responses and localized copy. The existing settings and localization suites cover backup boundaries and language coverage. Real source availability and native presentation must still be checked on the machine used for verification.

**Native probe scope.** Changes to presentation diagnostics must preserve the actual host's geometry and input assertions. Developer builds expose these commands:

```sh
./build/VorssaintDeveloper --hidden-reveal
./build/VorssaintDeveloper --hidden-reveal-delayed
./build/VorssaintDeveloper --quick-access-motion --glass
./build/VorssaintDeveloper --quick-access-clicks --glass
./build/VorssaintDeveloper --notch-presentation-test --glass
./build/VorssaintDeveloper --notch-presentation-test --capsule-fit --glass
```

**Contract.** These flags select the Developer probe instead of the normal application. Exit zero means all assertions in the selected mode passed; a missing screen or assertion failure exits one. Run them sequentially after compilation and record the active displays. The focused reveal/motion modes reuse the standard probe's assertions. Glass bitmap sampling can block the main thread beyond the animation duration; the probe permits a two-second bounded run-loop wait for interaction completion before checking centers, rims and transparent gaps.

Hidden reveal samples immediately after ordering the window in, then every run-loop turn over the first 80 ms. Each opening must start with a zero-height motion, expose an intermediate frame and actually check an unrevealed point. The delayed variant adds six 350 ms waits after early observation while retaining the interrupted opening. Every sample checks anchoring, stationary hover, rejection below the current surface and rejection of the target-bottom point while it is still outside both bounds surrounding the hit read. Its `HIDDEN REVEAL SAMPLES` line reports sample, intermediate, unrevealed-check and deliberate-delay counts. Reduce Motion uses the existing nonanimated expectations; it is not forced by the probe.

| Condition | Required probe result |
| --- | --- |
| Completion pending after synchronous bitmap capture | Service the run loop within the bound, then check input |
| Control still noninteractive at the deadline | Fail, retaining center/rim checks |
| Center/rim misses, transparent gap takes a click, or hover corridor disappears | Fail |
| Hidden-reveal geometry/input assertion fails | Fail with elapsed time, visible/target height and interaction state |
| Initial reveal frames or unrevealed-point checks were never observed | Fail; do not silently skip or retry into a pass |
| A late sample finds the target bottom inside the visible spring overshoot | Its hit is valid; the point below the current surface must still reject input |

**Good/base/bad cases.** A completed glass reveal accepts its controls. Immediate non-glass presentation remains valid. A control that never completes or accepts clicks outside its visible surface fails even when a bitmap rendered successfully.

**Required tests.** `NotchPresentationProbeArgumentTests` exercises every production `Mode` and ordinary launches. The focused native motion probe must reproduce a failure before its sequencing fix and pass afterward; rerun the full glass and fitted-capsule modes to check the original call site. Keep a failed run even when a later run passes. A passing probe is not a VoiceOver session, a full-screen/Spaces check or proof that an intermittent failure was repaired.

For hidden-reveal changes, run both `--hidden-reveal` and `--hidden-reveal-delayed`, retaining nonzero intermediate/unrevealed counts when Reduce Motion is off, then rerun the full ordinary, glass and fitted-capsule combinations. `--profile-only` additionally checks 288 transitions across six simulated menu-bar heights. The opt-in `--mission-control` actually enters and exits Mission Control on the current Mac; it separately verifies concealment/restoration and must not be inferred from the other probes.

**Wrong vs correct.** Elapsed wall time during synchronous bitmap rendering does not prove a main-thread animation callback ran. Wait for bounded interaction readiness and retain the rendered hit checks; do not force `interactive=true` or remove assertions to make the probe pass.

Likewise, `run(until: now + 0.08)` does not guarantee a sample at 80 ms: layout work can overrun that deadline. A target-bottom point is not always unrevealed. Observe the initial frames before yielding and evaluate hit rejection against the surface actually visible at the read; retain a late-sample native regression and the original lifecycle checks.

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

## Endpoint retention contract

**Scope / trigger.** Refresh failures must preserve useful counters without presenting a stale endpoint as healthy. This applies equally to compact island cards and connection-center details.

**Signatures.** `MagpieUsageReading.retainingSuccessfulData(from:)` merges endpoint payloads and timestamps. `health` reports `partial` when any but not all endpoints succeed; `allEndpointsReady` determines whether polling backoff resets. `displayHealth(_:updatedAt:now:)` marks successful readings older than 600 seconds stale without hiding a current failure. The service's optional `gatewaySession` dependency allows isolated HTTP lifecycle tests; production uses the normal loopback-only client.

**Contract.** `checkedAt` is the latest attempt. `summaryUpdatedAt`, `requestsUpdatedAt` and `quotasUpdatedAt` each describe that endpoint’s most recent successful payload. Failure copies payload/time only from the same configuration generation; it always publishes the new endpoint health. The compact summary never labels an earlier-day retained payload as today.

| Latest attempt | Retained payload | Published state |
| --- | --- | --- |
| All endpoints succeed | Replace each payload, including valid empty lists | Available |
| One endpoint fails | Keep only that endpoint’s last good payload/time | Partially available; failed section shows error and old-reading time |
| All endpoints fail | Keep all last good payloads/times | Current failure per endpoint; never stale success states |
| Successful payload older than ten minutes | Keep payload/time | Old reading |
| Port/source changes or source disabled | Clear previous generation | New source health or off |
| Pause then resume | Preserve payload; retry immediately | New attempt replaces health only after generation check |

**Good/base/bad cases.** Normal refresh updates three timestamps. Partial denial keeps the denied ledger without losing fresh quotas. Offline refresh after a prior success retains counters and exposes offline state. An empty successful ledger clears old rows rather than retaining them indefinitely.

**Required assertions.** `AgentConnectionTests.gatewayRecovery` exercises these transitions through the service and HTTP stub, including immediate retry on resume, source change clearing and stale/error precedence. Scanner tests exercise valid JSONL growth, trailing partial writes, committed corruption, recovery, successful timestamps and 91-day expiration on directory failure.

**Wrong vs correct.** Do not preserve the entire previous reading object when all endpoints fail, or replace it wholesale when only one succeeds. Merge payloads independently, publish every endpoint’s newest health, and retain each original successful timestamp.

## Phase A capabilities, directories and sessions

**Scope / trigger.** Capability support, current source evidence and local directory configuration are separate. Adding a new tool requires an `AgentAdapterDescriptor`, reader, explicit capability claims and corresponding tests; a folder existing does not establish successful accounting.

**Signatures.** `AgentAdapterDescriptor.all` registers each `AgentProvider` with supported `AgentCapability` values. `AgentLogRoot.all(home:defaults:)` resolves the same directories for discovery, watching and diagnostics. `AgentLogRoot.diagnostic(provider:roots:now:)` checks directory access and preserves errors. `AgentConnectionsService.noteLocalRead(_:sourceConfiguration:)` consumes production-reader telemetry, rejecting a different configuration. `AgentSessionSummary.build(records:sources:live:providers:now:limit:)` projects at most 100 local sessions without gateway rows.

**Contract.** `notchAgentsLogRoots` maps native tool IDs to a single chosen **log root**, replacing that tool's default roots; Gemini continues to use its separate home containing `tmp`. OpenCode expects the data folder containing `opencode.db`; Copilot expects the session-state folder containing each session's `events.jsonl`. These directories stay on this Mac and are excluded from backup. Restoring defaults removes the override, and a configuration change restarts the reader and discards obsolete source contributions. Multiple simultaneous roots/profiles remain phase B.

`AgentConnectionStatus.observedCapabilities` records current observed evidence separately from supported capabilities. Actual log reads supply `readHealth` and `readAt`; those transient cursor fields are deliberately excluded from the binary archive. Native usage timestamps are last successful reads, not directory existence times. Supported but unobserved capabilities say “Not reported”; unsupported features say “Not supported”. Opening the original app remains explicitly unsupported.

Gemini JSONL retains typed session/message metadata and a committed-line cursor. Appends verify the existing shared bounded first/last-prefix fingerprint before decoding appended complete lines. Replacement, truncation, same-size rewrites and changed boundary bytes replay the file. This detects native append/rewrite/rotation patterns; the bounded fingerprint is not a cryptographic whole-file integrity guarantee. A failed batch cannot mutate the cached accumulator. A partial final line waits for its newline; the existing 32 MiB file and 8 MiB line bounds remain. No prompts, replies or tool arguments enter the accumulator.

| Input/result | Behavior |
| --- | --- |
| Directory exists but no production read yet | Checking, not available |
| Directory missing / access denied / listing failure | Not found / access denied / unreadable |
| Successful read with current-window counters | Usage capability observed |
| Successful empty read | No usage, distinct from read failure |
| Directory switch followed by old telemetry | Reject obsolete configuration |
| Source turned off | No discovery/read; old contribution removed |
| Gemini append, correction or replay | Same native message contribution replaced once |
| Local history with no task event | Task state not reported; never assume completed |
| Gateway request shown beside local sessions | Separate scope; never added to local totals |

The island retains overview as its initial page and adds a session-view switch. Native sessions group only their native tool/session identity; running turns join through the store's exact source-file relationship. Live counters are not added again to the session total. Missing native session IDs remain individual unknown records, not heuristic merges. Unknown supplier/account/project/model fields show “Not reported”. Local costs distinguish reported, estimated, mixed and unpriced contributions. Gateway costs are numbers reported by magpie, not proof of subscription charges or provider billing. Request details show provenance, request time and the endpoint's retained-reading status; account identity is not guessed or imported.

**Good/base/bad cases.** A recognized local usage event makes usage available. A readable empty file remains no usage. An inaccessible folder is not silently treated as an absent installation. Gemini's normal append decodes only new bytes, while a bad committed batch retains the previous successful projection. A session and its running turn share counters once, not twice.

**Required assertions.** `AgentConnectionTests.phaseA`, `incrementalGemini` and `sessionProjection` exercise registry coverage, machine-local roots, true read failure, delayed telemetry after source change, append-only decoding, cold replay equivalence, replacement/truncation, failure/repair and cost/state boundaries. Existing archive-layout and summary-cache tests retain coverage of unchanged archive bytes and cached totals. Native layout and live-source checks are recorded separately in the validation document.

**Wrong vs correct.** Do not use `root.exists` as proof of available usage, or combine displayed live counters with their session's usage records. Use reader outcomes for availability and the native source-file relationship for session/turn presentation.

Wholly unpriced session costs use the short localized unpriced label; an unknown amount never renders a numeric zero or a minimum-cost claim. A partial priced subtotal retains its lower-bound marker and provenance. Gateway `priced: false` explicitly means unpriced; an absent cost otherwise means not reported. The native-log provider sentinel `session-unknown` projects to no known supplier for display, while the raw contract value remains intact.
