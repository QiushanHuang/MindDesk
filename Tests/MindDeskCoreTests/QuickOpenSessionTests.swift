import Foundation
import XCTest
@testable import MindDeskCore

final class QuickOpenSessionTests: XCTestCase {
    private func exampleRecords() -> [QuickOpenRecord] {
        let types: [QuickOpenRecordKind] = [.snippet, .webCard, .resource, .workspace]
        let names = ["Cafe\u{301}", "地图", "Team", "Search", "PLAN", "👩‍💻", "实验计划"]
        return (0..<160).map { index in
            QuickOpenRecord(
                id: "\(index)", kind: types[index % types.count],
                title: "\(names[index % names.count]) \(index)", subtitle: "Report \(index)-Research",
                location: "HiddenLocation", relatedSearchTerms: index % 3 == 0 ? ["LINKED Task", "Canvas"] : []
            )
        }
    }

    func testEditsFiltersUnicodeAndBacktrackingMatchIndependentFullRanking() {
        let records = exampleRecords()
        var session = QuickOpenIndex.Session(records: records)
        let queries = ["", "r", "R", "re", "rese", "research", "research 1", "research 12", "research 1",
                       "ta", "task", "TASK team", "a", "a 1", "😀", "👩", "👩‍💻", "cafe", "CAFÉ", "cafe\u{301}  ",
                       "实", "实验", "实验计划", "实验计划\nlinked", "地图", "hiddenlocation", "  ", "res", "resource"]
        for scope: QuickOpenRecordKind? in [nil, .snippet, .workspace, nil, .webCard, .resource, nil] {
            for (i, query) in queries.enumerated() {
                let limit = [1, 8, 20, 50][i % 4]
                let actual = session.results(for: query, kind: scope, limit: limit)
                let expected = reference(records, query: query, kind: scope, limit: limit)
                XCTAssertEqual(actual, expected, "Mismatch with '\(query)' in \(String(describing: scope))")
            }
        }
    }

    func testNarrowingIncludesPreviouslyHiddenRowsAndDoesNotLeakFilters() {
        let records = exampleRecords()
        var session = QuickOpenIndex.Session(records: records)
        XCTAssertEqual(session.results(for: "report", kind: .resource, limit: 1).first?.id, "2")
        XCTAssertEqual(session.results(for: "report 158", kind: .resource, limit: 1).first?.id, "158")
        XCTAssertEqual(session.results(for: "report 159", kind: .resource, limit: 1), [])
        XCTAssertEqual(session.results(for: "report 159", limit: 1).first?.id, "159")
        XCTAssertEqual(session.results(for: "report", limit: -1), [])
        XCTAssertEqual(session.results(for: "report", limit: .max).count, records.count)
    }

    func testCancelledPartialScanNeverBecomesCandidateSource() {
        let records = exampleRecords()
        var session = QuickOpenIndex.Session(records: records)
        var calls = 0
        let result = session.results(for: "report", limit: 1) {
            calls += 1
            return calls == 3
        }
        XCTAssertTrue(result.isEmpty)
        XCTAssertEqual(calls, 3)
        XCTAssertEqual(session.results(for: "report 159", limit: 1).map(\.id), ["159"])
    }

    private func reference(
        _ records: [QuickOpenRecord], query: String, kind: QuickOpenRecordKind?, limit: Int
    ) -> [QuickOpenRecord] {
        let tokens = query.lowercased().components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }
        var scored = [(score: Int, offset: Int)]()
        recordsLoop: for (offset, item) in records.enumerated() {
            guard kind == nil || item.kind == kind else { continue }
            let a = item.title.lowercased(), b = item.subtitle.lowercased()
            var score = 0
            for token in tokens {
                if a == token { continue }
                if a.hasPrefix(token) { score += 1 }
                else if a.contains(token) { score += 2 }
                else if b.hasPrefix(token) { score += 3 }
                else if b.contains(token) { score += 4 }
                else if item.kind.rawValue.lowercased().contains(token) { score += 5 }
                else if item.relatedSearchTerms.contains(where: { $0.lowercased().contains(token) }) { score += 6 }
                else { continue recordsLoop }
            }
            scored.append((score, offset))
        }
        scored.sort { ($0.score, $0.offset) < ($1.score, $1.offset) }
        return scored.prefix(limit).map { records[$0.offset] }
    }
}
