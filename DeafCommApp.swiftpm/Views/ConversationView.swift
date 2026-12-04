import SwiftUI
import SwiftData

struct ConversationView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \ConversationEntry.timestamp) private var entries: [ConversationEntry]

    @StateObject private var recognizer = SpeechRecognizer()
    @StateObject private var synth = SpeechSynthesizer()
    @State private var alarm = AlarmPlayer()

    @AppStorage(SettingsKey.textSize) private var sizeRaw = TextSizeLevel.xlarge.rawValue
    @AppStorage(SettingsKey.speechRate) private var rate: Double = 0.5
    @AppStorage(SettingsKey.voiceID) private var voiceID = ""
    @AppStorage(SettingsKey.alarmEnabled) private var alarmEnabled = true

    @State private var input = ""
    @FocusState private var inputFocused: Bool
    @State private var lastShown: Shown = .none
    @State private var inputSpeaker: Speaker = .person
    @State private var flipped = false
    @State private var hasVoice = true

    @State private var showPhrases = false
    @State private var showDrawing = false
    @State private var showSettings = false

    @State private var emergencyActive = false
    @State private var emergencyCancelable = false
    @State private var emergencySerial = 0

    private enum Shown {
        case none
        case heard(String)
        case said(String, Speaker)
    }

    private var micUnavailable: Bool { recognizer.availability != .ok }

    private var size: TextSizeLevel { TextSizeLevel.from(sizeRaw) }

    var body: some View {
        ZStack {
            VStack(spacing: 12) {
                topBar
                if let message = recognizer.availabilityMessage {
                    banner(message + "\n文字（入力欄・定型文・手書き）での会話はこのまま使えます。")
                }
                if !hasVoice {
                    banner("このiPadには日本語の読み上げの声がありません。読み上げなしで、文字を大きく表示して会話できます。")
                }
                displayArea
                    .rotationEffect(.degrees(flipped ? 180 : 0))
                    .animation(.easeInOut(duration: 0.3), value: flipped)
                    .frame(maxHeight: .infinity)
                historyArea
                    .frame(maxHeight: .infinity)
                controls
            }
            .padding(16)
            .background(Color(.systemBackground))

            if emergencyActive {
                EmergencyOverlay(
                    cancelable: emergencyCancelable,
                    onCancel: { endEmergency() },
                    onClose: { endEmergency() }
                )
                .transition(.opacity)
            }
        }
        .onAppear {
            recognizer.refreshAvailability()
            hasVoice = !SpeechSynthesizer.japaneseVoices().isEmpty
        }
        .onChange(of: recognizer.finalSerial) { _, _ in
            let t = recognizer.finalText
            addEntry(.caregiver, .recognized, t)
            lastShown = .heard(t)
        }
        .fullScreenCover(isPresented: $showPhrases) {
            PhraseListView { text in
                showPhrases = false
                say(text, kind: .phrase)
            }
        }
        .fullScreenCover(isPresented: $showDrawing) {
            DrawingView { data in
                addEntry(inputSpeaker, .handwriting, "（手書き）", image: data)
                lastShown = .said("（手書きを保存しました）", inputSpeaker)
            }
        }
        .sheet(isPresented: $showSettings, onDismiss: {
            recognizer.refreshAvailability()
            hasVoice = !SpeechSynthesizer.japaneseVoices().isEmpty
        }) {
            SettingsView(synth: synth, recognizer: recognizer)
        }
    }


    private var topBar: some View {
        HStack(spacing: 12) {
            Text("会話")
                .font(.system(size: size.button, weight: .bold))
            Spacer()
            Button {
                flipped.toggle()
            } label: {
                Label(flipped ? "表示を戻す" : "向かいに見せる",
                      systemImage: "arrow.up.arrow.down")
                    .font(.system(size: size.button, weight: .semibold))
            }
            .buttonStyle(BigButtonStyle(color: flipped ? Palette.listen : Palette.neutral, minHeight: 64))
            .frame(width: 250)
            .accessibilityHint("上の大きな文字を上下さかさまにして、テーブルの向かい側から読めるようにします")

            Button {
                showSettings = true
            } label: {
                Label("設定", systemImage: "gearshape.fill")
                    .font(.system(size: size.button, weight: .semibold))
            }
            .buttonStyle(BigButtonStyle(color: Palette.neutral, minHeight: 64))
            .frame(width: 170)

            Button {
                startEmergency()
            } label: {
                Label("助けて", systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: size.button + 4, weight: .heavy))
            }
            .buttonStyle(BigButtonStyle(color: Palette.emergency, minHeight: 72))
            .frame(width: 200)
            .accessibilityHint("近くの人に知らせます。119番通報ではありません")
        }
    }

    private func banner(_ message: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "exclamationmark.circle.fill")
            Text(message)
        }
        .font(.system(size: 20, weight: .semibold))
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.yellow.opacity(0.25)))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.orange, lineWidth: 2))
    }


    private var displayArea: some View {
        VStack(alignment: .leading, spacing: 8) {
            displayBody
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 20).fill(Color(.secondarySystemBackground)))
    }

    @ViewBuilder
    private var displayBody: some View {
        if synth.isSpeaking {
            statusRow("speaker.wave.3.fill", "読み上げ中（本人）", active: true)
            bigText(Text(Self.highlight(synth.currentText, synth.spokenRange)), confirmed: true)
        } else if inputFocused && !input.isEmpty {
            statusRow("keyboard", "入力中（\(inputSpeaker.label)）")
            bigText(Text(input), confirmed: true)
        } else {
            switch recognizer.state {
            case .listening:
                statusRow("mic.fill", "聞いています", active: true)
                bigText(Text(recognizer.text.isEmpty ? "どうぞ、話してください" : recognizer.text), confirmed: false)
            case .notHeard:
                statusRow("mic.slash.fill", "聞き取れませんでした")
                bigText(Text("もう一度お願いします"), confirmed: true)
            case .unclear:
                statusRow("questionmark.circle.fill", "はっきり聞き取れませんでした")
                bigText(Text(recognizer.text), confirmed: false)
                HStack(spacing: 12) {
                    Text("もう一度お願いします")
                        .font(.system(size: size.bodySize, weight: .bold))
                    Spacer()
                    Button("この文で残す") { recognizer.acceptUnclear() }
                        .font(.system(size: size.button, weight: .semibold))
                        .buttonStyle(BigButtonStyle(color: Palette.neutral, minHeight: 64))
                        .frame(width: 220)
                }
            case .error(let message):
                statusRow("exclamationmark.triangle.fill", "音声認識を使えません")
                Text(message)
                    .font(.system(size: size.bodySize, weight: .semibold))
            default:
                lastShownView
            }
        }
    }

    @ViewBuilder
    private var lastShownView: some View {
        switch lastShown {
        case .none:
            statusRow("hand.wave.fill", "はじめかた")
            Text("介助者は「聞き取り開始」を押して話してください。本人は「定型文」「はい」「いいえ」か、下の入力欄を使ってください。")
                .font(.system(size: size.bodySize))
                .foregroundStyle(.secondary)
        case .heard(let t):
            statusRow("ear.fill", "介助者")
            bigText(Text(t), confirmed: true)
        case .said(let t, let speaker):
            statusRow(speaker == .person ? "person.fill" : "keyboard", speaker.label)
            bigText(Text(t), confirmed: true)
        }
    }

    private func statusRow(_ icon: String, _ label: String, active: Bool = false) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .symbolEffect(.pulse, isActive: active)
            Text(label)
        }
        .font(.system(size: size.button, weight: .bold))
        .foregroundStyle(active ? Palette.stop : Color.primary)
    }

    private func bigText(_ text: Text, confirmed: Bool) -> some View {
        ScrollView {
            text
                .font(.system(size: size.display, weight: .bold))
                .foregroundStyle(confirmed ? Color.primary : Color.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .textSelection(.disabled)
        }
    }

    private static func highlight(_ s: String, _ range: NSRange?) -> AttributedString {
        var a = AttributedString(s)
        guard let range, let r = Range(range, in: s), let ar = Range(r, in: a) else { return a }
        a[ar].backgroundColor = .yellow
        a[ar].foregroundColor = .black
        return a
    }


    private var historyArea: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 8) {
                    if entries.isEmpty {
                        Text("まだ会話はありません")
                            .font(.system(size: size.bodySize))
                            .foregroundStyle(.secondary)
                            .padding()
                    }
                    ForEach(entries) { entry in
                        Button {
                            replay(entry)
                        } label: {
                            HistoryRow(entry: entry, size: size)
                        }
                        .buttonStyle(.plain)
                        .id(entry.persistentModelID)
                        .accessibilityHint(entry.imageData == nil ? "もう一度読み上げます" : "")
                    }
                }
                .padding(8)
            }
            .background(RoundedRectangle(cornerRadius: 16).stroke(Color(.separator), lineWidth: 1))
            .onChange(of: entries.count) { _, _ in
                if let last = entries.last {
                    withAnimation { proxy.scrollTo(last.persistentModelID, anchor: .bottom) }
                }
            }
            .onAppear {
                if let last = entries.last { proxy.scrollTo(last.persistentModelID, anchor: .bottom) }
            }
        }
    }


    private var controls: some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                Button {
                    toggleListening()
                } label: {
                    Label(micUnavailable ? "音声認識なし" : (recognizer.isListening ? "止める" : "聞き取り開始"),
                          systemImage: micUnavailable ? "mic.slash.fill" : (recognizer.isListening ? "stop.fill" : "mic.fill"))
                        .font(.system(size: size.button, weight: .bold))
                }
                .buttonStyle(BigButtonStyle(
                    color: micUnavailable ? Palette.neutral.opacity(0.5) : (recognizer.isListening ? Palette.stop : Palette.listen),
                    minHeight: 88))
                .layoutPriority(1)

                Button { say("はい", kind: .yesNo) } label: {
                    Label("はい", systemImage: "circle")
                        .font(.system(size: size.button + 4, weight: .bold))
                }
                .buttonStyle(BigButtonStyle(color: Palette.yes, minHeight: 88))

                Button { say("いいえ", kind: .yesNo) } label: {
                    Label("いいえ", systemImage: "xmark")
                        .font(.system(size: size.button + 4, weight: .bold))
                }
                .buttonStyle(BigButtonStyle(color: Palette.no, minHeight: 88))

                Button { showPhrases = true } label: {
                    Label("定型文", systemImage: "text.bubble.fill")
                        .font(.system(size: size.button, weight: .bold))
                }
                .buttonStyle(BigButtonStyle(color: Palette.neutral, minHeight: 88))

                Button { showDrawing = true } label: {
                    Label("手書き", systemImage: "pencil.tip")
                        .font(.system(size: size.button, weight: .bold))
                }
                .buttonStyle(BigButtonStyle(color: Palette.neutral, minHeight: 88))
            }

            HStack(spacing: 12) {
                Button {
                    inputSpeaker = inputSpeaker == .person ? .caregiver : .person
                } label: {
                    VStack(spacing: 2) {
                        Text("書く人").font(.system(size: size.button * 0.65))
                        Text(inputSpeaker.label).font(.system(size: size.button, weight: .bold))
                    }
                }
                .buttonStyle(BigButtonStyle(
                    color: inputSpeaker == .person ? Palette.speakerPerson : Palette.speakerCaregiver,
                    minHeight: 72))
                .frame(width: 130)
                .accessibilityLabel("書く人：\(inputSpeaker.label)。押すと切り替わります")

                TextField(inputSpeaker == .person ? "ここに文字を入力（本人）" : "ここに文字を入力（介助者）", text: $input)
                    .font(.system(size: size.bodySize))
                    .focused($inputFocused)
                    .submitLabel(.send)
                    .onSubmit { speakInput() }
                    .padding(.horizontal, 16)
                    .frame(minHeight: 72)
                    .background(RoundedRectangle(cornerRadius: 16).fill(Color(.secondarySystemBackground)))
                    .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color(.separator), lineWidth: 2))

                Button {
                    if synth.isSpeaking { synth.stop() } else { speakInput() }
                } label: {
                    Label(synth.isSpeaking ? "止める" : (inputSpeaker == .person ? "話す" : "見せる"),
                          systemImage: synth.isSpeaking ? "stop.fill" : (inputSpeaker == .person ? "speaker.wave.2.fill" : "eye.fill"))
                        .font(.system(size: size.button, weight: .bold))
                }
                .buttonStyle(BigButtonStyle(color: synth.isSpeaking ? Palette.stop : Palette.speak, minHeight: 72))
                .frame(width: 200)
            }
        }
    }


    private func toggleListening() {
        if micUnavailable {
            recognizer.refreshAvailability()
        } else if recognizer.isListening {
            recognizer.stop()
        } else {
            synth.stop()
            inputFocused = false
            Task { await recognizer.start() }
        }
    }

    private func speakInput() {
        let t = input
        input = ""
        inputFocused = false
        say(t, kind: .typed, speaker: inputSpeaker)
    }

    private func say(_ text: String, kind: EntryKind, speaker: Speaker = .person) {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        if recognizer.isListening { recognizer.cancel() }
        recognizer.reset()
        if speaker == .person {
            synth.speak(t, rate: Float(rate), voiceID: voiceID)
        } else {
            synth.stop()
        }
        addEntry(speaker, kind, t)
        lastShown = .said(t, speaker)
    }

    private func replay(_ entry: ConversationEntry) {
        guard entry.imageData == nil else { return }
        if recognizer.isListening { recognizer.cancel() }
        recognizer.reset()
        synth.speak(entry.text, rate: Float(rate), voiceID: voiceID)
    }

    private func addEntry(_ speaker: Speaker, _ kind: EntryKind, _ text: String, image: Data? = nil) {
        context.insert(ConversationEntry(speaker: speaker, kind: kind, text: text, imageData: image))
        try? context.save()
    }


    private func startEmergency() {
        recognizer.cancel()
        synth.stop()
        inputFocused = false
        emergencySerial += 1
        let serial = emergencySerial
        withAnimation { emergencyActive = true }
        emergencyCancelable = true
        if alarmEnabled { alarm.play(times: 3) }
        Task {
            try? await Task.sleep(for: .seconds(2))
            if serial == emergencySerial { emergencyCancelable = false }
        }
    }

    private func endEmergency() {
        emergencySerial += 1
        alarm.stop()
        withAnimation { emergencyActive = false }
        emergencyCancelable = false
    }
}

