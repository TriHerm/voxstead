import Foundation

enum PhoneVoiceStatus: Equatable {
    case loading, ready, separateInputs, unavailable
}

extension WorkspaceStore {
    var recentPhoneSpeech: [TranscriptSegment] {
        guard let meeting = activeMeeting else { return [] }
        let recorded = Array(meeting.segments.suffix(8)) + Array(partials.values)
        let ordered = recorded.sorted { $0.time < $1.time }
        return Array(ordered.flatMap {
            phoneTurns.split($0, words: phoneWords[$0.id] ?? [])
        }.suffix(8))
    }

    var autoRepliesEnabled: Bool {
        guard let provider = selectedProvider else { return false }
        return autoReplyProviderID == provider.id
    }

    func startPhoneTurnTracking(phaseStart: Double, separateInputs: Bool) -> PhoneSpeakerStream? {
        stopPhoneTurnTracking()
        phoneTurns = PhoneCallTurns(phaseStart: phaseStart, separateInputs: separateInputs)
        showLiveReply(nil)
        liveReplyError = nil
        phoneWords = [:]
        lastMacPhoneReplyRequest = nil
        if separateInputs {
            phoneVoiceStatus = .separateInputs
            return nil
        }
        phoneVoiceStatus = .loading
        let stream = PhoneSpeakerStream()
        let generation = UUID()
        phoneTurnGeneration = generation
        phoneTurnTask = Task { [weak self] in
            do {
                try await stream.detect(onReady: { [weak self] in
                    await self?.phoneSpeakerReady(generation: generation)
                }, onUpdate: { [weak self] snapshot in
                    await self?.phoneSpeakerUpdated(snapshot, generation: generation)
                })
            } catch {
                guard let self, !Task.isCancelled, self.phoneTurnGeneration == generation else { return }
                self.phoneVoiceStatus = .unavailable
                if self.automaticReplyInProgress { self.cancelLiveReply() }
            }
        }
        return stream
    }

    func stopPhoneTurnTracking() {
        cancelPendingMeetingReply()
        lastMeetingReplyTurn.removeAll()
        phoneTurnTask?.cancel()
        phoneTurnTask = nil
        phoneTurnGeneration = nil
        cancelLiveReply()
    }

    private func phoneSpeakerReady(generation: UUID) {
        guard phoneTurnGeneration == generation else { return }
        phoneVoiceStatus = .ready
    }

    private func phoneSpeakerUpdated(_ snapshot: PhoneSpeakerSnapshot, generation: UUID) {
        guard phoneTurnGeneration == generation else { return }
        phoneTurns.speakers = snapshot
        considerPhoneReply()
    }

    func setAutoReplies(_ enabled: Bool) {
        autoReplyFailures = 0
        autoReplyProviderID = enabled ? selectedProvider?.id : nil
        phoneTurns.markRequested(through: phoneTurns.speakers.through)
        lastMacPhoneReplyRequest = .now
        cancelPendingMeetingReply()
        if phoneTurns.separateInputs {
            phoneTurnTask?.cancel()
            phoneTurnTask = nil
        }
        if enabled { liveReplyError = nil }
        if !enabled && automaticReplyInProgress { cancelLiveReply() }
    }

    func identifyPhoneVoice(_ speech: TranscriptSegment) {
        guard captureReady, phoneVoiceStatus == .ready, let slot = phoneTurns.slot(for: speech) else { return }
        if automaticReplyInProgress { cancelLiveReply() }
        showLiveReply(nil)
        cancelPendingMeetingReply()
        phoneTurns.identifySelf(as: slot)
        if let id = activeMeeting?.id {
            // Name recent lines once the user maps the local diarizer's voice slot.
            let turns = phoneTurns
            updateSession(id) { meeting in
                let start = max(meeting.segments.count - 24, 0)
                for index in start..<meeting.segments.count {
                    let segment = meeting.segments[index]
                    if turns.slot(for: segment) != nil, let label = turns.label(for: segment) {
                        meeting.segments[index].speaker = label == "You" || label == "Caller" ? label : nil
                    }
                }
            }
        }
    }

