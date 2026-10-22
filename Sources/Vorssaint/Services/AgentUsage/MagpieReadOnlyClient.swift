// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// Only public, read-only loopback endpoints. Quotas use the gateway's kept
/// snapshot so opening the island never asks a vendor to refresh an account.
final class MagpieReadOnlyClient: NSObject, URLSessionTaskDelegate {
    enum Failure: Error { case unauthorized, offline, invalid }
    private struct Page: Decodable {
        let Rows: [MagpieUsageReading.Request]
        let Total: Int
        enum CodingKeys: String, CodingKey { case Rows = "rows", Total = "total" }
    }
    private struct Quotas: Decodable {
        let object: String
        var data: [MagpieUsageReading.Quota]
    }
    private lazy var session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 5
        configuration.timeoutIntervalForResource = 30
        configuration.httpCookieStorage = nil
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: configuration, delegate: self, delegateQueue: nil)
    }()

    static func endpoint(port: String) -> URL? {
        guard let number = Int(port), (1...65535).contains(number) else { return nil }
        return URL(string: "http://127.0.0.1:\(number)")
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }

    func read(base: URL, using injected: URLSession? = nil, now: Date = Date()) async -> MagpieUsageReading {
        let transport = injected ?? session
        async let summary = result(MagpieUsageReading.Totals.self, base: base,
                                   path: "/v1/magpie/usage?period=today", session: transport)
        async let requests = result(Page.self, base: base,
                                    path: "/v1/magpie/usage/requests?period=today&limit=20&offset=0", session: transport)
        async let quotas = result(Quotas.self, base: base,
                                 path: "/v1/magpie/quotas?kept=1", session: transport)
        let (s, r, q) = await (summary, requests, quotas)
        let totals = try? s.get()
        let page = try? r.get()
        var cards = (try? q.get())?.data ?? []
        for index in cards.indices { cards[index].index = index }
        return MagpieUsageReading(totals: totals, requests: page?.Rows ?? [], requestCount: page?.Total,
            quotas: cards, checkedAt: now, summaryHealth: health(s), requestsHealth: health(r), quotasHealth: health(q),
            summaryUpdatedAt: totals == nil ? nil : now,
            requestsUpdatedAt: page == nil ? nil : now,
            quotasUpdatedAt: (try? q.get()) == nil ? nil : now)
    }

    private func health<T>(_ result: Result<T, Failure>) -> AgentConnectionHealth {
        switch result {
        case .success: return .ready
        case .failure(.unauthorized): return .unauthorized
        case .failure(.offline): return .offline
        case .failure(.invalid): return .invalid
        }
    }

    private func result<T: Decodable>(_ type: T.Type, base: URL, path: String,
                                      session injected: URLSession?) async -> Result<T, Failure> {
        guard base.scheme == "http", base.host == "127.0.0.1", base.user == nil, base.password == nil,
              let url = URL(string: path, relativeTo: base)?.absoluteURL else { return .failure(.invalid) }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        // The public ledger can rebuild its native-session index on a cold
        // read. Give that endpoint a bounded longer wait than cached counters.
        request.timeoutInterval = path.contains("/usage/requests?") ? 25 : 5
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        do {
            let (data, response) = try await (injected ?? session).data(for: request)
            guard let http = response as? HTTPURLResponse else { return .failure(.invalid) }
            if [401, 403].contains(http.statusCode) { return .failure(.unauthorized) }
            guard http.statusCode == 200, data.count <= 4 << 20 else { return .failure(.invalid) }
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .custom { decoder in
                let stamp = try decoder.singleValueContainer().decode(String.self)
                guard let value = AgentLogParser.timestamp(stamp) else { throw Failure.invalid }
                return value
            }
            let value = try decoder.decode(T.self, from: data)
            if let totals = value as? MagpieUsageReading.Totals,
               ![totals.calls, totals.input, totals.output, totals.cacheRead, totals.cacheWrite, totals.unpriced]
                .allSatisfy({ (0...1_000_000_000_000).contains($0) }) { return .failure(.invalid) }
            if let totals = value as? MagpieUsageReading.Totals, !totals.cost.isFinite || totals.cost < 0 { return .failure(.invalid) }
            if let page = value as? Page, page.Rows.count > 100 || page.Total < 0 { return .failure(.invalid) }
            if let page = value as? Page, page.Rows.contains(where: { row in
                ![row.input, row.output, row.cacheRead, row.cacheWrite].allSatisfy { (0...1_000_000_000_000).contains($0) }
                    || row.cost.map { !$0.isFinite || $0 < 0 } == true
            }) { return .failure(.invalid) }
            if let cards = value as? Quotas, cards.object != "list" || cards.data.count > 1000 { return .failure(.invalid) }
            if let cards = value as? Quotas, cards.data.flatMap(\.windows).contains(where: {
                !$0.used.isFinite || !$0.remaining.isFinite || !(0...100).contains($0.used) || !(0...100).contains($0.remaining)
            }) { return .failure(.invalid) }
            return .success(value)
        } catch is DecodingError { return .failure(.invalid) }
        catch Failure.invalid { return .failure(.invalid) }
        catch { return .failure(.offline) }
    }
}
