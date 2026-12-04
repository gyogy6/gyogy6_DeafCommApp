import SwiftUI
import SwiftData

struct PhraseListView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \PhraseCategory.order) private var categories: [PhraseCategory]
    @AppStorage(SettingsKey.textSize) private var sizeRaw = TextSizeLevel.xlarge.rawValue

    let onPick: (String) -> Void

    @State private var selectedID: PersistentIdentifier?
    @State private var editing = false

    @State private var promptTitle = ""
    @State private var promptText = ""
    @State private var promptShown = false
    @State private var promptApply: ((String) -> Void)?

    @State private var phraseToDelete: Phrase?
    @State private var categoryToDelete: PhraseCategory?

    private var size: TextSizeLevel { TextSizeLevel.from(sizeRaw) }

    private var selected: PhraseCategory? {
        categories.first { $0.persistentModelID == selectedID } ?? categories.first
    }

    var body: some View {
        VStack(spacing: 12) {
            header
            categoryTabs
            if editing { categoryEditBar }
            ScrollView(.vertical) {
                if editing { editList } else { phraseGrid }
            }
        }
        .padding(16)
        .background(Color(.systemBackground))
        .alert(promptTitle, isPresented: $promptShown) {
            TextField("文字", text: $promptText)
            Button("保存") {
                let t = promptText.trimmingCharacters(in: .whitespacesAndNewlines)
                if !t.isEmpty { promptApply?(t); try? context.save() }
                promptApply = nil
            }
            Button("やめる", role: .cancel) { promptApply = nil }
        }
        .confirmationDialog("この定型文を消しますか", isPresented: Binding(
            get: { phraseToDelete != nil }, set: { if !$0 { phraseToDelete = nil } }
        ), titleVisibility: .visible) {
            Button("消す", role: .destructive) {
                if let p = phraseToDelete { deletePhrase(p) }
                phraseToDelete = nil
            }
        } message: {
            Text(phraseToDelete?.text ?? "")
        }
        .confirmationDialog("このカテゴリと中の定型文をすべて消しますか", isPresented: Binding(
            get: { categoryToDelete != nil }, set: { if !$0 { categoryToDelete = nil } }
        ), titleVisibility: .visible) {
            Button("消す", role: .destructive) {
                if let c = categoryToDelete { deleteCategory(c) }
                categoryToDelete = nil
            }
        } message: {
            Text(categoryToDelete?.name ?? "")
        }
    }


    private var header: some View {
        HStack(spacing: 12) {
            Button { dismiss() } label: {
                Label("会話にもどる", systemImage: "chevron.backward")
                    .font(.system(size: size.button, weight: .bold))
            }
            .buttonStyle(BigButtonStyle(color: Palette.neutral, minHeight: 64))
            .frame(width: 260)

            Spacer()
            Text("定型文").font(.system(size: size.button + 4, weight: .bold))
            Spacer()

            Button { editing.toggle() } label: {
                Label(editing ? "編集を終わる" : "編集する", systemImage: editing ? "checkmark" : "pencil")
                    .font(.system(size: size.button, weight: .bold))
            }
            .buttonStyle(BigButtonStyle(color: editing ? Palette.yes : Palette.neutral, minHeight: 64))
            .frame(width: 260)
        }
    }

    private var categoryTabs: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(categories) { c in
                    let isOn = c.persistentModelID == selected?.persistentModelID
                    Button { selectedID = c.persistentModelID } label: {
                        Text(isOn ? "● \(c.name)" : c.name)
                            .font(.system(size: size.button, weight: isOn ? .bold : .regular))
                            .padding(.horizontal, 18)
                            .frame(minHeight: 64)
                            .foregroundStyle(isOn ? Color.white : Color.primary)
                            .background(RoundedRectangle(cornerRadius: 14).fill(isOn ? Palette.listen : Color(.secondarySystemBackground)))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                }
                if editing {
                    Button { addCategory() } label: {
                        Label("カテゴリを追加", systemImage: "plus")
                            .font(.system(size: size.button, weight: .semibold))
                            .padding(.horizontal, 18)
                            .frame(minHeight: 64)
                            .background(RoundedRectangle(cornerRadius: 14).stroke(Color.primary, lineWidth: 2))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var categoryEditBar: some View {
        HStack(spacing: 12) {
            Button("文を追加") { addPhrase() }
                .buttonStyle(BigButtonStyle(color: Palette.yes, minHeight: 64))
            Button("カテゴリ名を変える") { renameCategory() }
                .buttonStyle(BigButtonStyle(color: Palette.neutral, minHeight: 64))
            Button("カテゴリを左へ") { moveCategory(by: -1) }
                .buttonStyle(BigButtonStyle(color: Palette.neutral, minHeight: 64))
            Button("カテゴリを右へ") { moveCategory(by: 1) }
                .buttonStyle(BigButtonStyle(color: Palette.neutral, minHeight: 64))
            Button("カテゴリを消す") { categoryToDelete = selected }
                .buttonStyle(BigButtonStyle(color: Palette.stop, minHeight: 64))
        }
        .font(.system(size: size.button * 0.85, weight: .semibold))
        .disabled(selected == nil)
    }


    private var phraseGrid: some View {
        let phrases = selected?.sortedPhrases ?? []
        return LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
            ForEach(phrases) { p in
                Button { onPick(p.text) } label: {
                    Text(p.text)
                        .font(.system(size: size.button + 4, weight: .bold))
                        .minimumScaleFactor(0.6)
                }
                .buttonStyle(BigButtonStyle(color: Palette.speak, minHeight: 110))
            }
        }
        .padding(.vertical, 4)
    }

    private var editList: some View {
        let phrases = selected?.sortedPhrases ?? []
        return VStack(spacing: 10) {
            ForEach(Array(phrases.enumerated()), id: \.element.persistentModelID) { index, p in
                HStack(spacing: 10) {
                    Text(p.text)
                        .font(.system(size: size.bodySize, weight: .semibold))
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Button("直す") { editPhrase(p) }
                        .buttonStyle(BigButtonStyle(color: Palette.neutral, minHeight: 64)).frame(width: 110)
                    Button("上へ") { movePhrase(p, by: -1) }
                        .buttonStyle(BigButtonStyle(color: Palette.neutral, minHeight: 64)).frame(width: 110)
                        .disabled(index == 0)
                    Button("下へ") { movePhrase(p, by: 1) }
                        .buttonStyle(BigButtonStyle(color: Palette.neutral, minHeight: 64)).frame(width: 110)
                        .disabled(index == phrases.count - 1)
                    Button("消す") { phraseToDelete = p }
                        .buttonStyle(BigButtonStyle(color: Palette.stop, minHeight: 64)).frame(width: 110)
                }
                .font(.system(size: size.button * 0.85, weight: .semibold))
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 12).fill(Color(.secondarySystemBackground)))
            }
            if phrases.isEmpty {
                Text("このカテゴリには文がありません。「文を追加」を押してください。")
                    .font(.system(size: size.bodySize))
                    .foregroundStyle(.secondary)
                    .padding()
            }
        }
    }


    private func ask(_ title: String, initial: String = "", apply: @escaping (String) -> Void) {
        promptTitle = title
        promptText = initial
        promptApply = apply
        promptShown = true
    }

    private func addPhrase() {
        guard let c = selected else { return }
        ask("「\(c.name)」に文を追加") { text in
            let next = (c.phrases.map(\.order).max() ?? -1) + 1
            let p = Phrase(text: text, order: next)
            context.insert(p)
            p.category = c
        }
    }

    private func editPhrase(_ p: Phrase) {
        ask("文を直す", initial: p.text) { p.text = $0 }
    }

    private func movePhrase(_ p: Phrase, by delta: Int) {
        guard let c = selected else { return }
        var list = c.sortedPhrases
        guard let i = list.firstIndex(where: { $0.persistentModelID == p.persistentModelID }) else { return }
        let j = i + delta
        guard list.indices.contains(j) else { return }
        list.swapAt(i, j)
        for (k, x) in list.enumerated() { x.order = k }
        try? context.save()
    }

    private func deletePhrase(_ p: Phrase) {
        context.delete(p)
        try? context.save()
    }

    private func addCategory() {
        ask("カテゴリを追加") { name in
            let next = (categories.map(\.order).max() ?? -1) + 1
            let c = PhraseCategory(name: name, order: next)
            context.insert(c)
            selectedID = c.persistentModelID
        }
    }

    private func renameCategory() {
        guard let c = selected else { return }
        ask("カテゴリ名を変える", initial: c.name) { c.name = $0 }
    }

    private func moveCategory(by delta: Int) {
        guard let c = selected else { return }
        var list = categories
        guard let i = list.firstIndex(where: { $0.persistentModelID == c.persistentModelID }) else { return }
        let j = i + delta
        guard list.indices.contains(j) else { return }
        list.swapAt(i, j)
        for (k, x) in list.enumerated() { x.order = k }
        try? context.save()
    }

    private func deleteCategory(_ c: PhraseCategory) {
        context.delete(c)
        selectedID = nil
        try? context.save()
    }
}
