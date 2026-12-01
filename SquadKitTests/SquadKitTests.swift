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

final class RequestTests: XCTestCase {
    private var days: DayFormatter!
    let members = Squad.members

    override func setUp() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        days = DayFormatter(calendar: calendar)
    }

    func testFindDateBestSlotsAndQuietMembers() {
        var r = HangoutRequest.findDate(title: "Holiday dinner", activity: "Dinner", firstDay: "2026-12-11", lastDay: "2026-12-13",
                                        parts: [.night, .afternoon], organizerID: "grace")
        XCTAssertEqual(r.askedSlots(using: days).count, 6)
        let fri = SlotKey(day: "2026-12-11", part: .night)
        let sat = SlotKey(day: "2026-12-12", part: .night)
        let satMorning = SlotKey(day: "2026-12-12", part: .morning)
        r.setTimes([fri, sat, satMorning], for: "jess", using: days)
        r.setTimes([sat], for: "nick", using: days)
        r.setTimes([], for: "kim", using: days)
        XCTAssertEqual(r.times["jess"], [fri, sat], "Slots outside the ask are dropped")
        XCTAssertEqual(r.bestSlots(), [sat, fri])
        XCTAssertEqual(r.whoIsFree(at: sat, in: members).map(\.id), ["jess", "nick"])
        XCTAssertTrue(r.hasAnswered("kim"), "Can't make any still counts as an answer")
        XCTAssertEqual(Set(r.quietMembers(in: members).map(\.id)), ["tyler", "josh", "andrew"], "Organizer is never nudged")
    }

    func testQuickFills() {
        let r = HangoutRequest.findDate(title: "x", activity: "Dinner", firstDay: "2026-12-04", lastDay: "2026-12-07",
                                        parts: [.morning, .night], organizerID: "tyler")
        XCTAssertEqual(QuickFill.everyNight.slots(for: r, using: days).count, 4)
        XCTAssertEqual(QuickFill.weekends.slots(for: r, using: days).map(\.day).sorted(),
                       ["2026-12-05", "2026-12-05", "2026-12-06", "2026-12-06"])
        XCTAssertEqual(QuickFill.all.slots(for: r, using: days).count, 8)
        XCTAssertTrue(QuickFill.clear.slots(for: r, using: days).isEmpty)
    }

    func testCalendarFillOnlyPicksFreeAskedSlots() {
        let r = HangoutRequest.findDate(title: "x", activity: "Dinner", firstDay: "2026-12-04", lastDay: "2026-12-04",
                                        parts: [.afternoon, .night], organizerID: "tyler")
        let start = days.calendar.date(byAdding: .hour, value: 18, to: days.date(forDay: "2026-12-04")!)!
        let events = [CalendarInterval(start: start, end: start.addingTimeInterval(7200), availability: .busy)]
        let free = SlotSuggester(days: days).freeSlots(for: r, events: events)
        XCTAssertEqual(free, [SlotKey(day: "2026-12-04", part: .afternoon)])
    }

    func testAnyoneFreeAnswersAndNudges() {
        var r = HangoutRequest.anyoneFree(when: .tonight, activity: "Drinks", organizerID: "tyler")
        r.answer(.yes, as: "grace")
        r.answer(.maybe, as: "kim")
        r.answer(.yes, as: "kim")
        XCTAssertEqual(r.members(answering: .yes, in: members).map(\.id), ["kim", "grace"])
        XCTAssertEqual(r.quietMembers(in: members).count, 4)
        r.status = .locked
        XCTAssertTrue(r.quietMembers(in: members).isEmpty, "No nudges once it's locked in")
        XCTAssertEqual(NowWhen.tomorrow.slot(today: "2026-12-31", days: days), SlotKey(day: "2027-01-01", part: .night))
    }

    func testPlaceVotes() {
        var r = HangoutRequest.pickPlace(title: "Sunday brunch spot", activity: "Brunch", places: [
            PlaceOption(id: "a", name: "Sunny Side Cafe", subtitle: "Brunch", address: "60 Oak St"),
            PlaceOption(id: "b", name: "Bean There", subtitle: "Coffee", address: "4 Main St"),
        ], organizerID: "grace")
        XCTAssertEqual(r.topPlace?.id, "a", "Ties go to the first place added")
        r.toggleVote(placeID: "b", memberID: "kim")
        r.toggleVote(placeID: "b", memberID: "nick")
        r.toggleVote(placeID: "a", memberID: "nick")
        r.toggleVote(placeID: "a", memberID: "nick")
        XCTAssertEqual(r.topPlace?.id, "b")
        XCTAssertEqual(r.answeredIDs, ["kim", "nick"])
        r.addPlace(PlaceOption(name: "Bean There", subtitle: "Coffee", address: "4 Main St"))
        XCTAssertEqual(r.places.count, 2, "Same place isn't added twice")
        XCTAssertTrue(r.canLock(by: "grace"))
        XCTAssertFalse(r.canLock(by: "kim"))
        XCTAssertEqual(r.places[0].mapsURL.absoluteString, "https://maps.apple.com/?q=Sunny%20Side%20Cafe,%2060%20Oak%20St")
    }

    func testPartnersCanAnswerForEachOther() {
        let byID = Dictionary(uniqueKeysWithValues: members.map { ($0.id, $0) })
        XCTAssertTrue(EditPermission.canAnswer(as: byID["andrew"]!, editor: byID["tyler"]!))
        XCTAssertTrue(EditPermission.canAnswer(as: byID["josh"]!, editor: byID["grace"]!))
        XCTAssertFalse(EditPermission.canAnswer(as: byID["kim"]!, editor: byID["tyler"]!))
        XCTAssertFalse(EditPermission.canAnswer(as: byID["nick"]!, editor: byID["grace"]!))
    }
}

