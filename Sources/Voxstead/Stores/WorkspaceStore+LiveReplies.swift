import Foundation

struct LiveReplyRun {
    let id = UUID()
    let sessionID: UUID
    let provider: ProviderProfile
    let turn: TranscriptSegment?
    let automatic: Bool
}

extension WorkspaceStore {
    func rememberReplyTone(_ tone: ReplyTone) {
        guard var memory = document.settings.replyStyle, memory.enabled else { return }
        memory.remember(tone)
        updateSettings { $0.replyStyle = memory }
    }

    func latestReplyPassage(_ segments: [TranscriptSegment]) -> TranscriptSegment? {
        if captureAppName != nil,
           let systemSpeech = segments.lazy.filter({ $0.source == .system }).max(by: { $0.time < $1.time }) {
            return systemSpeech
        }
        return segments.max { $0.time < $1.time }
    }

    func showLiveReply(_ reply: ReplySuggestion?, turn: TranscriptSegment? = nil) {
        liveReply = reply
        displayedReplyTurn = reply == nil ? nil : turn
    }

    func cancelPendingMeetingReply() {
        meetingReplyTask?.cancel()
        meetingReplyTask = nil
        pendingReplyTurn = nil
    }

    func cancelLiveReply() {
        liveReplyTask?.cancel()
        clearActiveLiveReply()
    }

    func keepLiveReplyPreview() {
        guard !liveReplyPreview.isEmpty else { return }
        showLiveReply(ReplySuggestion(sentence: liveReplyPreview, meaning: nil), turn: liveReplyRun?.turn)
    }

    private func clearActiveLiveReply() {
        liveReplyTask = nil
        liveReplyRun = nil
        liveReplyPreview = ""
    }

    func invalidateLiveReply(for speech: TranscriptSegment, final: Bool) {
        guard !speech.text.isEmpty else { return }
        func supersedes(_ turn: TranscriptSegment) -> Bool {
            guard speech.source == turn.source else { return false }
            if speech.time > turn.time, speech.time >= (turn.endTime ?? turn.time) { return true }
            return final && speech.time == turn.time
                && PhoneCallTurns.invitesReply(turn.text) && !PhoneCallTurns.invitesReply(speech.text)
        }
        if let turn = liveReplyRun?.turn, supersedes(turn) { cancelLiveReply() }
        if let turn = displayedReplyTurn, supersedes(turn) { showLiveReply(nil) }
    }

    func isCurrentLiveReply(_ id: UUID) -> Bool {
        guard let run = liveReplyRun, run.id == id, captureID == run.sessionID, !isQuitting else { return false }
        return selectedProvider == run.provider && (!run.automatic || autoRepliesEnabled)
    }

    private func recordLiveReplyFailure(_ message: String, automatic: Bool) {
        if automatic { autoReplyFailures += 1 }
        if automatic && autoReplyFailures >= 3 {
            autoReplyProviderID = nil
            liveReplyError = "Auto replies paused after three failed requests. \(message)"
        } else {
            liveReplyError = message
        }
    }

    func startLiveReply(_ session: VoiceSession, prompt: String, input: String, profile: ProviderProfile,
                        request original: LiveMeetingRequest, recognizedAt: ContinuousClock.Instant?) {
        var options = original
        options.includeAlternatives = original.acceptsAlternativeTones && (document.settings.showLiveReplyAlternatives ?? true)
        options.replyStyle = document.settings.replyStyle?.prompt ?? ""
        let request = options
        guard !isQuitting, !manualReplyInProgress else { return }
        if request.automaticReply {
            guard captureReady, autoRepliesEnabled, !generatingLiveReply else { return }
        } else {
            cancelPendingMeetingReply()
            cancelLiveReply()
        }
        if let turn = request.passage {
            lastMeetingReplyTurn[turn.source] = max(lastMeetingReplyTurn[turn.source] ?? turn.time, turn.time)
        }
        let run = LiveReplyRun(sessionID: session.id, provider: profile, turn: request.passage,
                               automatic: request.automaticReply)
        liveReplyRun = run
        liveReplyError = nil
        let timing = LiveReplyTiming.isEnabled ? LiveReplyTiming(
            request: request,
            recognizedAt: recognizedAt,
            estimatedAudioEnd: run.automatic ? run.turn.flatMap { estimatedAudioEnd(of: $0) } : nil
        ) : nil
        let startedAt = ContinuousClock.now
        let timeout = Task {
            do {
                try await Task.sleep(until: startedAt + .seconds(4), clock: .continuous)
                guard liveReplyRun?.id == run.id else { return }
                let wantsMore = request.includeAlternatives || (session.meeting?.assistance?.showsReplyMeaning ?? false)
                if wantsMore && !liveReplyPreview.isEmpty {
                    try await Task.sleep(until: startedAt + .seconds(8), clock: .continuous)
                }
            } catch { return }
            guard !Task.isCancelled else { return }
            guard liveReplyRun?.id == run.id else { return }
            if isCurrentLiveReply(run.id) {
                timing?.timedOut = true
                if liveReplyPreview.isEmpty {
                    recordLiveReplyFailure("Reply took too long. Try again.", automatic: run.automatic)
                } else {
                    keepLiveReplyPreview()
                    if run.automatic { autoReplyFailures = 0 }
                }
            }
            cancelLiveReply()
        }
        liveReplyTask = Task {
            var outcome = "failed"
            defer {
                timeout.cancel()
                timing?.record(outcome: Task.isCancelled ? "cancelled" : outcome)
                if liveReplyRun?.id == run.id { clearActiveLiveReply() }
            }
            do {
                let answer = try await runModel(session, prompt: input, profile: profile, servers: [], live: true,
                                                brief: true, liveRequest: request, replyID: run.id, timing: timing)
                guard !Task.isCancelled, isCurrentLiveReply(run.id) else {
                    outcome = "discarded"
                    return
                }
                if request.shouldSkipAutomaticAnswer(answer) {
                    autoReplyFailures = 0
                    outcome = "no_reply"
                    return
                }
                let suggestion = try ReplySuggestion.decode(
                    answer, includeMeaning: session.meeting?.assistance?.showsReplyMeaning ?? false,
                    maximumSentences: request.phoneCall ? 2 : 1, includeAlternatives: request.includeAlternatives
                )
                if run.automatic { autoReplyFailures = 0 }
                showLiveReply(suggestion, turn: run.turn)
                if timing?.replyReadyAt == nil { timing?.replyReadyAt = .now }
                outcome = "reply_ready"
                let exchange = Exchange(prompt: prompt, answer: suggestion.sentence,
                                        provider: profile.name, replySuggestion: suggestion)
                updateSession(session.id) { $0.exchanges.append(exchange) }
            } catch {
                guard !Task.isCancelled, isCurrentLiveReply(run.id) else { return }
                if liveReplyPreview.isEmpty {
                    recordLiveReplyFailure(error.localizedDescription, automatic: run.automatic)
                } else {
                    keepLiveReplyPreview()
                    if run.automatic { autoReplyFailures = 0 }
                }
            }
        }
    }
}
