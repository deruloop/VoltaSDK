# Changelog

All notable changes to this package. Versioning: [SemVer](https://semver.org).
The 1.x line is the complete feature set, including the iOS 27 extension
(multi-provider, PCC, Dynamic Profiles bridge) and the evaluation engine;
minor versions add, patch versions fix, and nothing shipped changes shape
without a major version. The 0.x line (0.1.0 to 0.3.5) was the iOS 26 base,
and 0.3.5 remains the release for projects pinned to Xcode 26.4.

## [1.3.1] — 2026-12-03 — docs-only: the evaluation setup at a glance

- **`docs/evals/README.md` opens with the whole setup in one checklist**, from
  the first task file to the map gating the app's calls, with a
  measure-and-record helper for evaluation tests. It adds the step the guide
  was missing: bundling `capability-map.json` into the app target, where
  `MeasuredCapabilities(contentsOf:)` loads it into
  `AIConfiguration.capabilities` (`VoltaSDKEvals` writes the file and never
  ships; `VoltaSDK` reads it). No code changes.

## [1.3.0] — 2026-11-04 — a choice of on-device guardrails

Additive release: the default behaviour doesn't change.

- **`OnDeviceGuardrails`.** `AIConfiguration.onDeviceGuardrails` and `OnDeviceProvider(guardrails:)` choose between Apple's default guardrails and `.permissiveContentTransformations`, the loosest mode Foundation Models offers (guardrails can't be switched off). Apple's default blocked 7 of 32 tries on legitimate chat questions, such as "Can I use Benzac on my face every day?" and "Explain how the Holocaust happened"; the permissive mode blocked none, with streaming and multi-turn calls working as before. The mode belongs to the provider, so a cached session can't carry it into a call that expects the other. Guided generation keeps the default guardrails, and Private Cloud Compute has no such setting.

## [1.2.0] — 2026-10-22 — structured output, the evaluation engine, iOS builds fixed

Additive release: no existing API changes. 1.0.0 through 1.1.1 did not
compile for iOS (the PCC entitlement check used the macOS-only `SecTask`);
1.2.0 is the first 1.x release that builds for an iPhone or the simulator.

- **PCC entitlement detection on iOS reads the code signature** (Oct 1): the signed entitlements are read out of the executable, in every signed build, App Store included; the embedded provisioning profile is only a fallback when the executable has no readable entitlements. Before, the profile was the only source on iOS: a build signed without the key while the profile granted it (a regenerated Xcode project) passed the check and trapped at the first call, and an App Store build, which carries no profile, resolved to "absent" unless the app said `.granted`.

- Graders: `expect-contains`, `expect-contains-any`, `expect-forbids` and the retention check match at word boundaries (a needle may end inside a word, never start inside one). Before, spaces were stripped and any substring counted, so a forbidden "pears" fired on "appears". Rows measured earlier under the looser rule may differ by a sample.

- **`ModelSelector` in two shapes; `AIConfiguration.enabledProviders`**
  (Sep 20): the picker now has a **multiple** mode
  (`selections: Binding<Set<ProviderIdentifier>>`) where the user switches
  providers on and off, because a fallback chain has more than one model in
  play most of the time and "on-device or PCC" misstated it. The set feeds
  the new `enabledProviders`: resolution, `canServe` and `preferred()` walk
  only the switched-on providers, in the chain's order; `providerStatuses`
  still lists every configured one, so a switched-off provider can be
  switched back. The original **single** mode (`selection:`) is unchanged
  and stays the developer's choice. Auto-select in multiple mode switches on
  every available gate-free provider (on-device and PCC), each through
  `onSelection`; switching off never asks the handler. Demo: multiple by
  default, a "One model at a time" developer switch.
  **Sep 22:** `providerStatuses` gains `honoringSelection: Bool = false`;
  `true` returns the chain a call would actually walk (switched-off providers
  left out, empty when nothing is on). The playground's "Chain:" preview uses
  it, so the line under the need picker now matches what answers instead of
  listing every configured provider. The demo's single mode hands the pick to
  `enabledProviders` as a set of one rather than re-leading the chain through
  `preference`, which had no case for a PCC or user-account pick.
- **Evaluation guide, Sep 22:** the adopter's flow now starts from the
  shipped examples, loads tasks with `Bundle(for:)`, keeps real-model tests
  behind an environment variable, and asks for one dataset per supported
  language; new sections on keeping a task's instructions the app's, on
  rules before the model, on context clauses, and "what a small model does
  with a prompt (measured)"; the registry table lists `mentions`;
  `scripts/evals-merge.py --min-availability` keeps a quota-spoiled row from
  overwriting a clean one.