final class GroupTests: XCTestCase {
    func testSubGroupRequestsOnlyNudgeAndAskInvitees() {
        var r = HangoutRequest.anyoneFree(when: .tonight, activity: "Drinks", organizerID: "jess")
        r.inviteeIDs = ["jess", "grace", "kim"]
        XCTAssertEqual(r.invitees(in: Squad.members).map(\.id), ["jess", "kim", "grace"])
        XCTAssertEqual(Set(r.quietMembers(in: Squad.members).map(\.id)), ["kim", "grace"])
        XCTAssertFalse(r.needsAnswer(from: "tyler"), "Not invited, so not their turn")
        XCTAssertTrue(r.needsAnswer(from: "kim"))
    }

    func testGroupCanGrowAndPartnersRelink() {
        var members = Squad.members
        members.append(Member(id: "sam", name: "Sam", initials: Roster.initials(for: "Sam", avoiding: members)))
        Roster.link("kim", "sam", in: &members)
        let byID = Dictionary(uniqueKeysWithValues: members.map { ($0.id, $0) })
        XCTAssertEqual(byID["kim"]?.partnerID, "sam")
        XCTAssertEqual(byID["sam"]?.partnerID, "kim")
        XCTAssertEqual(byID["sam"]?.initials, "S")
        XCTAssertEqual(Roster.initials(for: "Taylor", avoiding: members), "Ta", "T is taken by Tyler")

        Roster.link("tyler", "kim", in: &members)
        let after = Dictionary(uniqueKeysWithValues: members.map { ($0.id, $0) })
        XCTAssertNil(after["sam"]?.partnerID, "Old partners are unlinked")
        XCTAssertNil(after["andrew"]?.partnerID)
        XCTAssertEqual(after["tyler"]?.partnerID, "kim")
    }
}

final class MessagePayloadTests: XCTestCase {
    func testRoundTripsThroughURL() {
        let payload = MessagePayload(requestID: "r1", type: .now, title: "Anyone free tonight?", subtitle: "Drinks",
                                     answers: ["A-1": .yes, "B-2": .maybe, "C-3": .yes])
        let back = MessagePayload(url: payload.url)
        XCTAssertEqual(back, payload)
        XCTAssertEqual(back?.tally, "2 in · 1 maybe · 0 out")
    }

    func testRejectsForeignURL() {
        XCTAssertNil(MessagePayload(url: URL(string: "https://example.com/?id=1&type=now&title=x")!))
    }
}
