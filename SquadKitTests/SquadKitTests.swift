import XCTest
@testable import SquadKit

final class SlotSuggesterTests: XCTestCase {
    private var days: DayFormatter!

    override func setUp() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        days = DayFormatter(calendar: calendar)
    }

    private func at(_ day: String, _ hour: Int, _ minute: Int = 0) -> Date {
        days.calendar.date(byAdding: DateComponents(hour: hour, minute: minute), to: days.date(forDay: day)!)!
    }

    func testEmptyCalendarIsAllFree() {
        let result = SlotSuggester(days: days).suggestions(for: [], dayStrings: ["2026-12-04"])
        XCTAssertEqual(result.count, 3)
        XCTAssertTrue(result.values.allSatisfy { $0 == .free })
    }

    func testBusyHourMakesSlotBusy() {
        let events = [CalendarInterval(start: at("2026-12-04", 19), end: at("2026-12-04", 20), availability: .busy)]
        let result = SlotSuggester(days: days).suggestions(for: events, dayStrings: ["2026-12-04"])
        XCTAssertEqual(result[SlotKey(day: "2026-12-04", part: .night)], .busy)
        XCTAssertEqual(result[SlotKey(day: "2026-12-04", part: .morning)], .free)
    }

    func testShortEventStaysFree() {
        let events = [CalendarInterval(start: at("2026-12-04", 9), end: at("2026-12-04", 9, 30), availability: .busy)]
        let result = SlotSuggester(days: days).suggestions(for: events, dayStrings: ["2026-12-04"])
        XCTAssertEqual(result[SlotKey(day: "2026-12-04", part: .morning)], .free)
    }

    func testOverlappingEventsCountOnce() {
        let events = [
            CalendarInterval(start: at("2026-12-04", 9), end: at("2026-12-04", 9, 40), availability: .busy),
            CalendarInterval(start: at("2026-12-04", 9, 20), end: at("2026-12-04", 9, 50), availability: .busy),
        ]
        let result = SlotSuggester(days: days).suggestions(for: events, dayStrings: ["2026-12-04"])
        XCTAssertEqual(result[SlotKey(day: "2026-12-04", part: .morning)], .free, "50 minutes covered, under the 1 hour threshold")
    }

    func testTentativeMakesMaybe() {
        let events = [CalendarInterval(start: at("2026-12-04", 13), end: at("2026-12-04", 15), availability: .tentative)]
        let result = SlotSuggester(days: days).suggestions(for: events, dayStrings: ["2026-12-04"])
        XCTAssertEqual(result[SlotKey(day: "2026-12-04", part: .afternoon)], .maybe)
    }

    func testAllDayIgnoredByDefault() {
        let events = [CalendarInterval(start: at("2026-12-04", 0), end: at("2026-12-05", 0), availability: .busy, isAllDay: true)]
        let result = SlotSuggester(days: days).suggestions(for: events, dayStrings: ["2026-12-04"])
        XCTAssertTrue(result.values.allSatisfy { $0 == .free })

        let strict = SlotSuggester(includeAllDay: true, days: days).suggestions(for: events, dayStrings: ["2026-12-04"])
        XCTAssertTrue(strict.values.allSatisfy { $0 == .busy })
    }

    func testEventSpanningMidnightOnlyHitsCoveredSlots() {
        let events = [CalendarInterval(start: at("2026-12-04", 22), end: at("2026-12-05", 2), availability: .busy)]
        let result = SlotSuggester(days: days).suggestions(for: events, dayStrings: ["2026-12-04", "2026-12-05"])
        XCTAssertEqual(result[SlotKey(day: "2026-12-04", part: .night)], .busy)
        XCTAssertEqual(result[SlotKey(day: "2026-12-05", part: .morning)], .free)
    }
}

final class GroupGridTests: XCTestCase {
    let alex = Member(id: "a", name: "Alex", partnerID: "s")
    let sam = Member(id: "s", name: "Sam", partnerID: "a")
    let jo = Member(id: "j", name: "Jo")

    func slot(_ user: String, _ part: PartOfDay, _ status: SlotStatus) -> Slot {
        Slot(userID: user, key: SlotKey(day: "2026-12-04", part: part), status: status, source: .manual, setBy: user, updatedAt: Date())
    }

    func testCountsAndBestSlots() {
        let grid = GroupGrid(members: [alex, sam, jo], slots: [
            slot("a", .night, .free), slot("s", .night, .free), slot("j", .night, .free),
            slot("a", .afternoon, .free), slot("s", .afternoon, .free), slot("j", .afternoon, .busy),
            slot("a", .morning, .busy),
        ])
        let night = SlotKey(day: "2026-12-04", part: .night)
        let afternoon = SlotKey(day: "2026-12-04", part: .afternoon)
        let morning = SlotKey(day: "2026-12-04", part: .morning)
        XCTAssertEqual(grid.freeCount(at: night), 3)
        XCTAssertNil(grid.status(of: "j", at: morning), "Unshared slots are unknown, not busy")
        XCTAssertEqual(grid.bestSlots(among: [morning, afternoon, night]), [night, afternoon])
    }

    func testOnlyConfirmedPartnersCanEdit() {
        XCTAssertTrue(EditPermission.canEdit(editor: alex, owner: alex))
        XCTAssertTrue(EditPermission.canEdit(editor: alex, owner: sam))
        XCTAssertFalse(EditPermission.canEdit(editor: jo, owner: alex))
        let oneSided = Member(id: "x", name: "X", partnerID: "j")
        XCTAssertFalse(EditPermission.canEdit(editor: oneSided, owner: jo), "Both sides must confirm")
    }
}

final class HangoutProposalTests: XCTestCase {
    func testRoundTripsThroughURL() {
        let proposal = HangoutProposal(id: "h1", title: "Tacos & trivia", candidates: [
            SlotKey(day: "2026-12-04", part: .night),
            SlotKey(day: "2026-12-05", part: .afternoon),
        ])
        XCTAssertEqual(HangoutProposal(url: proposal.url), proposal)
    }

    func testRejectsForeignURL() {
        XCTAssertNil(HangoutProposal(url: URL(string: "https://example.com/?foo=bar")!))
    }
}
