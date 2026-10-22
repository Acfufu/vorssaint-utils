// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation
import Darwin

/// Gemini CLI saves per-response counters, not cumulative session counters.
/// Unknown fields (including prompts, replies and tool arguments) are skipped.
/// Both legacy JSON and current JSONL message revisions share this decoder.
struct GeminiReader: AgentHarnessReader {
    var provider: AgentProvider { .gemini }
    func parse(_ line: Data, state: inout AgentLogState, now: Date) -> [AgentLogEntry] {
        ((try? Self.records(line, jsonLines: false, since: .distantPast)) ?? []).map {
            .usage(key: $0.0, record: $0.1, billable: AgentBillable(tokens: $0.1.tokens))
        }
    }

    private struct Tokens: Decodable {
        var input: Int = 0
        var output: Int = 0
        var cached: Int = 0
        var thoughts: Int = 0
        var tool: Int = 0
        enum CodingKeys: String, CodingKey { case input, output, cached, thoughts, tool }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            input = try c.decodeIfPresent(Int.self, forKey: .input) ?? 0
            output = try c.decodeIfPresent(Int.self, forKey: .output) ?? 0
            cached = try c.decodeIfPresent(Int.self, forKey: .cached) ?? 0
            thoughts = try c.decodeIfPresent(Int.self, forKey: .thoughts) ?? 0
            tool = try c.decodeIfPresent(Int.self, forKey: .tool) ?? 0
        }
        var normalized: AgentTokens? {
            guard [input, output, cached, thoughts, tool].allSatisfy({ (0...1_000_000_000).contains($0) }), cached <= input else { return nil }
            return AgentTokens(input: input - cached + tool, cacheRead: cached,
                               output: output + thoughts, reasoning: thoughts)
        }
    }
    private struct Message: Decodable {
        let id: String?
        var type: String?
        var timestamp: String?
        var model: String?
        var tokens: Tokens?
        var updates: [Message]?
    }
    private struct Session: Decodable {
        let sessionId: String
        let projectHash: String?
        let directories: [String]?
        let messages: [Message]?
    }
    private struct Line: Decodable {
        let sessionId: String?
        let projectHash: String?
        let directories: [String]?
        let patch: Message?
        let message: Message
        enum CodingKeys: String, CodingKey { case sessionId, projectHash, directories; case patch = "$patch" }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            sessionId = try c.decodeIfPresent(String.self, forKey: .sessionId)
            projectHash = try c.decodeIfPresent(String.self, forKey: .projectHash)
            directories = try c.decodeIfPresent([String].self, forKey: .directories)
            patch = try c.decodeIfPresent(Message.self, forKey: .patch)
            message = try Message(from: decoder)
        }
    }

    static func records(_ data: Data, jsonLines: Bool, since: Date) throws -> [(String, AgentUsageRecord)] {
        let decoder = JSONDecoder()
        var session = "", project = ""
        var messages: [String: Message] = [:]
        if !jsonLines {
            let value = try decoder.decode(Session.self, from: data)
            session = value.sessionId
            project = value.directories?.first.map { URL(fileURLWithPath: $0).lastPathComponent } ?? ""
            for message in value.messages ?? [] { if let id = message.id { messages[id] = message } }
        } else {
            // A trailing partial write has not committed yet. Replayed message
            // IDs and token patches replace their prior revision, never add it.
            let lines = data.split(separator: 0x0A, omittingEmptySubsequences: true)
            for (index, bytes) in lines.enumerated() {
                guard bytes.count < 8 << 20 else { throw CocoaError(.fileReadTooLarge) }
                guard let line = try? decoder.decode(Line.self, from: Data(bytes)) else {
                    if index == lines.count - 1 && data.last != 0x0A { break }
                    throw CocoaError(.fileReadCorruptFile)
                }
                if let id = line.sessionId { session = id }
                if let directory = line.directories?.first { project = URL(fileURLWithPath: directory).lastPathComponent }
                let revisions = line.patch.map { $0.updates ?? [$0] } ?? [line.message]
                for message in revisions {
                    guard let id = message.id else { continue }
                    if var previous = messages[id], line.patch != nil {
                        previous.tokens = message.tokens ?? previous.tokens
                        previous.model = message.model ?? previous.model
                        previous.timestamp = message.timestamp ?? previous.timestamp
                        previous.type = message.type ?? previous.type
                        messages[id] = previous
                    } else { messages[id] = message }
                }
            }
        }
        guard !session.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
        return try messages.compactMap { id, message in
            if message.type == "gemini", let raw = message.tokens, raw.normalized == nil {
                throw CocoaError(.fileReadCorruptFile)
            }
            guard message.type == "gemini", let tokens = message.tokens?.normalized, tokens.total > 0,
                  let stamp = message.timestamp, let date = AgentLogParser.timestamp(stamp), date >= since else { return nil }
            let model = message.model ?? ""
            let priced = AgentPricing.cost(AgentBillable(tokens: tokens), model: model)
            let key = "gemini:\(session):\(id)"
            var record = AgentUsageRecord(provider: .gemini, date: date, model: model,
                project: project, session: session, tokens: tokens, cost: priced.cost, savings: priced.savings)
            record.sourceID = key
            return (key, record)
        }
    }

    /// Confined to the connection service's queue. Unchanged files are not
    /// decoded again; replacement/rewrite replaces the file's entire reading.
    final class Scanner {
        private struct Cached {
            let modified: Date
            let size: Int
            let inode: UInt64
            let records: [(String, AgentUsageRecord)]
        }
        private var cache: [String: Cached] = [:]
        func read(root: URL, now: Date = Date(), shouldContinue: () -> Bool = { true })
            -> (records: [AgentUsageRecord], status: AgentConnectionStatus) {
            var status = AgentConnectionStatus(id: "gemini", health: .notFound, location: root.path, checkedAt: now)
            guard shouldContinue() else { return ([], status) }
            let tmp = root.appendingPathComponent("tmp", isDirectory: true)
            guard FileManager.default.fileExists(atPath: tmp.path) else { cache.removeAll(); return ([], status) }
            do {
                let projects = try FileManager.default.contentsOfDirectory(at: tmp, includingPropertiesForKeys: nil)
                var paths = Set<String>()
                var failed = false
                var latest: Date?
                for project in projects.prefix(4096) {
                    guard shouldContinue() else { return ([], status) }
                    let chats = project.appendingPathComponent("chats", isDirectory: true)
                    guard FileManager.default.fileExists(atPath: chats.path) else { continue }
                    let files = try FileManager.default.contentsOfDirectory(at: chats, includingPropertiesForKeys: nil)
                    for file in files where file.lastPathComponent.hasPrefix("session-") && ["json", "jsonl"].contains(file.pathExtension) {
                        guard shouldContinue() else { return ([], status) }
                        paths.insert(file.path)
                        do {
                            let attr = try FileManager.default.attributesOfItem(atPath: file.path)
                            guard attr[.type] as? FileAttributeType == .typeRegular,
                                  let modified = attr[.modificationDate] as? Date,
                                  let size = attr[.size] as? Int, size <= 32 << 20 else { failed = true; continue }
                            let inode = (attr[.systemFileNumber] as? NSNumber)?.uint64Value ?? 0
                            latest = max(latest ?? .distantPast, modified)
                            if let old = cache[file.path], old.modified == modified, old.size == size, old.inode == inode { continue }
                            let handle = try FileHandle(forReadingFrom: file)
                            defer { try? handle.close() }
                            let data = try handle.read(upToCount: (32 << 20) + 1) ?? Data()
                            guard data.count <= 32 << 20 else { failed = true; continue }
                            let records = try GeminiReader.records(data, jsonLines: file.pathExtension == "jsonl",
                                                                  since: now.addingTimeInterval(-91 * 86_400))
                            cache[file.path] = Cached(modified: modified, size: size, inode: inode, records: records)
                        } catch { failed = true }
                    }
                }
                cache = cache.filter { paths.contains($0.key) }
                // Prefer the newest revision when legacy and migrated sessions
                // coexist. Stable native IDs also collapse copied history.
                var unique: [String: AgentUsageRecord] = [:]
                for value in cache.values.sorted(by: { $0.modified < $1.modified }) {
                    for (key, record) in value.records { unique[key] = record }
                }
                let records = unique.values.filter { $0.date >= now.addingTimeInterval(-91 * 86_400) }
                status.health = failed ? .unreadable : records.isEmpty ? .noData : .ready
                status.records = records.count
                status.updatedAt = latest
                return (records.sorted { $0.date == $1.date ? $0.sourceID < $1.sourceID : $0.date < $1.date }, status)
            } catch {
                status.health = .unreadable
                var retained: [String: AgentUsageRecord] = [:]
                for value in cache.values { for (key, record) in value.records { retained[key] = record } }
                return (retained.values.sorted { $0.date < $1.date }, status)
            }
        }
    }
}
