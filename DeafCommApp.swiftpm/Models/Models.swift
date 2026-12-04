import Foundation
import SwiftData

@Model
final class PhraseCategory {
    var name: String
    var order: Int
    @Relationship(deleteRule: .cascade, inverse: \Phrase.category)
    var phrases: [Phrase]

    init(name: String, order: Int) {
        self.name = name
        self.order = order
        self.phrases = []
    }

    var sortedPhrases: [Phrase] { phrases.sorted { $0.order < $1.order } }
}

@Model
final class Phrase {
    var text: String
    var order: Int
    var createdAt: Date
    var category: PhraseCategory?

    init(text: String, order: Int) {
        self.text = text
        self.order = order
        self.createdAt = Date()
    }
}

enum Speaker: String {
    case caregiver
    case person

    var label: String {
        switch self {
        case .caregiver: return "介助者"
        case .person: return "本人"
        }
    }
}

enum EntryKind: String {
    case recognized, typed, phrase, yesNo, handwriting
}

@Model
final class ConversationEntry {
    var timestamp: Date
    var speakerRaw: String
    var kindRaw: String
    var text: String
    @Attribute(.externalStorage) var imageData: Data?

    init(speaker: Speaker, kind: EntryKind, text: String, imageData: Data? = nil) {
        self.timestamp = Date()
        self.speakerRaw = speaker.rawValue
        self.kindRaw = kind.rawValue
        self.text = text
        self.imageData = imageData
    }

    var speaker: Speaker { Speaker(rawValue: speakerRaw) ?? .person }
    var kind: EntryKind { EntryKind(rawValue: kindRaw) ?? .typed }
}
