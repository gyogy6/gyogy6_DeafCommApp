import SwiftUI

enum SettingsKey {
    static let textSize = "textSize"
    static let speechRate = "speechRate"
    static let voiceID = "voiceID"
    static let alarmEnabled = "alarmEnabled"
    static let historyDays = "historyDays"
}

enum TextSizeLevel: Int, CaseIterable, Identifiable {
    case large = 0, xlarge = 1, largest = 2

    var id: Int { rawValue }
    var label: String { ["大", "特大", "最大"][rawValue] }
    var display: CGFloat { [40, 52, 68][rawValue] }
    var bodySize: CGFloat { [26, 32, 40][rawValue] }
    var button: CGFloat { [22, 26, 30][rawValue] }

    static func from(_ raw: Int) -> TextSizeLevel { TextSizeLevel(rawValue: raw) ?? .xlarge }
}

enum Palette {
    static let listen = Color(red: 0.05, green: 0.33, blue: 0.72)
    static let stop = Color(red: 0.72, green: 0.08, blue: 0.08)
    static let yes = Color(red: 0.05, green: 0.42, blue: 0.20)
    static let no = Color(red: 0.66, green: 0.28, blue: 0.00)
    static let speak = Color(red: 0.34, green: 0.18, blue: 0.58)
    static let neutral = Color(red: 0.24, green: 0.25, blue: 0.30)
    static let emergency = Color(red: 0.80, green: 0.00, blue: 0.00)
    static let speakerCaregiver = Color(red: 0.05, green: 0.33, blue: 0.72)
    static let speakerPerson = Color(red: 0.34, green: 0.18, blue: 0.58)
}

struct BigButtonStyle: ButtonStyle {
    var color: Color
    var minHeight: CGFloat = 72

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .multilineTextAlignment(.center)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: minHeight)
            .foregroundStyle(.white)
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(color.opacity(configuration.isPressed ? 0.55 : 1))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .stroke(Color.primary, lineWidth: configuration.isPressed ? 5 : 0)
            )
            .contentShape(RoundedRectangle(cornerRadius: 16))
    }
}
