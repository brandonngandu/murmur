import SwiftUI
import SwiftData
import AVFoundation
import Speech

/// Records to an AAC file while feeding the same audio to on-device speech recognition and a level meter.
@Observable
final class Recorder {
    var levels: [Float] = []
    var peaks: [Float] = []
    var finalText = ""
    var partialText = ""
    var elapsed: TimeInterval = 0
    var isRecording = false
    var isPaused = false
    var error: String?
    var transcribing = false

    var transcript: String { [finalText, partialText].filter { !$0.isEmpty }.joined(separator: " ") }

    private let engine = AVAudioEngine()
    private var file: AVAudioFile?
    private(set) var fileName: String?
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private let recognizer = SFSpeechRecognizer(locale: .current) ?? SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
    private var startedAt = Date()
    private var accumulated: TimeInterval = 0
    private var clock: Timer?
    private var lastPeak = Date.distantPast

    func start(transcribe: Bool) async {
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
            guard format.sampleRate > 0 else { throw NSError(domain: "Murmur", code: 1, userInfo: [NSLocalizedDescriptionKey: "No microphone available."]) }
            let name = Media.newName("m4a")
            let settings: [String: Any] = [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: format.sampleRate,
                AVNumberOfChannelsKey: 1,
                AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue,
            ]
            let file = try AVAudioFile(forWriting: Media.url(name), settings: settings, commonFormat: .pcmFormatFloat32, interleaved: false)
            self.file = file
            self.fileName = name
            if transcribing { beginRecognition() }

            input.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
                guard let self else { return }
                try? file.write(from: buffer)
                self.request?.append(buffer)
                let level = Self.level(buffer)
                DispatchQueue.main.async { self.push(level) }
            }
            engine.prepare()
            try engine.start()
            startedAt = Date()
            isRecording = true
            clock = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
                guard let self, !self.isPaused else { return }
                self.elapsed = self.accumulated + Date().timeIntervalSince(self.startedAt)
            }
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func beginRecognition() {
        let req = SFSpeechAudioBufferRecognitionRequest()
        req.shouldReportPartialResults = true
        req.addsPunctuation = true
        if recognizer?.supportsOnDeviceRecognition == true { req.requiresOnDeviceRecognition = true }
        request = req
        task = recognizer?.recognitionTask(with: req) { [weak self] result, err in
            guard let self else { return }
            DispatchQueue.main.async {
                if let result {
                    self.partialText = result.bestTranscription.formattedString
                    if result.isFinal { self.commitPartial() }
                }
                if err != nil || result?.isFinal == true {
                    // Recognition sessions end after a pause or about a minute; start a fresh one if still recording.
                    self.commitPartial()
                    if self.isRecording && !self.isPaused { self.request?.endAudio(); self.beginRecognition() }
                }
            }
        }
    }

    private func commitPartial() {
        let p = partialText.trimmingCharacters(in: .whitespaces)
        if !p.isEmpty { finalText = [finalText, p].filter { !$0.isEmpty }.joined(separator: " ") }
        partialText = ""
    }

    private static func level(_ buffer: AVAudioPCMBuffer) -> Float {
        guard let data = buffer.floatChannelData?[0] else { return 0 }
        let n = Int(buffer.frameLength)
        var sum: Float = 0
        for i in stride(from: 0, to: n, by: 2) { sum += data[i] * data[i] }
        let rms = sqrt(sum / Float(max(n / 2, 1)))
        let db = 20 * log10(max(rms, 0.000_01))
        return max(0, min(1, (db + 55) / 50))
    }

    private func push(_ level: Float) {
        guard !isPaused else { return }
        levels.append(level)
        if levels.count > 120 { levels.removeFirst(levels.count - 120) }
        if Date().timeIntervalSince(lastPeak) > 0.1 { peaks.append(level); lastPeak = Date() }
    }

    func togglePause() {
        if isPaused {
            try? engine.start()
            startedAt = Date()
            isPaused = false
            if transcribing { beginRecognition() }
        } else {
            accumulated = elapsed
            engine.pause()
            isPaused = true
            request?.endAudio()
        }
    }

    /// Stops and returns the file name, or nil if nothing was captured.
    func stop() -> String? {
        clock?.invalidate()
        guard isRecording else { return nil }
        isRecording = false
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        request?.endAudio()
        task?.finish()
        commitPartial()
        file = nil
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
            let a = Int(Double(i) * step), b = max(a + 1, Int(Double(i + 1) * step))
            return peaks[a..<min(b, peaks.count)].max() ?? 0
        }
    }
}

