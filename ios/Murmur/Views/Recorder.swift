import SwiftUI
import SwiftData
import AVFoundation
import Speech

/// State the audio thread touches, behind a lock. Nothing else crosses threads.
final class TapSink: @unchecked Sendable {
    private let lock = NSLock()
    private var file: AVAudioFile?
    private var request: SFSpeechAudioBufferRecognitionRequest?

    func setFile(_ f: AVAudioFile?) { lock.lock(); file = f; lock.unlock() }
    func setRequest(_ r: SFSpeechAudioBufferRecognitionRequest?) { lock.lock(); request = r; lock.unlock() }

    func consume(_ buffer: AVAudioPCMBuffer) {
        lock.lock(); let f = file, r = request; lock.unlock()
        try? f?.write(from: buffer)
        r?.append(buffer)
    }
}

/// Records to an AAC file while feeding the same audio to on-device speech recognition and a level meter.
/// Time is computed from the clock, never counted by a timer, so it can't stall.
@MainActor
@Observable
final class Recorder {
    var levels: [Float] = []
    var peaks: [Float] = []
    var finalText = ""
    var partialText = ""
    private(set) var isRecording = false
    private(set) var isPaused = false
    var error: String?
    private(set) var transcribing = false
    private(set) var fileName: String?

    var transcript: String { [finalText, partialText].filter { !$0.isEmpty }.joined(separator: " ") }

    private let engine = AVAudioEngine()
    private let sink = TapSink()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private let recognizer = SFSpeechRecognizer(locale: .current) ?? SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
    private var segmentStart: Date?
    private var accumulated: TimeInterval = 0
    private var lastPeak = Date.distantPast
    private var recognitionFailures = 0
    private var lastRecognitionStart = Date.distantPast
    private var interruptionObserver: NSObjectProtocol?

    /// Seconds recorded so far, at `now`.
    func elapsed(at now: Date = .now) -> TimeInterval {
        accumulated + (segmentStart.map { now.timeIntervalSince($0) } ?? 0)
    }

