import Foundation

struct PhoneTimedWord {
    let start: Double
    let end: Double
    var text: String
}

struct PhoneCallTurns {
    static let macAudioSilence = Duration.milliseconds(450)
    private(set) var ownSlot: Int?
    private(set) var callerSlot: Int?
    private(set) var lastRequestedEnd: Double = 0
    private var lastRequestedStart: Double?
    var speakers = PhoneSpeakerSnapshot()
    private var latestMicrophoneSpeech: TranscriptSegment?
    private(set) var lastMacTranscriptUpdate: ContinuousClock.Instant?
    private var lastMacTranscriptStart: Double?
    let phaseStart: Double
    let separateInputs: Bool

    init(phaseStart: Double = 0, separateInputs: Bool = false) {
        self.phaseStart = phaseStart
        self.separateInputs = separateInputs
    }

    func slot(for speech: TranscriptSegment) -> Int? {
        guard let end = speech.endTime, speech.time >= phaseStart else { return nil }
        return speakers.speaker(from: speech.time - phaseStart, to: end - phaseStart)
    }

    func label(for speech: TranscriptSegment) -> String? {
        if separateInputs, speech.time >= phaseStart {
            return speech.source == .system ? "Caller" : "You"
        }
        guard let slot = slot(for: speech) else { return speech.speaker }
        if slot == ownSlot { return "You" }
        if slot == callerSlot { return "Caller" }
        return "Voice \(slot + 1)"
    }

    func split(_ speech: TranscriptSegment, words: [PhoneTimedWord]) -> [TranscriptSegment] {
        if separateInputs || words.isEmpty || slot(for: speech) != nil {
            var tagged = speech
            tagged.speaker = label(for: speech)
            return [tagged]
        }
        var pieces: [(slot: Int?, start: Double, end: Double, text: String)] = []
        for word in words {
            let slot = speakers.speaker(from: word.start, to: max(word.start + 0.16, word.end))
            if let last = pieces.last, last.slot == slot, word.start - last.end < 0.65 {
                pieces[pieces.count - 1].end = word.end
                pieces[pieces.count - 1].text += word.text
            } else {
                pieces.append((slot, word.start, word.end, word.text))
            }
        }
        return pieces.compactMap { piece in
            let text = piece.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { return nil }
            var result = TranscriptSegment(time: piece.start + phaseStart, source: speech.source, text: text,
                                           endTime: piece.end + phaseStart)
            result.speaker = label(for: result)
            return result
        }
    }

    mutating func identifySelf(as slot: Int) {
        let previous = ownSlot
        ownSlot = slot
        if callerSlot == slot { callerSlot = previous }
        lastRequestedEnd = speakers.through
        lastRequestedStart = nil
    }

    mutating func observeCaller(in speech: TranscriptSegment) {
        guard let ownSlot, callerSlot == nil, let slot = slot(for: speech), slot != ownSlot,
              let end = speech.endTime, end - speech.time >= 0.45 else { return }
        callerSlot = slot
    }

    mutating func observeSeparatedSpeech(_ speech: TranscriptSegment, at time: ContinuousClock.Instant) {
        guard separateInputs, !speech.text.isEmpty else { return }
        if speech.source == .microphone {
            let end = speech.endTime ?? speech.time
            if let latestMicrophoneSpeech, end < (latestMicrophoneSpeech.endTime ?? latestMicrophoneSpeech.time) {
                return
            }
            latestMicrophoneSpeech = speech
        } else if lastMacTranscriptStart.map({ speech.time >= $0 }) ?? true {
            lastMacTranscriptStart = speech.time
            lastMacTranscriptUpdate = time
        }
    }

    func microphoneSpoke(after speech: TranscriptSegment) -> Bool {
        guard let microphone = latestMicrophoneSpeech else { return false }
        let callerEnd = speech.endTime ?? speech.time
        let microphoneEnd = microphone.endTime ?? microphone.time
        guard microphoneEnd > callerEnd + 0.10 else { return false }

        // Separate recognizers can revise the timing of the same speech picked up by the speakers and mic.
        guard abs(microphone.time - speech.time) <= 0.35, microphoneEnd <= callerEnd + 0.75 else { return true }
        let callerWords = speech.text.lowercased().split { !$0.isLetter && !$0.isNumber }
        let microphoneWords = microphone.text.lowercased().split { !$0.isLetter && !$0.isNumber }
        let sharedLength = min(callerWords.count, microphoneWords.count)
        return sharedLength < 3 || callerWords.prefix(sharedLength) != microphoneWords.prefix(sharedLength)
    }