struct RecorderView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(AppModel.self) private var app
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("liveTranscription") private var liveTranscription = true
    @State private var rec = Recorder()
    @State private var important = false
    @State private var saving = false
    @Namespace private var glass

    var body: some View {
        ZStack {
            background
            VStack(spacing: 0) {
                HStack {
                    Button { important.toggle() } label: {
                        Label(important ? "Important" : "Mark important", systemImage: important ? "star.fill" : "star")
                            .font(.subheadline.weight(.semibold))
                            .contentTransition(.symbolEffect(.replace))
                    }
                    .buttonStyle(.glass)
                    .tint(important ? .ember : nil)
                    .sensoryFeedback(.selection, trigger: important)
                    Spacer()
                    Text(rec.isPaused ? "Paused" : "Recording")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(rec.isPaused ? .secondary : Color.ember)
                        .contentTransition(.opacity)
                        .padding(.horizontal, 14).padding(.vertical, 8)
                        .glassEffect(.regular, in: .capsule)
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)

                Spacer(minLength: 20)

                Text(formatDuration(rec.elapsed))
                    .font(.system(size: 64, weight: .light, design: .serif).monospacedDigit())
                    .contentTransition(.numericText())
                    .animation(.snappy, value: Int(rec.elapsed))
                    .opacity(rec.isPaused ? 0.45 : 1)

                LiveWaveform(levels: rec.levels)
                    .frame(height: 110)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 18)
                    .animation(.linear(duration: 0.08), value: rec.levels.count)

                transcriptView
                    .padding(.horizontal, 20)

                Spacer(minLength: 20)

                controls
                    .padding(.bottom, 24)
            }
        }
        .task {
            await rec.start(transcribe: liveTranscription)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background, rec.isRecording { save() }
        }
        .sensoryFeedback(.impact(weight: .heavy), trigger: rec.isRecording) { _, new in new }
        .sensoryFeedback(.success, trigger: saving) { _, new in new }
        .interactiveDismissDisabled()
    }

    private var background: some View {
        ZStack {
            Color(uiColor: .systemBackground)
            RadialGradient(colors: [Color.ember.opacity(0.28), .clear], center: .bottom, startRadius: 10, endRadius: 520)
                .scaleEffect(1 + CGFloat(rec.levels.last ?? 0) * 0.25, anchor: .bottom)
                .animation(.easeOut(duration: 0.15), value: rec.levels.last ?? 0)
        }
        .ignoresSafeArea()
    }

    private var transcriptView: some View {
        ScrollViewReader { proxy in
            ScrollView {
                Group {
                    if let e = rec.error {
                        Label(e, systemImage: "mic.slash").foregroundStyle(.secondary)
                    } else if rec.transcript.isEmpty {
                        Text(rec.transcribing ? "Listening…" : "Speak freely. You can add a transcript later.")
                            .foregroundStyle(.tertiary)
                    } else {
                        (Text(rec.finalText + (rec.finalText.isEmpty ? "" : " ")) + Text(rec.partialText).foregroundStyle(.secondary))
                    }
                }
                .font(.thought(.title3))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(18)
                .id("end")
            }
            .frame(maxHeight: 220)
            .glassEffect(.regular, in: .rect(cornerRadius: 26, style: .continuous))
            .onChange(of: rec.transcript) { _, _ in withAnimation { proxy.scrollTo("end", anchor: .bottom) } }
        }
    }

    private var controls: some View {
        GlassEffectContainer(spacing: 28) {
            HStack(spacing: 28) {
                Button {
                    rec.discard()
                    dismiss()
                } label: {
                    Image(systemName: "xmark").font(.title2.weight(.semibold)).frame(width: 64, height: 64)
                }
                .glassEffect(.regular.interactive(), in: .circle)
                .glassEffectID("discard", in: glass)
                .accessibilityLabel("Discard")

                Button(action: save) {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(.white)
                        .frame(width: 30, height: 30)
                        .frame(width: 92, height: 92)
                }
                .glassEffect(.regular.tint(.ember).interactive(), in: .circle)
                .glassEffectID("stop", in: glass)
                .accessibilityLabel("Stop and save")
                .disabled(saving)

                Button {
                    withAnimation(.murmur) { rec.togglePause() }
                } label: {
                    Image(systemName: rec.isPaused ? "mic.fill" : "pause.fill")
                        .font(.title2.weight(.semibold))
                        .contentTransition(.symbolEffect(.replace))
                        .frame(width: 64, height: 64)
                }
                .glassEffect(.regular.interactive(), in: .circle)
                .glassEffectID("pause", in: glass)
                .accessibilityLabel(rec.isPaused ? "Resume" : "Pause")
                .sensoryFeedback(.impact(weight: .light), trigger: rec.isPaused)
            }
        }
    }

    private func save() {
        guard !saving else { return }
        saving = true
        let duration = rec.elapsed
        let file = rec.stop()
        // let the last words land
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(0.4))
            let text = rec.transcript.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let file, duration > 0.5 else {
                Media.delete(file)
                dismiss()
                app.say("Too short to keep")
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
            app.say(text.isEmpty ? "Saved. Add a transcript any time." : "Saved to your mind")
            await Organizer.process(item, in: context)
        }
    }
}
