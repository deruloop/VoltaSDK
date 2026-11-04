//
//  OnDeviceProvider.swift
//  VoltaSDK
//
//  Wraps Apple Intelligence's on-device model (Foundation Models, iOS 26).
//  No network, no key, maximum privacy.
//

import Foundation
import FoundationModels

/// Which of Apple's guardrails the on-device model runs under.
public enum OnDeviceGuardrails: Sendable, Equatable {
    /// Apple's default guardrails.
    case `default`
    /// Apple's permissive mode, meant for turning text into other text. It is
    /// the loosest the framework offers: guardrails can't be switched off.
    /// The default mode blocks some legitimate questions (measured on open
    /// chat: 7 of 32 tries, such as "Explain how the Holocaust happened" and
    /// "What is safe sex?"; none in this mode). Plain text only: guided
    /// generation keeps the default guardrails. Private Cloud Compute has no
    /// such setting.
    case permissiveContentTransformations
}

@available(iOS 26.0, macOS 26.0, *)
public struct OnDeviceProvider: ModelProvider {

    public let identifier = ProviderIdentifier.onDevice
    public let privacyLevel = PrivacyLevel.onDevice

    /// Warm-session reuse (D17): copies of this provider value share the one
    /// cache, so consecutive turns of the same conversation skip re-processing
    /// the whole prefix.
    private let sessionCache = SessionCache()

    /// Fixed for the provider's life, so a cached session can never carry
    /// one mode's guardrails into a call that expects the other's.
    public let guardrails: OnDeviceGuardrails

    public init(guardrails: OnDeviceGuardrails = .default) {
        self.guardrails = guardrails
    }

    private var model: SystemLanguageModel {
        switch guardrails {
        case .default: .default
        case .permissiveContentTransformations: SystemLanguageModel(guardrails: .permissiveContentTransformations)
        }
    }

    public func availability() async -> ProviderAvailability {
        switch SystemLanguageModel.default.availability {
        case .available:
            return .available
        case .unavailable(let reason):
            return .unavailable(reason: Self.describe(reason))
        @unknown default:
            return .unavailable(reason: "Unknown unavailability reason")
        }
    }

    public func respond(
        to prompt: String,
        instructions: String?,
        history: [ChatTurn]
    ) async throws -> String {
        // Warm-session reuse (D17): when the call continues exactly the
        // conversation the cached session absorbed, only the new prompt is
        // processed. Otherwise the session is rebuilt from the app-supplied
        // history (stateless semantics, D12 — the cache verifies, never
        // assumes).
        let session = sessionCache.checkOut(instructions: instructions, history: history)
            ?? Self.makeSession(model: model, instructions: instructions, history: history)

        do {
            let response = try await session.respond(to: prompt)
            sessionCache.checkIn(
                session,
                instructions: instructions,
                history: history + [.user(prompt), .assistant(response.content)]
            )
            return response.content
        } catch let error as LanguageModelSession.GenerationError {
            throw Self.map(error)
        } catch is CancellationError {
            throw ProviderError.cancelled
        } catch {
            throw Self.mapOther(error)
        }
    }

    // MARK: Structured output (D21) — guided generation

    /// Constrained decoding: the schema becomes a `GenerationSchema` and the
    /// session generates a value that is well-formed by construction. The
    /// orchestrator still validates the SDK-side constraints (patterns,
    /// array bounds) and content the schema cannot express.
    public var supportsNativeStructuredOutput: Bool { true }

    public func respondStructured(
        to prompt: String,
        instructions: String?,
        history: [ChatTurn],
        schema: OutputSchema
    ) async throws -> String {
        let session = sessionCache.checkOut(instructions: instructions, history: history)
            ?? Self.makeSession(model: model, instructions: instructions, history: history)
        do {
            let json = try await GuidedGeneration.respond(session: session, prompt: prompt, schema: schema)
            sessionCache.checkIn(
                session,
                instructions: instructions,
                history: history + [.user(prompt), .assistant(json)]
            )
            return json
        } catch let error as LanguageModelSession.GenerationError {
            throw Self.map(error)
        } catch is CancellationError {
            throw ProviderError.cancelled
        } catch {
            throw Self.mapOther(error)
        }
    }

    // MARK: Streaming (D16)