    func start(transcribe: Bool) async {
        guard !isRecording else { return }
        guard await AVAudioApplication.requestRecordPermission() else {
            error = "Murmur needs the microphone. Turn it on in Settings › Apps › Murmur."
            return
        }
        if transcribe {
            let status = await withCheckedContinuation { c in SFSpeechRecognizer.requestAuthorization { c.resume(returning: $0) } }
            transcribing = status == .authorized && (recognizer?.isAvailable ?? false)
        }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetooth])
            try session.setActive(true)

            let input = engine.inputNode
            let format = input.outputFormat(forBus: 0)
            guard format.sampleRate > 0, format.channelCount > 0 else {
                throw NSError(domain: "Murmur", code: 1, userInfo: [NSLocalizedDescriptionKey: "No microphone is available right now."])
            }
            let name = Media.newName("m4a")
            let settings: [String: Any] = [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: format.sampleRate,
                AVNumberOfChannelsKey: format.channelCount,
                AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue,
            ]
            let file = try AVAudioFile(forWriting: Media.url(name), settings: settings,
                                       commonFormat: format.commonFormat, interleaved: format.isInterleaved)
            sink.setFile(file)
            fileName = name
            if transcribing { beginRecognition() }

            input.installTap(onBus: 0, bufferSize: 1024, format: format, block: Self.makeTap(sink: sink) { [weak self] level in
                Task { @MainActor in self?.push(level) }
            })
            engine.prepare()
            try engine.start()
            segmentStart = .now
            isRecording = true
            observeInterruptions()
        } catch {
            sink.setFile(nil)
            Media.delete(fileName)
            fileName = nil
            self.error = error.localizedDescription
        }
    }

    /// Built outside the main actor: this closure runs on the audio thread.
    nonisolated private static func makeTap(sink: TapSink, onLevel: @escaping @Sendable (Float) -> Void) -> @Sendable (AVAudioPCMBuffer, AVAudioTime) -> Void {
        { buffer, _ in
            sink.consume(buffer)
            onLevel(level(buffer))
        }
    }

    nonisolated private static func level(_ buffer: AVAudioPCMBuffer) -> Float {
        guard let data = buffer.floatChannelData?[0] else { return 0 }
        let n = Int(buffer.frameLength)
        guard n > 0 else { return 0 }
        var sum: Float = 0
        for i in stride(from: 0, to: n, by: 2) { sum += data[i] * data[i] }
        let rms = sqrt(sum / Float(max(n / 2, 1)))
        let db = 20 * log10(max(rms, 0.000_01))
        return max(0, min(1, (db + 55) / 50))
    }

    // MARK: Speech

    private func beginRecognition() {
        guard let recognizer, recognizer.isAvailable else { transcribing = false; return }
        let req = SFSpeechAudioBufferRecognitionRequest()
        req.shouldReportPartialResults = true
        req.addsPunctuation = true
        if recognizer.supportsOnDeviceRecognition { req.requiresOnDeviceRecognition = true }
        request = req
        sink.setRequest(req)
        lastRecognitionStart = .now
        task = recognizer.recognitionTask(with: req, resultHandler: Self.makeHandler { [weak self] text, isFinal, failed in
            Task { @MainActor in self?.handle(text: text, isFinal: isFinal, failed: failed) }
        })
    }

    nonisolated private static func makeHandler(_ forward: @escaping @Sendable (String?, Bool, Bool) -> Void)
        -> @Sendable (SFSpeechRecognitionResult?, (any Error)?) -> Void {
        { result, error in
            forward(result?.bestTranscription.formattedString, result?.isFinal ?? false, error != nil)
        }
    }

    private func handle(text: String?, isFinal: Bool, failed: Bool) {
        if let text { partialText = text }
        guard isFinal || failed else { return }
        // A recognition session ends after a long pause or about a minute. Keep the words and start a fresh one.
        commitPartial()
        sink.setRequest(nil)
        request = nil
        guard isRecording, !isPaused, transcribing else { return }
        if failed, Date.now.timeIntervalSince(lastRecognitionStart) < 2 { recognitionFailures += 1 } else { recognitionFailures = 0 }
        if recognitionFailures >= 3 { transcribing = false; return }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(250))
            if isRecording, !isPaused, request == nil { beginRecognition() }
        }
    }

    private func commitPartial() {
        let p = partialText.trimmingCharacters(in: .whitespaces)
        if !p.isEmpty { finalText = [finalText, p].filter { !$0.isEmpty }.joined(separator: " ") }
        partialText = ""
    }

    private func push(_ level: Float) {
        guard isRecording, !isPaused else { return }
        levels.append(level)
        if levels.count > 160 { levels.removeFirst(levels.count - 160) }
        if Date.now.timeIntervalSince(lastPeak) > 0.1 { peaks.append(level); lastPeak = .now }
    }

    // MARK: Control

    func togglePause() {
        guard isRecording else { return }
        if isPaused {
            do { try engine.start() } catch { self.error = error.localizedDescription; return }
            segmentStart = .now
            isPaused = false
            if transcribing { beginRecognition() }
        } else {
            accumulated = elapsed()
            segmentStart = nil
            engine.pause()
            isPaused = true
            request?.endAudio()
        }
    }

    private func observeInterruptions() {
        interruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification, object: nil, queue: .main
        ) { [weak self] note in
            let began = (note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt).flatMap(AVAudioSession.InterruptionType.init) == .began
            Task { @MainActor in
                guard let self, began, self.isRecording, !self.isPaused else { return }
                self.togglePause()
            }
        }
    }

    /// Stops and returns the file name, or nil if nothing was captured.
    func stop() -> String? {
        guard isRecording else { return fileName }
        accumulated = elapsed()
        segmentStart = nil
        isRecording = false
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        request?.endAudio()
        task?.finish()
        commitPartial()
        sink.setFile(nil) // closes the file
        sink.setRequest(nil)
        if let o = interruptionObserver { NotificationCenter.default.removeObserver(o) }
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        return fileName
    }

    func discard() {
        _ = stop()
        Media.delete(fileName)
        fileName = nil
    }

    /// Downsample stored peaks to a compact waveform.
    func compactPeaks(_ n: Int = 60) -> [Float] {
        guard !peaks.isEmpty else { return [] }
        let step = Double(peaks.count) / Double(n)
        if step <= 1 { return peaks }
        return (0..<n).map { i in
            let a = Int(Double(i) * step)
            let b = max(a + 1, Int(Double(i + 1) * step))
            return peaks[a..<min(b, peaks.count)].max() ?? 0
        }
    }
}

