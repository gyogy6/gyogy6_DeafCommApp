import SwiftUI
import SwiftData
import Speech
import AVFoundation

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    @ObservedObject var synth: SpeechSynthesizer
    @ObservedObject var recognizer: SpeechRecognizer

    @AppStorage(SettingsKey.textSize) private var sizeRaw = TextSizeLevel.xlarge.rawValue
    @AppStorage(SettingsKey.speechRate) private var rate: Double = 0.5
    @AppStorage(SettingsKey.voiceID) private var voiceID = ""
    @AppStorage(SettingsKey.alarmEnabled) private var alarmEnabled = true
    @AppStorage(SettingsKey.historyDays) private var historyDays = 0

    @State private var confirmClear = false
    @State private var voices: [AVSpeechSynthesisVoice] = []

    var body: some View {
        NavigationStack {
            Form {
                Section("文字の大きさ") {
                    Picker("文字の大きさ", selection: $sizeRaw) {
                        ForEach(TextSizeLevel.allCases) { Text($0.label).tag($0.rawValue) }
                    }
                    .pickerStyle(.segmented)
                    .frame(minHeight: 64)
                }

                Section("読み上げ") {
                    HStack {
                        Text("速さ")
                        Slider(value: $rate, in: 0.45...0.55, step: 0.01)
                        Text(String(format: "%.2f", rate)).monospacedDigit()
                    }
                    Picker("声", selection: $voiceID) {
                        Text("標準（日本語）").tag("")
                        ForEach(voices, id: \.identifier) { v in
                            Text(voiceLabel(v)).tag(v.identifier)
                        }
                    }
                    Button("読み上げテスト：「ごはん、食べましたか」") {
                        synth.speak("ごはん、食べましたか", rate: Float(rate), voiceID: voiceID)
                    }
                    .frame(minHeight: 64)
                }

                Section {
                    Toggle("アラーム音を鳴らす", isOn: $alarmEnabled)
                        .frame(minHeight: 64)
                } header: {
                    Text("緊急ボタン")
                } footer: {
                    Text("このボタンは119番通報ではありません。近くにいる人に知らせるためのものです。近くに誰もいないときは役に立ちません。アラームの大きさはiPadの音量で決まります。")
                }

                Section("音声データの状態") {
                    LabeledContent("オフライン音声認識（日本語）", value: recognizer.onDeviceSupported ? "使える" : "使えない")
                    LabeledContent("音声認識の許可", value: speechAuthLabel)
                    LabeledContent("マイクの許可", value: micLabel)
                    LabeledContent("日本語の声", value: voices.isEmpty ? "なし（ダウンロードが必要）" : "\(voices.count)種類")
                    if let message = recognizer.availabilityMessage {
                        Text(message).foregroundStyle(.orange)
                    }
                    Button("もう一度確かめる") { refresh() }
                        .frame(minHeight: 64)
                }

                Section("はじめに（インターネットがある場所で1回だけ）") {
                    Text("1. まず上の「音声データの状態」を見る。「使える」「○種類」なら準備はいりません。")
                    Text("2. オフライン音声認識が「使えない」とき：設定アプリ上の検索欄に「音声入力」と入れ、出てきた項目をオンにして、日本語のデータが入るのを待つ。")
                    Text("3. 日本語の声が「なし」のとき：設定アプリの検索欄に「声」と入れ、日本語の声をダウンロードする。")
                    Text("4. このアプリで「聞き取り開始」と「読み上げテスト」を試す。そのあとは機内モードでも使えます。")
                }

                Section("使い方") {
                    Text("介助者：「聞き取り開始」を押して、iPadから50cmくらいの所で、ゆっくりはっきり話す。")
                    Text("本人：「定型文」「はい」「いいえ」を押すか、入力欄に打って「話す」を押す。")
                    Text("履歴の文を押すと、もう一度読み上げます。")
                }

                Section {
                    Picker("会話を残す期間", selection: $historyDays) {
                        Text("期限なし").tag(0)
                        Text("1日").tag(1)
                        Text("7日").tag(7)
                        Text("30日").tag(30)
                    }
                    .frame(minHeight: 64)
                    Button("履歴をすべて消す", role: .destructive) { confirmClear = true }
                        .frame(minHeight: 64)
                } header: {
                    Text("会話の記録とプライバシー")
                } footer: {
                    Text(SecureStore.isMemoryOnly
                         ? "保存場所を用意できなかったため、今は記録をメモリ上だけに置いています。アプリを閉じると消えます。"
                         : "声・会話・手書きは、このiPadの中だけに保存します。インターネット・iCloudへは送らず、iCloudやパソコンへのバックアップにも入りません。iPadを初期化・紛失すると記録は戻せません。他社製キーボードはこのアプリでは使えません。")
                }
            }
            .navigationTitle("設定")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("閉じる") { dismiss() }
                }
            }
            .confirmationDialog("会話の履歴をすべて消します。元に戻せません。", isPresented: $confirmClear, titleVisibility: .visible) {
                Button("すべて消す", role: .destructive) {
                    try? context.delete(model: ConversationEntry.self)
                    try? context.save()
                }
            }
            .onAppear { refresh() }
        }
    }

    private func refresh() {
        voices = SpeechSynthesizer.japaneseVoices()
        recognizer.refreshAvailability()
    }

    private func voiceLabel(_ v: AVSpeechSynthesisVoice) -> String {
        switch v.quality {
        case .premium: return "\(v.name)（最高品質）"
        case .enhanced: return "\(v.name)（高品質）"
        default: return v.name
        }
    }

    private var speechAuthLabel: String {
        switch SFSpeechRecognizer.authorizationStatus() {
        case .authorized: return "許可済み"
        case .denied: return "許可されていない"
        case .restricted: return "制限されている"
        case .notDetermined: return "まだ聞いていない"
        @unknown default: return "不明"
        }
    }

    private var micLabel: String {
        switch AVAudioApplication.shared.recordPermission {
        case .granted: return "許可済み"
        case .denied: return "許可されていない"
        case .undetermined: return "まだ聞いていない"
        @unknown default: return "不明"
        }
    }
}