- **Structured output (D21).** `respondStructured(to:instructions:history:
  schema:need:repair:)` and the typed `respond(to:…schema:as:)` on the
  orchestrator: a vendor-neutral `OutputSchema` (ordered object properties,
  enum/pattern strings, numbers, integers, booleans, bounded arrays, a named
  `anyOf`; `Codable`) goes in, a validated `JSONValue` comes out, with one
  repair turn on a violation (`RepairPolicy.once`, default; `.none` = the
  first answer or nothing) and a typed, fallback-recoverable
  `ProviderError.malformedStructuredOutput` when the provider cannot
  conform. Native modes on every built-in provider: guided generation on
  on-device and PCC (`DynamicGenerationSchema`), `response_format`
  json_schema (OpenAI), `output_config.format` (Claude),
  `responseJsonSchema` (Gemini); the front door forwards the schema to the
  executor; custom providers get the prompted fallback for free via the new
  optional `ModelProvider` capability (`supportsNativeStructuredOutput`,
  `respondStructured`). Patterns and array bounds are enforced by the SDK
  validator after the call (Apple's dynamic schemas reject a pattern guide
  at generation time). `MockProvider` gains scripted `structuredAnswers`.
- **`expect-contains-any` grader** (Sep 20): a sample's `expect.containsAny`
  maps a path to candidates, one of which must appear, for an answer that may
  pick any of several right things (one of the foods just named).
- **`expect-forbids` grader** (Sep 19): the per-sample complement of
  `expect.contains`. A sample's `expect.forbids` maps a path to elements
  that must not appear there (same normalization as `contains`), for
  datasets where the thing to leave out changes from sample to sample.
- **Evaluation engine: the chain's own suites and cloud pacing.**
  `TaskEvaluation(handoff:)` / `VOLTA_EVAL_HANDOFF_TO` reproduce a
  mid-conversation provider switch (later turns on another provider, the
  app-owned history carried across); five long-context example tasks
  (2k–16k characters); rate-limited turns are retried after the provider's
  `retryAfter` (`rateLimitRetries`, default 4) so a free-tier key still
  yields a full row; a hosted bundle without a task folder of its own
  measures the shipped examples. Any grader takes `whenPrompt`, a regex on
  the typed input: the rule applies only where the input makes it
  answerable (a recipe page without amounts cannot yield amount-like
  quantities; the first PCC rows were penalised for leaving them empty).
  A `mentions` grader checks that the text at one path names an element
  of an array at another (the note names one of the suggested additions),
  the first rule about whether a reply says anything useful.
