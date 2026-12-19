import Foundation
import Testing
@testable import HeavyFactorCore

@Suite struct CloudMergeTests {
    @Test func keyedThreeWay() {
        let base = ["a": 1, "b": 2, "c": 3]
        let local = ["a": 1, "b": 20, "d": 4]          // mudou b, apagou c, criou d
        let remote = ["a": 10, "b": 2, "c": 3, "e": 5] // Claude mudou a, criou e
        let m = CloudMerge.keyed(base: base, local: local, remote: remote)
        #expect(m == ["a": 10, "b": 20, "d": 4, "e": 5])
    }

    @Test func remoteDeleteWins() {
        let m = CloudMerge.keyed(base: ["a": 1, "b": 2], local: ["a": 1, "b": 2], remote: ["a": 1])
        #expect(m == ["a": 1])
    }

    @Test func noBaseUnion() {
        let m = CloudMerge.keyed(base: nil, local: ["a": 1, "b": 2], remote: ["b": 3])
        #expect(m == ["a": 1, "b": 3])
    }

    @Test func listKeepsOrder() {
        struct W: Codable { var date: String; var kg: Double }
        let base = [W(date: "1", kg: 80)]
        let local = [W(date: "1", kg: 80), W(date: "2", kg: 79)]
        let remote = [W(date: "1", kg: 81), W(date: "3", kg: 78)]
        let m = CloudMerge.list(base: base, local: local, remote: remote) { $0.date }
        #expect(m.map(\.date) == ["1", "2", "3"])
        #expect(m[0].kg == 81)
    }

    @Test func sets() {
        let m = CloudMerge.set(base: ["a", "b"], local: ["a", "c"], remote: ["a", "b", "d"])
        #expect(m == ["a", "c", "d"])
    }

    @Test func valuePicksChangedSide() {
        #expect(CloudMerge.value(base: 1, hasBase: true, local: 2, remote: 1) == 2)
        #expect(CloudMerge.value(base: 1, hasBase: true, local: 2, remote: 3) == 3)
        #expect(CloudMerge.value(base: nil as Int?, hasBase: false, local: 2, remote: 3) == 3)
    }

    @Test func flexibleDates() {
        #expect(FlexibleDate.parse("2026-12-17T10:00:00Z") != nil)
        #expect(FlexibleDate.parse("2026-12-17T10:00:00.123Z") != nil)
        #expect(FlexibleDate.parse("2026-12-17T10:00:00.123456+00:00") != nil)
        #expect(FlexibleDate.parse("1990-05-20") != nil)
        #expect(FlexibleDate.parse("ontem") == nil)
    }
}
