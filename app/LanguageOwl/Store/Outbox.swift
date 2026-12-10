import Foundation

protocol RemoteWriter {
    /// Create or update the file at a repository path. Must throw unless the server confirms the write.
    func put(path: String, data: Data) async throws
}

struct OutboxEntry: Codable, Equatable {
    var path: String
    var data: Data
    var queuedAt: String
    var attempts: Int = 0
    var nextTry: Date?
}

/// Answers wait here until the server confirms the write. The queue is a file, so it survives a restart.
final class Outbox {
    private let store: LocalStore
    private static let file = "outbox.json"
    private(set) var entries: [OutboxEntry]

    init(store: LocalStore) {
        self.store = store
        self.entries = store.read([OutboxEntry].self, Self.file) ?? []
    }

    private func save() { store.write(entries, Self.file) }

    /// One entry per path: a newer version of the same file replaces the older one and moves to the back of the
    /// queue, so a file is always sent after anything queued before it (images go before the answers file that
    /// names them).
    func enqueue(path: String, data: Data, now: Date = Date()) {
        var entry = OutboxEntry(path: path, data: data, queuedAt: DayClock.timestamp(now))
        if let i = entries.firstIndex(where: { $0.path == path }) {
            entry.queuedAt = entries[i].queuedAt
            entries.remove(at: i)
        }
        entries.append(entry)
        save()
    }

    /// Sends every entry that is due. An entry is removed only after the write is confirmed, and only if
    /// it was not replaced by a newer version while the write was in flight.
    @discardableResult
    func flush(using writer: RemoteWriter, now: Date = Date(), force: Bool = false) async -> Int {
        var confirmed = 0
        for entry in entries {
            if !force, let t = entry.nextTry, t > now { continue }
            do {
                try await writer.put(path: entry.path, data: entry.data)
                if let i = entries.firstIndex(where: { $0.path == entry.path }), entries[i].data == entry.data {
                    entries.remove(at: i)
                }
                confirmed += 1
            } catch {
                if let i = entries.firstIndex(where: { $0.path == entry.path }) {
                    entries[i].attempts += 1
                    let delay = min(3600.0, 30.0 * pow(2.0, Double(min(entries[i].attempts, 8))))
                    entries[i].nextTry = now.addingTimeInterval(delay)
                }
            }
            save()
        }
        return confirmed
    }

    var isEmpty: Bool { entries.isEmpty }

    func removeAll() { entries.removeAll(); save() }
}