// MARK: - Screen

struct RecorderView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(AppModel.self) private var app
    @AppStorage("liveTranscription") private var liveTranscription = true
    @State private var rec = Recorder()
    @State private var important = false
    @State private var saving = false
    @State private var confirmDiscard = false
    @State private var appeared = false

    var body: some View {
        ZStack {
            background

            VStack(spacing: 0) {
                topBar
                Spacer(minLength: 12)
                clock
                LiveWaveform(levels: rec.levels, paused: rec.isPaused)
                    .frame(height: 88)
                    .padding(.horizontal, 28)
                    .padding(.top, 26)
                transcript
                    .padding(.horizontal, 28)
                    .padding(.top, 26)
                Spacer(minLength: 12)
                controls
                    .padding(.bottom, 18)
            }
            .opacity(appeared ? 1 : 0)
            .offset(y: appeared ? 0 : 24)
        }
        .task {
            withAnimation(.murmur.delay(0.05)) { appeared = true }
            await rec.start(transcribe: liveTranscription)
        }
        .sensoryFeedback(.impact(weight: .medium), trigger: rec.isRecording) { _, new in new }
        .sensoryFeedback(.success, trigger: saving) { _, new in new }
        .interactiveDismissDisabled()
        .confirmationDialog("Discard this recording?", isPresented: $confirmDiscard, titleVisibility: .visible) {
            Button("Discard", role: .destructive) { rec.discard(); dismiss() }
            Button("Keep Recording", role: .cancel) {}
        }
    }

    private var background: some View {
        ZStack {
            Color.canvas
            // A low, warm glow that breathes with your voice.
            RadialGradient(colors: [Color.ember.opacity(0.16), .clear], center: .bottom, startRadius: 0, endRadius: 460)
                .scaleEffect(x: 1.4, y: 1 + CGFloat(rec.isPaused ? 0 : (rec.levels.last ?? 0)) * 0.35, anchor: .bottom)
                .animation(.easeOut(duration: 0.18), value: rec.levels.last ?? 0)
        }
        .ignoresSafeArea()
    }

    private var topBar: some View {
        HStack {
            Button {
                if rec.elapsed() > 3 { confirmDiscard = true } else { rec.discard(); dismiss() }
            } label: {
                Image(systemName: "xmark").font(.body.weight(.semibold)).frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .glassEffect(.regular.interactive(), in: .circle)
            .accessibilityLabel("Discard")

            Spacer()

            Button {
                withAnimation(.snappy) { important.toggle() }
            } label: {
                Image(systemName: important ? "star.fill" : "star")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(important ? Color.ember : .primary)
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .glassEffect(.regular.interactive(), in: .circle)
            .accessibilityLabel(important ? "Important" : "Mark as important")
            .sensoryFeedback(.selection, trigger: important)
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
    }

    private var clock: some View {
        VStack(spacing: 10) {
            HStack(spacing: 7) {
                Circle()
                    .fill(rec.isPaused || !rec.isRecording ? Color.secondary : Color.ember)
                    .frame(width: 7, height: 7)
                    .phaseAnimator([1.0, 0.35]) { c, o in c.opacity(rec.isRecording && !rec.isPaused ? o : 1) }
                        animation: { _ in .easeInOut(duration: 0.8) }
                Text(status)
                    .contentTransition(.opacity)
            }
            .font(.footnote.weight(.semibold))
            .foregroundStyle(.secondary)
            .animation(.snappy, value: status)

            TimelineView(.animation(minimumInterval: 0.1, paused: !rec.isRecording || rec.isPaused)) { ctx in
                Text(formatDuration(rec.elapsed(at: ctx.date)))
                    .font(.system(size: 76, weight: .light, design: .serif).monospacedDigit())
                    .contentTransition(.numericText(countsDown: false))
                    .animation(.snappy, value: Int(rec.elapsed(at: ctx.date)))
            }
            .foregroundStyle(rec.isPaused ? .secondary : .primary)
            .accessibilityLabel("Recording time")
        }
    }

    private var status: String {
        if rec.error != nil { return "Microphone unavailable" }
        if !rec.isRecording { return "Starting…" }
        if rec.isPaused { return "Paused" }
        return rec.transcribing ? "Recording · Transcribing on iPhone" : "Recording"
    }

    private var transcript: some View {
        ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                Group {
                    if let e = rec.error {
                        Text(e).foregroundStyle(.secondary)
                    } else if rec.transcript.isEmpty {
                        Text(rec.transcribing ? "Listening…" : "Say what’s on your mind.")
                            .foregroundStyle(.tertiary)
                    } else {
                        Text("\(Text(rec.finalText))\(Text(rec.finalText.isEmpty ? "" : " "))\(Text(rec.partialText).foregroundStyle(.secondary))")
                    }
                }
                .font(.system(.title3, design: .serif))
                .lineSpacing(5)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 12)
                .id("end")
                .animation(.easeOut(duration: 0.2), value: rec.transcript)
            }
            .frame(maxHeight: 230)
            .mask {
                LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.14),
                                       .init(color: .black, location: 1)], startPoint: .top, endPoint: .bottom)
            }
            .onChange(of: rec.transcript) { _, _ in withAnimation(.snappy) { proxy.scrollTo("end", anchor: .bottom) } }
        }
    }

    private var controls: some View {
        HStack(spacing: 44) {
            Button {
                withAnimation(.murmur) { rec.togglePause() }
            } label: {
                Image(systemName: rec.isPaused ? "mic.fill" : "pause.fill")
                    .font(.title3.weight(.semibold))
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: 60, height: 60)
            }
            .buttonStyle(.plain)
            .glassEffect(.regular.interactive(), in: .circle)
            .accessibilityLabel(rec.isPaused ? "Resume" : "Pause")
            .sensoryFeedback(.impact(weight: .light), trigger: rec.isPaused)
            .disabled(!rec.isRecording)

            Button(action: save) {
                ZStack {
                    Circle().fill(LinearGradient(colors: [.emberLight, .emberDeep], startPoint: .top, endPoint: .bottom))
                    RoundedRectangle(cornerRadius: 7, style: .continuous).fill(.white).frame(width: 26, height: 26)
                }
                .frame(width: 84, height: 84)
                .shadow(color: Color.ember.opacity(0.35), radius: 18, y: 8)
            }
            .buttonStyle(CardPressStyle())
            .accessibilityLabel("Stop and save")
            .disabled(saving || !rec.isRecording)

            // Balances the pause button so the stop button sits dead centre.
            Color.clear.frame(width: 60, height: 60)
        }
    }

    private func save() {
        guard !saving else { return }
        saving = true
        let duration = rec.elapsed()
        let file = rec.stop()
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(0.5)) // let the last words land
            let text = rec.transcript.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let file, duration >= 1 else {
                Media.delete(file)
                dismiss()
                app.say("Too short to keep", symbol: "exclamationmark.circle.fill")
                return
            }
            let item = Item(kind: .voice)
            item.audioFile = file
            item.duration = duration
            item.peaks = rec.compactPeaks()
            item.text = text
            let words = text.split(separator: " ")
            item.title = words.isEmpty ? "" : words.prefix(7).joined(separator: " ") + (words.count > 7 ? "…" : "")
            item.starred = important || Tagger.isImportant(text)
            Tagger.retag(item)
            context.insert(item)
            try? context.save()
            dismiss()
            app.say(text.isEmpty ? "Voice note saved" : "Saved to your mind")
            await Organizer.process(item, in: context)
        }
    }
}