    /// Native token streaming via the session's `streamResponse`, with the
    /// framework's cumulative snapshots converted to deltas (shared helper).
    public func streamResponse(
        to prompt: String,
        instructions: String?,
        history: [ChatTurn]
    ) -> AsyncThrowingStream<String, Error> {
        SessionStreaming.stream(
            prompt: prompt,
            instructions: instructions,
            history: history,
            cache: sessionCache,
            makeSession: { [model] in Self.makeSession(model: model, instructions: instructions, history: history) },
            mapError: { error in
                if let generation = error as? LanguageModelSession.GenerationError {
                    return Self.map(generation)
                }
                if error is CancellationError { return ProviderError.cancelled }
                return Self.mapOther(error)
            }
        )
    }

    // MARK: Token awareness (D13)

    /// Context window of the on-device model. The property is back-deployed:
    /// available across all of 26.x.
    public var contextSize: Int? {
        SystemLanguageModel.default.contextSize
    }

    /// EXACT count via the SDK from iOS/macOS 26.4; `nil` on 26.0–26.3
    /// (the base tier stays reactive-only: error after the call).
    public func tokenCount(
        prompt: String,
        instructions: String?,
        history: [ChatTurn]
    ) async -> Int? {
        guard #available(iOS 26.4, macOS 26.4, *) else { return nil }
        var entries = FoundationModelsTranscript.entries(instructions: instructions, history: history)
        if !prompt.isEmpty {
            entries.append(.prompt(Transcript.Prompt(
                segments: [.text(Transcript.TextSegment(content: prompt))]
            )))
        }
        return try? await SystemLanguageModel.default.tokenCount(for: entries)
    }

    // MARK: Session/transcript construction

    /// Builds the session for a single call. Without history it uses the
    /// simple initializers; with history it rebuilds a native `Transcript`,
    /// so the model sees the conversation exactly as if it were its own.
    private static func makeSession(
        model: SystemLanguageModel,
        instructions: String?,
        history: [ChatTurn]
    ) -> LanguageModelSession {
        guard !history.isEmpty else {
            if let instructions, !instructions.isEmpty {
                return LanguageModelSession(model: model, instructions: instructions)
            }
            return LanguageModelSession(model: model)
        }
        let entries = FoundationModelsTranscript.entries(instructions: instructions, history: history)
        return LanguageModelSession(model: model, transcript: Transcript(entries: entries))
    }

    /// Maps generation errors onto ProviderError, separating the cases the
    /// fallback can recover from (context window, language, rate limit) from
    /// the terminal ones (guardrail: we do not auto-forward content the
    /// system blocked to an external provider).
    private static func map(_ error: LanguageModelSession.GenerationError) -> ProviderError {
        switch error {
        case .exceededContextWindowSize:
            return .contextWindowExceeded
        case .guardrailViolation:
            return .guardrailViolation(error.localizedDescription)
        case .unsupportedLanguageOrLocale:
            return .unsupportedLanguage
        case .rateLimited:
            // On-device rate limit (e.g. app in background): falling back
            // to a cloud provider is legitimate.
            return .rateLimited(retryAfter: nil)
        default:
            return .generation(String(describing: error))
        }
    }

    /// Errors outside `GenerationError`. On iOS 27 the system model can also
    /// throw the framework-wide `LanguageModelError` — observed live on an
    /// iPhone 15 Pro Max (Sep 2026): a hosted test run with the screen
    /// locked got `rateLimited` ("Request has been rate limited … background
    /// request") on every call after the first. Without this mapping that
    /// surfaced as a terminal `.generation(...)`, so the chain could neither
    /// fall back nor report it as unavailability.
    private static func mapOther(_ error: any Error) -> ProviderError {
        if #available(iOS 27.0, macOS 27.0, *), let framework = error as? LanguageModelError {
            return ProviderError(framework)
        }
        return .generation(String(describing: error))
    }

    private static func describe(
        _ reason: SystemLanguageModel.Availability.UnavailableReason
    ) -> String {
        switch reason {
        case .deviceNotEligible:
            return "This device does not support Apple Intelligence"
        case .appleIntelligenceNotEnabled:
            return "Apple Intelligence is not enabled in Settings"
        case .modelNotReady:
            return "The model is still downloading or not ready"
        @unknown default:
            return "On-device model unavailable"
        }
    }
}