    private func userStartedSpeaking() {
        guard automaticReplyInProgress else { return }
        keepLiveReplyPreview()
        cancelLiveReply()
    }

    func considerPhoneReply() {
        guard captureReady, let meeting = activeMeeting else { return }
        if phoneVoiceStatus == .separateInputs {
            considerMacAudioPhoneReply(meeting)
            return
        }
        guard phoneVoiceStatus == .ready, let latest = recentPhoneSpeech.last else { return }
        phoneTurns.observeCaller(in: latest)
        if phoneTurns.userHasStartedTalking {
            userStartedSpeaking()
            return
        }
        if let caller = phoneTurns.callerSlot, phoneTurns.slot(for: latest) == caller {
            invalidateLiveReply(for: latest, final: false)
        }
        guard autoRepliesEnabled, !generatingLiveReply, !isQuitting,
              let turn = phoneTurns.replyOpportunity(for: latest) else { return }
        phoneTurns.markRequested(through: turn.end, from: turn.start)
        requestPhoneReply(meeting, automatically: true, passage: latest)
    }

    private func considerMacAudioPhoneReply(_ meeting: VoiceSession) {
        if let turn = liveReplyRun?.turn, phoneTurns.microphoneSpoke(after: turn) {
            userStartedSpeaking()
        }
        let now = ContinuousClock.now
        guard autoRepliesEnabled, !generatingLiveReply, !isQuitting,
              let signal = captureLastSignal(for: .system),
              let latest = recentPhoneSpeech.last(where: { $0.source == .system }),
              let turn = phoneTurns.macAudioReplyOpportunity(
                for: latest, now: max(now, signal + PhoneCallTurns.macAudioSilence), lastMacSignal: signal,
                enabledSince: lastMacPhoneReplyRequest
              ) else { return }
        let silenceDeadline = signal + PhoneCallTurns.macAudioSilence
        if now < silenceDeadline {
            if phoneTurnTask == nil {
                phoneTurnTask = Task { [weak self] in
                    do { try await Task.sleep(until: silenceDeadline, clock: .continuous) }
                    catch { return }
                    guard !Task.isCancelled, let self else { return }
                    self.phoneTurnTask = nil
                    self.considerPhoneReply()
                }
            }
            return
        }
        phoneTurns.markRequested(through: turn.upperBound, from: turn.lowerBound)
        lastMacPhoneReplyRequest = .now
        requestPhoneReply(meeting, automatically: true, passage: latest, recognizedAt: phoneTurns.lastMacTranscriptUpdate)
    }

    func requestPhoneReply(_ meeting: VoiceSession, automatically: Bool = false, focus: PhoneReplyFocus = .respond,
                           passage: TranscriptSegment? = nil,
                           recognizedAt: ContinuousClock.Instant? = nil) {
        guard captureID == meeting.id, !manualReplyInProgress else { return }
        if !automatically {
            let turn = phoneTurns.speakers.latest
            phoneTurns.markRequested(through: turn?.end ?? phoneTurns.speakers.through, from: turn?.start)
            if phoneTurns.separateInputs { lastMacPhoneReplyRequest = .now }
        }
        let target: TranscriptSegment?
        if case .simplify = focus {
            target = nil
        } else {
            target = passage ?? recentPhoneSpeech.last(where: { $0.speaker == "Caller" })
                ?? latestReplyPassage(recentPhoneSpeech)
        }
        let language = recognitionLanguageName(for: target?.source)
        let request = LiveMeetingRequest(action: .suggest, passage: target, speechLanguage: language, phoneCall: true,
                                         automaticReply: automatically, phoneReplyFocus: focus)
        ask(session: meeting, prompt: request.action.title, useTools: false, brief: true, liveRequest: request,
            recognizedAt: recognizedAt)
    }
}