    func replyOpportunity(for speech: TranscriptSegment) -> PhoneVoiceSpan? {
        guard let callerSlot, let latest = speakers.latest, latest.slot == callerSlot,
              isNewTurn(start: latest.start, end: latest.end),
              (0.40...4.0).contains(speakers.through - latest.end),
              speakers.speaker(from: max(latest.start, latest.end - 0.60), to: latest.end) == callerSlot,
              slot(for: speech) == callerSlot,
              let end = speech.endTime, abs(latest.end - (end - phaseStart)) < 0.95,
              (Self.invitesReply(speech.text) || Self.substantiveTurn(speech.text)) else { return nil }
        return latest
    }

    func macAudioReplyOpportunity(
        for speech: TranscriptSegment, now: ContinuousClock.Instant,
        lastMacSignal: ContinuousClock.Instant?,
        enabledSince: ContinuousClock.Instant?
    ) -> Range<Double>? {
        guard separateInputs, speech.source == .system, speech.time >= phaseStart,
              let end = speech.endTime, end > speech.time,
              let lastMacSignal, let lastMacTranscriptUpdate,
              now - lastMacTranscriptUpdate <= .seconds(4),
              enabledSince.map({ lastMacSignal > $0 }) ?? true,
              (Self.macAudioSilence...Duration.seconds(4)).contains(now - lastMacSignal),
              !microphoneSpoke(after: speech),
              isNewTurn(start: speech.time - phaseStart, end: end - phaseStart),
              (Self.invitesReply(speech.text) || Self.substantiveTurn(speech.text)) else { return nil }
        return (speech.time - phaseStart)..<(end - phaseStart)
    }

    private func isNewTurn(start: Double, end: Double) -> Bool {
        end > lastRequestedEnd + 0.20 && (lastRequestedStart.map { abs(start - $0) > 0.24 } ?? true)
    }

    mutating func markRequested(through end: Double, from start: Double? = nil) {
        lastRequestedEnd = max(lastRequestedEnd, end)
        lastRequestedStart = start
    }

    var userHasStartedTalking: Bool {
        guard let ownSlot, let latest = speakers.latest, latest.slot == ownSlot,
              latest.end > lastRequestedEnd + 0.16 else { return false }
        return speakers.speaker(from: max(latest.start, latest.end - 0.50), to: latest.end) == ownSlot
    }

    static func substantiveTurn(_ text: String) -> Bool {
        text.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).prefix(9).count == 9
    }

    static func invitesReply(_ text: String) -> Bool {
        if isQuestion(text) { return true }
        let words = text.lowercased().split { !$0.isLetter }
        let opening = words.drop(while: { ["please", "so", "bueno", "entonces"].contains($0) })
        let firstTwo = opening.prefix(2).joined(separator: " ")
        if opening.starts(with: ["let", "me", "know"]) { return true }
        if ["tell me", "walk me", "share your", "give me", "me gustaría"].contains(firstTwo) {
            return opening.count >= 3
        }
        return opening.count >= 2 && ["cuéntame", "dime", "explícame", "confírmame", "platícame"].contains(opening.first ?? "")
    }

    static func isQuestion(_ text: String) -> Bool {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if clean.last == "?" || clean.last == "？" || clean.hasPrefix("¿") { return true }
        // Recognition often appends the next question to a preceding statement.
        let clause = clean.split(whereSeparator: { ".!;".contains($0) }).last ?? Substring(clean)
        let words = clause.lowercased().split { !$0.isLetter }
        guard words.count >= 2 else { return false }
        let opening = words.drop(while: { ["so", "and", "well", "okay", "ok", "um", "bueno", "entonces", "oye", "pues", "y"].contains($0) })
        guard let first = opening.first else { return false }
        let spanishQuestions: Set<Substring> = ["qué", "cuál", "cuáles", "cuándo", "cuánto", "cuántos", "cuántas",
                                                "cómo", "dónde", "quién", "quiénes", "puedes", "podrías", "puede", "podría"]
        if spanishQuestions.contains(first) { return true }
        let prefix = opening.prefix(2).joined(separator: " ")
        if ["por qué", "a qué", "me puedes", "nos puedes", "me podrías", "te parece", "te gustaría",
            "que opinas", "que piensas", "cuando puedes", "cuando podemos", "como podemos",
            "tienes tiempo", "tienes alguna", "estás disponible", "what about", "how about"].contains(prefix) { return true }
        let subjects: Set<Substring> = ["i", "you", "we", "they", "he", "she", "it", "there", "this", "that"]
        let verbs: Set<Substring> = ["am", "is", "are", "was", "were", "do", "does", "did",
                                     "can", "could", "will", "would", "should", "may", "have", "has"]
        if verbs.contains(first), let subject = opening.dropFirst().first, subjects.contains(subject) { return true }
        let interrogatives: Set<Substring> = ["what", "when", "where", "why", "how", "which", "who"]
        return interrogatives.contains(first) && opening.dropFirst().prefix(3).contains(where: verbs.contains)
    }
}