struct HistoryRow: View {
    let entry: ConversationEntry
    let size: TextSizeLevel

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(spacing: 4) {
                Text(entry.speaker.label)
                    .font(.system(size: size.button * 0.8, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(entry.speaker == .caregiver ? Palette.speakerCaregiver : Palette.speakerPerson))
                Text(entry.timestamp.formatted(date: .omitted, time: .shortened))
                    .font(.system(size: size.button * 0.7))
                    .foregroundStyle(.secondary)
            }
            .frame(width: 110)

            if let data = entry.imageData, let image = UIImage(data: data) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxHeight: 180)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color(.separator)))
                    .accessibilityLabel("手書き")
            } else {
                Text(entry.text)
                    .font(.system(size: size.bodySize, weight: .medium))
                    .foregroundStyle(Color.primary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color(.tertiarySystemBackground)))
        .contentShape(Rectangle())
    }
}

struct EmergencyOverlay: View {
    let cancelable: Bool
    let onCancel: () -> Void
    let onClose: () -> Void

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Palette.emergency.ignoresSafeArea()

            VStack(spacing: 32) {
                Spacer()
                Text("助けてください")
                    .font(.system(size: 120, weight: .heavy))
                    .minimumScaleFactor(0.3)
                    .lineLimit(1)
                Text("このボタンは119番通報ではありません。\n近くにいる人に知らせるためのものです。")
                    .font(.system(size: 30, weight: .bold))
                    .multilineTextAlignment(.center)
                Spacer()
                if !cancelable {
                    Button(action: onClose) {
                        Text("閉じる").font(.system(size: 32, weight: .bold))
                    }
                    .buttonStyle(BigButtonStyle(color: .black.opacity(0.6), minHeight: 88))
                    .frame(maxWidth: 400)
                }
            }
            .foregroundStyle(.white)
            .padding(40)

            if cancelable {
                Button(action: onCancel) {
                    Text("取り消す").font(.system(size: 30, weight: .heavy))
                }
                .buttonStyle(BigButtonStyle(color: .black.opacity(0.7), minHeight: 72))
                .frame(width: 200)
                .padding(16)
            }
        }
    }
}
