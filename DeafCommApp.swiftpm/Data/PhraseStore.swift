import Foundation
import SwiftData

@MainActor
enum PhraseStore {
    static func seedIfNeeded(_ context: ModelContext) {
        let count = (try? context.fetchCount(FetchDescriptor<PhraseCategory>())) ?? 0
        guard count == 0 else { return }
        for (ci, group) in DefaultPhrases.all.enumerated() {
            let category = PhraseCategory(name: group.name, order: ci)
            context.insert(category)
            for (pi, text) in group.phrases.enumerated() {
                let phrase = Phrase(text: text, order: pi)
                context.insert(phrase)
                phrase.category = category
            }
        }
        try? context.save()
    }
}

enum DefaultPhrases {
    struct Group {
        let name: String
        let phrases: [String]
    }

    static let all: [Group] = [
        Group(name: "あいさつ", phrases: [
            "おはようございます", "こんにちは", "ありがとう", "おやすみなさい"
        ]),
        Group(name: "体調・痛み", phrases: [
            "体調はどうですか", "痛いところはありますか", "頭が痛い", "お腹が痛い",
            "寒い", "暑い", "眠い", "気分が悪い"
        ]),
        Group(name: "食事・飲み物", phrases: [
            "ごはんを食べますか", "お水を飲みますか", "おいしい", "もういりません", "お茶を飲みたい"
        ]),
        Group(name: "トイレ・着替え", phrases: [
            "トイレに行きたい", "着替えたい", "お風呂に入りたい", "手伝ってください"
        ]),
        Group(name: "予定・外出", phrases: [
            "今日の予定はありますか", "外に出ますか", "少し待ってください", "何時ですか"
        ]),
        Group(name: "困った・助けて", phrases: [
            "助けてください", "わかりません", "もう一度ゆっくり話してください", "大丈夫です", "紙に書いてください"
        ]),
        Group(name: "はい・いいえ", phrases: [
            "はい", "いいえ", "わかりません"
        ])
    ]
}
