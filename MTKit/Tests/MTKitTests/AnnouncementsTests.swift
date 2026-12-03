import Foundation
import Testing
@testable import MTKit

private func cup(_ id: Int, _ text: String?, active: Bool? = nil) -> TournamentSummary {
    TournamentSummary(id: id, name: "Cup \(id)", announcement: text, isActive: active)
}

@Suite struct AnnouncementsTests {
    @Test func decodesAnnouncementAndActive() throws {
        let list = try JSONDecoder.mt.decode([TournamentSummary].self, from: json("""
        [{"id": 1, "announcement": "Scores live\\nNew: Conferences view", "is_active": true}, {"id": 2}]
        """))
        #expect(Announcements.lines(list[0].announcement) == ["Scores live", "New: Conferences view"])
        #expect(list[0].isActive == true)
        #expect(list[1].announcement == nil)
    }

    @Test func linesDropBlanksAndTrim() {
        #expect(Announcements.lines("  a \n\n  \nb") == ["a", "b"])
        #expect(Announcements.lines(nil).isEmpty)
        #expect(Announcements.lines("   ").isEmpty)
    }

    @Test func pickUsesTheDraw() {
        let text = "one\ntwo\nthree"
        #expect(Announcements.pick(text, seed: 0) == "one")
        #expect(Announcements.pick(text, seed: 0.5) == "two")
        #expect(Announcements.pick(text, seed: 0.99) == "three")
        #expect(Announcements.pick("", seed: 0.5) == nil)
    }

    @Test func hashMatchesTheWeb() {
        // djb2 of "" is 5381 → "45h" in base 36; of "a" is 177670 → "3t3a".
        #expect(Announcements.hash("") == "45h")
        #expect(Announcements.hash("a") == "3t3a")
        // Long text wraps in 32 bits and stays positive.
        #expect(!Announcements.hash(String(repeating: "Every Fest match scored live. ", count: 20)).hasPrefix("-"))
    }

    @Test func keyCoversEveryLine() {
        let a = Announcements.key(cup(4, "one\ntwo"))
        let b = Announcements.key(cup(4, "one\ntwo!"))
        #expect(a != nil && a != b)
        #expect(a?.hasPrefix("4:") == true)
        #expect(Announcements.key(cup(4, nil)) == nil)
        #expect(Announcements.key(cup(4, " \n ")) == nil)
    }

    @Test func unseenCountsActiveOnlyAndMarkSeenClears() {
        let list = [cup(1, "a"), cup(2, "b", active: false), cup(3, nil), cup(4, "d")]
        #expect(Announcements.unseenCount(list, seen: []) == 2)
        let seen = Announcements.markSeen(["old"], current: Announcements.currentKeys(list))
        #expect(seen.first == "old")
        #expect(Announcements.unseenCount(list, seen: seen) == 0)
        let edited = [cup(1, "a changed"), cup(4, "d")]
        #expect(Announcements.unseenCount(edited, seen: seen) == 1)
    }

    @Test func seenListIsCapped() {
        let old = (0..<150).map { "k\($0)" }
        let seen = Announcements.markSeen(old, current: ["new"])
        #expect(seen.count == Announcements.maxSeen)
        #expect(seen.last == "new")
    }
}