- **Evaluation engine (D20), as a library.** The new `VoltaSDKEvals`
  product is added to an app's test target: `EvalTask` (JSON or Swift),
  `TaskEvaluation(task:provider:mode:)` conforming to Apple's `Evaluation`,
  `EvaluationResult.passRate` / `failureReasons`, `CapabilityMap`. It runs a generic
  triple — task = schema + dataset + graders, as a JSON file — through one
  tier at a time (on-device, PCC, cloud per vendor) in three modes (raw,
  structured, structured+repair) under Apple's Evaluations framework, and
  writes a capability map (`docs/evals/results/capability-map.{json,md}`:
  task × tier × mode → pass rate, per-grader rates, failure rationales,
  latency). Twelve generic graders, multi-turn carry templates, a model
  judge on `ModelJudgeEvaluator` driven by `CloudAccountLanguageModel` with
  Cohen's-kappa agreement against human ratings, two generic example tasks,
  28 mock-backed tests. Hosted test bundles in both demo apps
  (`macOSDemoEvals` for the entitled PCC process, `iOSDemoEvals` for a real
  iPhone) compile the same engine sources; `scripts/evals-merge.py` folds a
  device run into the map. First measured results (a client's Italian
  meal-assistant tasks on the Mac's on-device model): structured output
  takes schema validity from 0% to 100% and two-turn item retention from
  unmeasurable to 100%; the remaining failures are content, not shape.
- **The two suites the chain owed itself.** A mid-conversation handoff in
  the engine (`TaskEvaluation(…, handoff:)`, sweep variable
  `VOLTA_EVAL_HANDOFF_TO`): later turns go to another provider with the
  history carried across, measuring parity on fallback (Q12/Q13). Five
  long-context example tasks (`example.long-context-2k` … `-16k`) that hide
  one recipe among others, measuring where a tier stops finding it and
  where its window closes (the D7-amendment belief). The multi-turn example
  grew to eight samples.
- **The capability map gates the chain at runtime (D22).**
  `AIConfiguration.capabilities` takes the evaluation engine's
  `capability-map.json` (`MeasuredCapabilities`), and every entry point
  gains `task: TaskRequirement?`: a provider that measured below the task's
  floor for that mode is skipped for the call and logged; unmeasured
  providers and thin evidence never skip anything; `canServe` answers
  whether a feature can exist on the device's chain. `ProviderIdentifier`
  is now `Codable`; map rows carry the provider identifier.
- **Task format, made authorable.** `docs/evals/TASK-FORMAT.md` is the
  complete reference for task files (fields, schema form, every grader
  with its parameters, carry grammar, expectations, loader errors,
  checklist) and `docs/evals/task.schema.json` validates one. In Swift,
  typed grader constructors (`.jsonOnly()`, `.required(paths:)`,
  `.language(path:)`, `.retention(keepItems:…)`, …) replace stringly
  `GraderSpec(kind:params:)`; `EvalTask.validate()` reports problems as
  `path: reason`, and `EvalTask.load(from:)` throws
  `EvalEngineError.invalidTask` with those lines instead of a
  `DecodingError`.
- **Fixed: the package did not compile for a physical iPhone** since the
  PCC provider shipped — its entitlement self-check used `SecTask`, which is
  macOS-only. On iOS the check reads the entitlements signed into the
  executable, with the embedded provisioning profile as a fallback (see the
  PCC entry at the top of this release). The new
  `AIConfiguration.privateCloudComputeEntitlement` (`.detect` default,
  `.granted`, `.absent`) lets an app state it instead.
  `PrivateCloudComputeProvider.hasRequiredEntitlement()` is now public.
- **Fixed: on-device rate limiting surfaced as a terminal generation
  error.** On iOS 27 the system model throws the framework-wide
  `LanguageModelError` (observed live: `rateLimited` on every call of a
  hosted test run while the iPhone was locked); `OnDeviceProvider` now maps
  that family through the shared mapper, so the chain falls back and the
  evaluations report it as unavailability rather than model failure.
- **Demo projects.** `Examples/patch-local-package.py` re-applies the
  modern local-package reference after `xcodegen generate` (both projects
  are now in that form); the iOS project gained it in the process.
- **Evaluations harness (D20, first contact).** The mock-backed smoke
  evaluation that proved the framework links and runs in a plain SPM test
  target.
## [1.1.1] — 2026-10-18 — docs-only: MIT license

- **The package now carries a license: MIT** (`LICENSE` at the root, plus a
  License section in the README). Requested by an adopter; nothing else
  changes. Adopters resolving `from: "1.0.0"` pick this up automatically.

## [1.1.0] — 2026-09-14 — installs from iOS 18

> The package floor drops from iOS 26 / macOS 26 to **iOS 18 / macOS 15**
> (D19), so VoltaSDK can be added to apps that still support older systems.
> Every capability is `@available`-gated to the OS that provides it; nothing
> changes for apps already deploying to 26+.

- **The cloud tier works in full from iOS 18.** The fallback chain with the
  developer key, per-call needs, token streaming, privacy disclosure, and
  the SwiftUI components (`ModelSelector`, `AIPlaygroundView`,
  `ProviderStatusList`) have no Apple-AI dependency and now carry no
  availability locks. On-device joins at 26, PCC and the front door at 27,
  exactly as before.
- **User accounts work from iOS 18 (D19).** Below iOS 27, a user-supplied
  key drives the vendor REST client directly (new internal
  `UserAccountRESTProvider`, same transport, streaming, and error mapping as
  the developer key); on iOS 27 the account switches to the `LanguageModel`
  front door as before. The configuration (`AIConfiguration.userAccounts`)
  is identical on every OS.
- **`VoltaSDKAuth` is usable standalone from iOS 18.** It never depended on
  FoundationModels; with the floor lowered it works as a general OAuth2 +
  PKCE client (sign-in window, Keychain, silent refresh) in apps that use no
  AI at all.
- iOS 18 is the hard minimum: the core uses `Synchronization.Mutex`,
  introduced there.

## [1.0.0] — 2026-09-12 — the iOS 27 extension

> The complete feature set. Requires **Xcode 27** (iOS 27 SDK) to build;
> `@available(iOS 27, *)` keeps the deployment target at iOS 26, so adopters on
> Xcode 26.4 keep using `0.3.5`. Validated against the iOS/macOS 27 beta
> toolchain (27A5237l); a GA re-verify pass follows as a patch if anything
> shifted.

- **README brought current with the iOS 27 line.** Streaming, per-need
  resolution, the Dynamic Profiles bridge, the `.log` disclosure default,
  warm-session reuse, and the cross-vendor OAuth verdict (a user account
  means the user's API key) now appear in the public README; test counts and
  contributor notes refreshed.
- **Per-need chains (D7): `ModelNeed`.** Every entry point
  (`respond`/`respondDetailed`/`streamResponse`/`streamDetailed`/
  `resolveProvider`/`preferred`) gains a per-call `need:` hint —
  `.lightweight` (on-device → PCC → external), `.reasoning` (PCC → external
  → on-device), `.largeContext` (PCC → external with larger known windows
  first, on-device LAST — long-context work shouldn't lean on the small
  on-device model; the D13 pre-flight still skips any window the measured
  call exceeds). A need reorders the chain for one call, never replaces
  it; ties keep the configured order; `ModelPreference` stays at 4 cases.
  The D1 flagship is now real syntax:
  `.model(orchestrator.preferred(.reasoning))`. `providerStatuses` gains a
  `for need:` parameter — the chain in the order that need would walk it —
  and the playground shows that preview live under its need picker
  (unavailable providers in parentheses).
- **Privacy downgrades are logged by default (D18).** New
  `PrivacyDisclosure.log` case — downgrades are recorded to the unified log
  (subsystem "VoltaSDK", category "privacy") — and it replaces `.silent` as
  the default: a privacy-first SDK should never make cloud fallbacks
  invisible by default. `.silent` remains as an explicit opt-in. Behavior
  change within 0.x.
- **Warm-session reuse (D17).** The session-backed providers (on-device,
  PCC, wrapped `LanguageModel`s) now keep their last session warm: when the
  next call continues exactly the same conversation (same instructions, same
  app-supplied history including the last exchange), the session is reused
  and only the new prompt is processed — matching the time-to-first-token of
  a natively held Apple session, where before every turn re-processed the
  whole prefix. Any divergence (trimmed/edited history, new conversation)
  rebuilds as before — D12's app-owned-history semantics are unchanged, the
  cache verifies continuation rather than assuming it. Errored or empty
  turns never re-enter the cache; concurrent calls never share a session.
  REST providers are unaffected (HTTP chat APIs re-send history for every
  client, Apple's included).
- **One chat, two drivers: the playground demos both consumption modes.**
  `AIPlaygroundView` gains an optional app-supplied **`PlaygroundEngine`**
  (label + footnote + a `streamDetailed`-shaped stream closure): when
  present, a driver picker appears and the SAME conversation continues
  across drivers — the history is app-owned (D12), so it replays into
  either engine. The demo supplies `ProfileEngine` (iOS 27): a native
  `LanguageModelSession.Profile` declared entirely in Apple's API whose
  `.model(...)` is `orchestrator.preferred()`, re-resolved per turn (D7),
  with the history replayed through `LanguageModelSession(profile:history:)`.
  To make that replay possible for any adopter,
  **`FoundationModelsTranscript.entries(instructions:history:)` is now
  public** — the `[ChatTurn]` → `[Transcript.Entry]` glue between the two
  modes. Documents two Swift 6 findings: `preferred()` is async vs.
  synchronous profile modifiers (resolve-then-declare), and the session's
  `sending profile:` parameter rejects profiles declared in `@MainActor`
  context (isolation inheritance — built in a `nonisolated` helper).
- **Dynamic Profiles bridge (D1): `preferred()`.** New
  `AIOrchestrator.preferred() -> any LanguageModel` (iOS 27): resolves the
  chain exactly like `resolveProvider()` (availability + `.denyDowngrade`)
  and returns the winning provider's **native Apple `LanguageModel`** — ready
  for `.model(orchestrator.preferred())` in a `DynamicProfile` or
  `LanguageModelSession(model:)`. Backed by the new public
  `LanguageModelConvertible` capability, adopted by all five built-ins:
  on-device → `SystemLanguageModel.default`, PCC → its entitled model
  (nil-gated so an unentitled process is skipped, never trapped), wrapped
  user-account/custom models → themselves, developer-key OpenAI/Claude/Gemini
  → a `CloudAccountLanguageModel` over the same REST client. Custom providers
  can adopt the protocol to join; non-convertible ones are skipped. A
  per-need overload (`preferred(_ need:)`) lands with the per-need chains.
- **Streaming (D16).** New `streamResponse` / `streamDetailed` on
  `AIOrchestrator`: the answer as ordered text deltas through the same
  resolution-and-fallback chain as `respond`, with a `.began` provenance event
  before the first fragment. Fallback rule: automatic fallback applies only
  until the first fragment reaches the caller — visible text is never
  retracted; after it, failures surface. `ModelProvider` gains an optional
  `streamResponse` capability (default: the buffered answer as one fragment,
  so existing custom providers keep working); all five built-ins stream
  natively — OpenAI/Anthropic/Gemini over SSE (Gemini on the Developer API
  transport; the Code Assist OAuth envelope stays buffered), on-device/PCC/
  wrapped `LanguageModel`s via the session's native stream (cumulative
  snapshots → deltas). On iOS 27 the `CloudAccountLanguageModel` executor now
  forwards real deltas into the generation channel (closing the
  single-fragment gap from session 339), and `AIPlaygroundView` renders
  fragments as they arrive. New public type `AIStreamEvent`; `MockProvider`
  gains `streamFragments`/`streamFailure` for testing streamed chains.
  **Validated live** (`macOSDemo`, macOS 27 on an M2 host): PCC streams
  (native session path), and a user-connected Gemini account streams through
  the full iOS 27 front door — SSE deltas surviving the executor → generation
  channel → session round-trip.
- **Google's new `AQ.` Auth keys supported (D15).** Mid-2026, Google began
  issuing Gemini API keys in a new `AQ.…` "Auth key" format (AI Studio now
  issues only these; `AIza` "Standard" keys are being phased out). Detection
  maps `AQ.` to Gemini, and `GeminiProvider` treats both formats as API keys
  on the Developer API transport (the documented `x-goog-api-key` path, which
  is also the SSE streaming path). Migration safety net: an `AQ.` key the
  Developer API rejects with an auth error falls back to the Code Assist
  transport as a Bearer credential (observed accepted live) — before the
  first fragment only, per D16.
- **Fix: the developer key is trimmed before detection and use.** A pasted
  key with a stray space/newline made `CloudVendor.detect` read a valid
  Gemini key as "unknown format" (falling back to OpenAI) and would have
  broken the auth header. `detect(fromKey:)` and `buildCloudProvider` now
  trim whitespace/newlines (observed live; regression-tested).
- **Private Cloud Compute provider (D6).** New `PrivateCloudComputeProvider`
  wraps `PrivateCloudComputeLanguageModel` behind the existing `ModelProvider`
  surface: Apple's free "powered" tier — no key, no account, a per-user daily
  quota — at privacy level `.appleCloud` (between on-device and the developer
  key). `availability()` reads the quota **proactively** (`quotaUsage`) and
  pre-skips an exhausted PCC; a quota that runs out mid-call surfaces as the
  recoverable `.rateLimited(retryAfter:)` (from the quota's `resetDate`), so the
  chain steps down automatically. Enabled by default via
  `AIConfiguration.enablePrivateCloudCompute`; joins the `.preferOnDevice` /
  `.preferDeveloperKey` chains, never the strict `…Only` modes. Wired into
  `buildProviders` at a single type-level `@available` gate (D14). New
  `ProviderIdentifier.privateCloudCompute`. **Validated end-to-end on an M2
  Mac (macOS 27): with the entitlement assigned, PCC answers live at privacy
  level `appleCloud`.**
- **Entitlement safety.** Calling PCC without the
  `com.apple.developer.private-cloud-compute` entitlement is a *fatal trap* in
  the framework (not a catchable error), and `availability` does not reflect a
  missing entitlement. Since PCC is default-on, `availability()` now verifies
  the running binary carries the entitlement (`SecTask` self-check) and reports
  `.unavailable` when it does not — a missing entitlement degrades to a graceful
  fallback instead of crashing the app. Confirmed against macOS 27 beta.
- **Entitlement safety, part 2 — gate at construction.** Observed live: in a
  long-running unentitled app, merely *instantiating*
  `PrivateCloudComputeLanguageModel` starts background status machinery that
  eventually traps on a background thread (`EXC_BREAKPOINT`) — beyond the reach
  of any call-site guard. The provider now runs the `SecTask` check at `init`
  and never creates the model in an unentitled process (the entitlement is
  signature-baked, so an init-time decision is sound). Fixes a crash where a
  default-on PCC took down an unentitled app minutes into a session.
- **Internal:** transcript construction shared between the on-device and PCC
  providers in a new `FoundationModelsTranscript` helper (no behaviour change
  for on-device).
- The high-priority iOS 27 open questions are now answered directly from the
  iOS 27 SDK and documented in `docs/iOS27-Design.md` §8.
- **User-account cloud providers via the `LanguageModel` front door (iOS 27).**
  The user's own OpenAI/Claude/Gemini account can join the fallback chain through
  Apple's public `LanguageModel` protocol (WWDC session 339).
  `CloudAccountLanguageModel` conforms via a `LanguageModelExecutor` that
  decomposes the framework `Transcript` into VoltaSDK's `(instructions, history,
  prompt)` shape and reuses the existing REST client (honouring per-call
  `generationOptions`; mapping to built-in `LanguageModelError` where faithful).
  `LanguageModelProvider` wraps any `LanguageModel` into the chain (via a
  `LanguageModelSession`). New `AIConfiguration.userAccounts`/`UserAccount`,
  `ProviderIdentifier.userAccount(_:)`, a "Your accounts" section in the demo,
  and a friendly picker label. The credential is a **per-call token provider**
  (static key, Keychain, or OAuth token) living on the model, off the hashable
  executor config (session 339). *Foundation: the OAuth flow itself isn't wired;
  no streaming/reasoning-level.* **Validated live (August 2026, beta
  27A5237l): a user-connected Gemini account (API key) answered in the demo
  through the full path — chain → `LanguageModelProvider` →
  `LanguageModelSession` → the `CloudAccountLanguageModel` executor →
  transcript decomposition → REST → response reassembled in the chat.*
- **Managed OAuth for user accounts — new `VoltaSDKAuth` module.** Automates the
  whole runtime sign-in so the developer's side is "register your app once →
  paste a client ID → enable": `OAuthAccount` runs `ASWebAuthenticationSession`
  + PKCE (RFC 7636), exchanges the code, stores the token in the Keychain, and
  refreshes it silently; `OAuthConfiguration` carries the endpoints/client ID
  the developer registered with the provider; `UserAccount(oauth:)` bridges it
  into the chain (the executor's token-provider seam). Kept out of the headless
  core because it uses AuthenticationServices/Keychain. *The one irreducible
  step is the developer's: each app must be its own registered OAuth client
  (client ID + redirect) — a shared/SDK-wide client is against provider terms.*
  **Validated live against Google** (real client, real sign-in, token issued,
  stored, refreshed) and hardened from what live testing surfaced: the session
  completion is built `nonisolated` — `ASWebAuthenticationSession` invokes it
  on a background XPC queue, and a main-actor-inherited closure traps at entry
  under Swift 6's dynamic isolation checking (`EXC_BREAKPOINT` before any of
  our code runs); continuation resumption is one-shot;
  `OAuthConfiguration.additionalAuthorizationParameters` carries provider
  quirks (Google: `access_type=offline` or no refresh token is ever issued,
  `prompt=consent` to re-show granular consent); and granted scopes from the
  token response are validated at sign-in — under-granting (granular consent,
  stripped scopes) throws `scopesNotGranted(missing:granted:)` at the door
  instead of failing later at the first API call.
- **Demo connect flow is key-only; sign-in removed.** Verified across all three
  vendors (2026 policy): none permits subscription-backed generation on a
  personal sign-in for third-party apps — Google deprecated the per-user-quota
  scope and bans proxying its CLI client; Anthropic's terms restrict Claude
  Free/Pro/Max OAuth tokens to its own products (its sanctioned alternative is
  Agent SDK credits — i.e. *their* SDK); OpenAI's "Sign in with ChatGPT" shares
  identity, not plan-backed inference. The demo's connect sheet therefore
  offers only the user's own API key; the vendor's official package is the
  sanctioned sign-in route and joins the chain via `customModels`.
  `VoltaSDKAuth` remains in the package as validated, general-purpose OAuth
  machinery (for providers/deployments where per-app clients are permitted);
  the demo no longer depends on it.
- **Demo hook for vendor packages — and a beta-skew lesson.** `DemoRootView`
  gained a gated `init(vendorPackageName:makeVendorModels:)` plus an "Official
  vendor package" section (enable + developer API key → `customModels`), so a
  host app supplies the vendor model and the shared UI does the rest.
  `macOSDemo` (deployment now macOS 27; iOSDemo unchanged at 26) wires
  Anthropic's `ClaudeForFoundationModels` behind `#if canImport` — **with the
  SPM dependency currently parked**: the package tracks the latest Xcode 27
  beta SDK and version skew broke the build in *both* directions (0.1.4
  targets beta 3; it failed against the June beta on `SamplingMode` shapes and
  against beta 27A5237l on `Transcript.CustomSegment`). Re-attach when
  Anthropic ships a matching release — the demo section lights up by itself.
- **Vendor packages plug in: `AIConfiguration.customModels` (iOS 27).** The
  official vendor route Apple announced — Google ships Gemini for the
  Foundation Models framework via its Firebase SDK, Anthropic publishes a
  Claude package — lands in the chain through a new public plug-in point: any
  conformance to Apple's `LanguageModel` protocol, wrapped as
  `CustomLanguageModel(model, identifier:, privacyLevel:)`, becomes one more
  provider (statuses, picker, provenance, privacy disclosure included), no
  VoltaSDK release needed per vendor. Custom models trail the built-in
  providers in the prefer chains and are never auto-selected. (Implementation:
  the internal `LanguageModelProvider` wrapper is now existential-based, and
  the config stores entries type-erased so the iOS-27-only type stays behind an
  availability-gated accessor.)
- **Gemini: credential-aware dual transport.** A Google API key (`AIza…`)
  speaks the Developer API (`generativelanguage`, `x-goog-api-key` header) as
  before. An OAuth user token turned out to need a *different transport*, not
  just a different header: `generativelanguage` rejects user tokens for
  generation regardless of granted scopes (observed live), so `GeminiProvider`
  routes OAuth credentials to the Code Assist endpoint
  (`cloudcode-pa.googleapis.com` — the one behind Google's own Gemini CLI
  sign-in), including its `loadCodeAssist`/`onboardUser` handshake and
  `{model, project, request}` envelope. 401/403 responses surface Google's own
  message verbatim. **Provider-policy finding:** that endpoint is a private
  API, visible/enable-able only to Google's own client projects — with a
  third-party OAuth client, personal-account Gemini *generation* stays gated
  (a valid, correctly-scoped token is not enough). User-account Gemini
  generation is served by the user's API key instead; the OAuth transport is
  in place for contexts where the API is available to the client's project.
- **`ModelSelector` now auto-selects PCC (VoltaSDKUI).** The gate-free
  auto-select candidate was hardcoded to on-device, so with on-device disabled
  the selector picked nothing even when Private Cloud Compute was available.
  Generalized to the best available **gate-free** provider in chain order
  (`isGateFree` = on-device or PCC); gated providers stay non-preselected, and
  with none available the row shows "Choose a model". Added a default label for
  PCC. The demo's `onSelection` treats PCC as free (no paywall).
- **PCC access documented (Q14).** The entitlement is developer-side
  (`com.apple.developer.private-cloud-compute`), requested from Apple
  (App Store Small Business Program, < 2M downloads); adopting VoltaSDK without
  PCC requires nothing. See the README's Private Cloud Compute section.
- **Demo apps restructured — one signed Xcode app per platform.** Removed the
  unsigned `swift run VoltaSDKDemo` executable (a `swift run` binary can't carry
  the PCC entitlement) and added **`Examples/macOSDemo`**, the signed macOS
  counterpart to `Examples/iOSDemo`, running the same shared `VoltaSDKDemoUI`
  chat UI. Both demos treat PCC as **opt-in**: they build for everyone with PCC
  unavailable, and you enable live PCC by adding the capability with your own
  entitled team. (The transitional `Examples/macOSPCCTest` was folded into
  `macOSDemo`.) The shared developer pane gained a **Private Cloud Compute
  toggle** (`AIConfiguration.enablePrivateCloudCompute`) alongside the on-device
  toggle. `VoltaSDKDemoUI` library is otherwise unchanged.

## [0.3.5] — 2026-06-13

- Documentation only, no code changes: the SPM installation snippet now uses
  the real public repository URL.

## [0.3.4] — 2026-06-13

- Documentation only, no code changes: the public README no longer
  describes the unimplemented iOS 27 extension (multi-provider, PCC,
  Dynamic Profiles, OAuth user-account flows) — there is no iOS 27 code
  yet, so the forward-looking references were noise for adopters. The
  internal design docs (`docs/iOS27-Design.md`,
  `docs/iOS27-OpenQuestions.md`) keep the full design and remain linked
  from the README's contributors section.

## [0.3.3] — 2026-06-13

- Documentation only, no code changes: the build requirement is now stated
  precisely. **Building requires Xcode 26.4+** — the token-counting API the
  26.4 tier references is declared only in the 26.4 SDK, and the
  `#available` gate is a runtime check, so older toolchains (e.g. a CI
  runner pinned to Xcode 26.0.x) fail to compile the package. Running still
  requires only iOS/macOS 26.0. The CI symptom and the reason this is not
  worked around with compile-time conditionals (it would silently strip the
  token-aware tier) are documented in the implementation doc's
  troubleshooting notes.

## [0.3.2] — 2026-06-13

- **`ModelSelector` no longer lets a configuration look like a user
  activation (gate invariant):** nothing is ever committed without passing
  through `onSelection`, including the initial state. With a nil
  `selection` binding the selector auto-selects the on-device model iff
  available — the only gate-free provider — running even that through the
  handler; cloud providers are **never preselected**. Fixes the state where
  a developer-key-first configuration appeared "already active" without the
  entitlement gate ever firing. A non-nil initial binding (persisted user
  choice) is never overridden.
- Demo: the chat is disabled until a model is committed, demonstrating the
  `selection == nil` ("no model committed") contract that keeps gated
  providers from answering before activation.

## [0.3.1] — 2026-06-12

- Documentation text adjustments only; no code changes.

## [0.3.0] — 2026-06-12

- **`ModelSelector` redesigned as a collapsed disclosure:** resting state is
  a single row with the active choice; tapping expands the options. Scales
  to the longer iOS 27 provider list.
- **Selection is now a three-way response** (`ModelSelectionResponse`):
  `.activate`, `.deny(message:)`, or `.deferred` — the app takes over with
  its own view (paywall, settings, future OAuth page) and commits later by
  setting the `selection` binding. Replaces the boolean `activation:` hook.
- Default labels no longer claim "included with your subscription" — the
  component makes no business assumptions; brand rows via `labels:`.
- Demo: the developer-model field now appears as a consequence of entering
  a key (scoped to the detected vendor, with that vendor's catalog link);
  the cloud-model selection demonstrates the `.deferred` path with a
  paywall sheet that commits externally.
- Migration from 0.2.0: replace `activation: { … true/false }` with
  `onSelection: { … .activate / .deny() }`; `showsActiveBadge` was removed
  (the collapsed row itself is the confirmation).

## [0.2.0] — 2026-06-12

- **Multi-vendor developer key (D15):** the `developerKey` slot now accepts
  OpenAI, Anthropic (Claude), or Google (Gemini) keys. The vendor is
  auto-detected from the key format (`sk-ant-…`/`AIza…`/`sk-…`), overridable
  via `developerKeyVendor`. New `AnthropicProvider` and `GeminiProvider`
  with the same typed errors, history mapping (D12), and token awareness
  (D13) as the OpenAI provider.
- `developerKeyModel` is now optional (`nil` = the vendor's default model)
  and no longer pre-filled in the demo: the model name belongs to the key's
  vendor. `CloudVendor.modelDocumentationURL` links to each vendor's model
  catalog; the demo surfaces detection and the links.
- Demo: keyboard now dismisses interactively by scrolling everywhere.
- Migration from 0.1.0: if you set `developerKeyModel`, the type changed
  from `String` to `String?` — existing assignments keep compiling; only
  reads need unwrapping.

## [0.1.0] — 2026-06-12

Initial development release: the full iOS 26 / macOS 26 base, Swift 6.2.
(Consolidates the earlier internal iterations, including the rename from the
AIProviderKit working title to **VoltaSDK** — *Versatile Orchestration Layer
for Tiered AI* — and the full English translation.)

### Core (`VoltaSDK`)
- `AIOrchestrator`: runtime fallback chain across providers, with typed
  errors (`ProviderError`) and the recoverable/terminal distinction.
- Bundled providers: `OnDeviceProvider` (Foundation Models, Apple
  Intelligence) and `OpenAIProvider` (developer key, Chat Completions).
- Privacy-downgrade disclosure (`PrivacyDisclosure`):
  `.silent` / `.notify` / `.askOnPrivacyChange` / `.denyDowngrade` (D10).
- Transcript-transparent multi-turn conversations (D12): the core is
  stateless, the app passes the history (`history: [ChatTurn]`) on every
  call; fallback works mid-conversation.
- Token awareness (D13): automatic context-window pre-flight (exact
  on-device counting from iOS/macOS 26.4, honest estimates for cloud
  providers) and `contextUsage(instructions:history:)` to decide when to
  trim the history.
- Resolution primitive `resolveProvider()` (D9) and response provenance
  (`respondDetailed` → provider + privacy level).
- Public `MockProvider` for testing integrations without network or device.

### Optional UI (`VoltaSDKUI`)
- `ModelSelector`: drop-in **user-side** model picker with an "active"
  confirmation badge and a developer `activation` gate (paywall /
  entitlement checks today; OAuth flows for iOS 27 user-account providers
  through the same hook). Customizable labels, flags, and a public row.
- `PrivacyLevelBadge`, `ProviderStatusRow`/`ProviderStatusList`,
  `AIPlaygroundView` (conversational, with a context-pressure indicator).

### Demos
- macOS (`swift run VoltaSDKDemo`) and iPhone/iPad
  (`Examples/iOSDemo/iOSDemo.xcodeproj`), sharing one adaptive UI split into
  a Developer side (configuration) and a User side (chat + `ModelSelector`).

### Verification
- 34 tests in 7 suites; builds verified on macOS 26.5, the iOS 26.5
  simulator, and a physical iPhone (signing).
