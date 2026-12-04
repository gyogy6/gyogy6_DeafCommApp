import Foundation
import SwiftData

enum SecureStore {
    private(set) static var isMemoryOnly = false

    static func makeContainer() -> ModelContainer {
        let schema = Schema([PhraseCategory.self, Phrase.self, ConversationEntry.self])
        do {
            let dir = try prepareDirectory()
            let config = ModelConfiguration(
                schema: schema,
                url: dir.appendingPathComponent("DeafComm.store"),
                allowsSave: true,
                cloudKitDatabase: .none
            )
            return try ModelContainer(for: schema, configurations: config)
        } catch {
            isMemoryOnly = true
            let memory = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
            do {
                return try ModelContainer(for: schema, configurations: memory)
            } catch {
                fatalError("保存領域を用意できませんでした: \(error)")
            }
        }
    }

    private static func prepareDirectory() throws -> URL {
        let fm = FileManager.default
        let base = try fm.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        var dir = base.appendingPathComponent("DeafComm", isDirectory: true)
        let protection: [FileAttributeKey: Any] = [.protectionKey: FileProtectionType.completeUnlessOpen]
        if !fm.fileExists(atPath: dir.path) {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true, attributes: protection)
        }
        try? fm.setAttributes(protection, ofItemAtPath: dir.path)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? dir.setResourceValues(values)
        return dir
    }

    @MainActor
    static func purgeOldEntries(_ context: ModelContext, days: Int) {
        guard days > 0 else { return }
        let cutoff = Date().addingTimeInterval(-Double(days) * 86_400)
        try? context.delete(model: ConversationEntry.self, where: #Predicate { $0.timestamp < cutoff })
        try? context.save()
    }
}
