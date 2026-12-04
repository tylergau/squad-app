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
        XCTAssertEqual(result.count, 4)
        XCTAssertTrue(result.values.allSatisfy { $0 == .free })
    }

    func testAnyTimeIsFreeOnlyWhenTheWholeDayIs() {
        let events = [CalendarInterval(start: at("2026-12-04", 19), end: at("2026-12-04", 21), availability: .busy)]
        let result = SlotSuggester(days: days).suggestions(for: events, dayStrings: ["2026-12-04", "2026-12-05"])
        XCTAssertEqual(result[SlotKey(day: "2026-12-04", part: .anyTime)], .maybe)
        XCTAssertEqual(result[SlotKey(day: "2026-12-05", part: .anyTime)], .free)
    }

    func testAnyTimeCountsForEveryPartOfThatDay() {
        var r = HangoutRequest.findDate(title: "Dinner", activity: "Dinner", firstDay: "2026-12-04", lastDay: "2026-12-05",
                                        parts: [.night, .anyTime], organizerID: "grace")
        r.setTimes([SlotKey(day: "2026-12-04", part: .anyTime)], for: "kim", using: days)
        r.setTimes([SlotKey(day: "2026-12-04", part: .night)], for: "jess", using: days)
        let night = SlotKey(day: "2026-12-04", part: .night)
        XCTAssertEqual(r.freeCount(at: night), 2, "Kim's Any time covers the night")
        XCTAssertEqual(r.freeCount(at: SlotKey(day: "2026-12-04", part: .anyTime)), 1, "Jess is only free at night")
        XCTAssertEqual(r.bestSlots().first, night)
        XCTAssertEqual(Set(r.whoIsFree(at: night, in: SampleSquad.members()).map(\.id)), ["kim", "jess"])
        XCTAssertTrue(QuickFill.everyNight.applies(to: r))
        r.parts = [.anyTime]
        XCTAssertFalse(QuickFill.everyNight.applies(to: r))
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
    let members = SampleSquad.members()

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
        XCTAssertEqual(r.nowAnswers["tyler"], .yes, "Whoever asks is in")
        XCTAssertFalse(r.needsAnswer(from: "tyler"))
        r.answer(.yes, as: "grace")
        r.answer(.maybe, as: "kim")
        r.answer(.yes, as: "kim")
        XCTAssertEqual(r.members(answering: .yes, in: members).map(\.id), ["tyler", "kim", "grace"])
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
        XCTAssertEqual(r.invitees(in: SampleSquad.members()).map(\.id), ["jess", "kim", "grace"])
        XCTAssertEqual(Set(r.quietMembers(in: SampleSquad.members()).map(\.id)), ["kim", "grace"])
        XCTAssertFalse(r.needsAnswer(from: "tyler"), "Not invited, so not their turn")
        XCTAssertTrue(r.needsAnswer(from: "kim"))
    }

    func testGroupCanGrowAndPartnersRelink() {
        var members = SampleSquad.members()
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

final class PlaceModeTests: XCTestCase {
    func testSetPlaceVoteAndSuggestions() {
        var r = HangoutRequest.anyoneFree(when: .tonight, activity: "Drinks", organizerID: "jess")
        XCTAssertEqual(r.placeMode, .notYet)
        XCTAssertNil(r.chosenPlace)
        XCTAssertFalse(r.canSuggestPlace("kim"))

        let cancun = PlaceOption(name: "Cancun", subtitle: "", address: "")
        let crossroads = PlaceOption(name: "Crossroads", subtitle: "", address: "", voters: ["kim", "nick"])
        r.places = [cancun]
        r.placeMode = .set
        XCTAssertEqual(r.chosenPlace?.name, "Cancun")
        XCTAssertFalse(r.canSuggestPlace("jess"), "A set place isn't voted on")

        r.places = [cancun, crossroads]
        r.placeMode = .vote
        XCTAssertEqual(r.chosenPlace?.name, "Crossroads")
        XCTAssertTrue(r.canSuggestPlace("kim"))
        r.allowsPlaceSuggestions = false
        XCTAssertFalse(r.canSuggestPlace("kim"), "Only the listed options")
        XCTAssertTrue(r.canSuggestPlace("jess"), "The organizer can still add")
    }

    func testOlderSavedRequestsStillLoad() throws {
        var r = HangoutRequest.anyoneFree(when: .tonight, activity: "Drinks", organizerID: "jess")
        r.places = [PlaceOption(name: "Cancun", subtitle: "", address: "")]
        var json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(r)) as! [String: Any]
        json.removeValue(forKey: "placeModeSetting")
        json.removeValue(forKey: "suggestionsSetting")
        let old = try JSONDecoder().decode(HangoutRequest.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertEqual(old.placeMode, .vote, "Older requests with places were votes")
        XCTAssertTrue(old.allowsPlaceSuggestions)
    }

    func testPickAPlaceAlwaysVotes() {
        var r = HangoutRequest.pickPlace(title: "Brunch", activity: "Brunch", places: [], organizerID: "grace")
        r.placeMode = .set
        XCTAssertEqual(r.placeMode, .vote)
    }
}

final class SquadTests: XCTestCase {
    func testCodesAreReadableAndNormalize() {
        var rng = SeededGenerator(seed: 7)
        let code = InviteCode.generate(using: &rng)
        XCTAssertEqual(code.count, 12)
        XCTAssertFalse(code.contains { "0Oo1Il".contains($0) })
        XCTAssertEqual(InviteCode.normalize("TheS-quad-7777"), "TheSquad7777")
        XCTAssertEqual(InviteCode.normalize("  TheS quad 7777 "), "TheSquad7777")
        XCTAssertEqual(InviteCode.normalize("isquad://join/TheSquad7777"), "TheSquad7777")
        XCTAssertNotEqual(InviteCode.normalize("thes-quad-7777"), InviteCode.normalize("TheS-quad-7777"), "Case matters")
        XCTAssertNil(InviteCode.normalize("TheS-quad-777"))
        XCTAssertNil(InviteCode.normalize("TheS-quad-7710"), "Ambiguous characters are never in a code")
        XCTAssertEqual(InviteCode.display("TheSquad7777"), "TheS-quad-7777")
        XCTAssertEqual(InviteCode.code(from: InviteCode.url(for: "Abcd2345Wxyz")), "Abcd2345Wxyz")
    }

    func testCreateMakesASquadOfOne() {
        let me = Member(id: "u1", name: "Tyler", partnerID: "someone")
        let squad = Squad.create(name: "  Book club ", creator: me, code: "Abcd2345Wxyz")
        XCTAssertEqual(squad.name, "Book club")
        XCTAssertEqual(squad.members.map(\.id), ["u1"])
        XCTAssertNil(squad.members[0].partnerID)
        XCTAssertEqual(squad.displayCode, "Abcd-2345-Wxyz")
    }

    func testJoiningTakesPlaceholderWithSameName() {
        var squad = SampleSquad.squad(me: nil)
        var dinner = HangoutRequest.findDate(title: "Dinner", activity: "Dinner", firstDay: "2026-12-04", lastDay: "2026-12-05",
                                             parts: [.night], organizerID: "andrew")
        dinner.inviteeIDs = ["andrew", "kim"]
        dinner.places = [PlaceOption(name: "Cancun", subtitle: "", address: "", voters: ["andrew"])]
        dinner.times["andrew"] = [SlotKey(day: "2026-12-04", part: .night)]

        let result = squad.join(as: Member(id: "uuid-a", name: "andrew"))
        XCTAssertEqual(result, .tookPlaceOf("andrew"))
        XCTAssertEqual(squad.members.count, 7)
        XCTAssertEqual(squad.member("tyler")?.partnerID, "uuid-a", "Partner link follows the new ID")
        XCTAssertEqual(squad.member("uuid-a")?.isPlaceholder, false)

        dinner.replaceMember("andrew", with: "uuid-a")
        XCTAssertEqual(dinner.organizerID, "uuid-a")
        XCTAssertEqual(dinner.inviteeIDs, ["uuid-a", "kim"])
        XCTAssertEqual(dinner.places[0].voters, ["uuid-a"])
        XCTAssertNotNil(dinner.times["uuid-a"])
        XCTAssertNil(dinner.times["andrew"])

        XCTAssertEqual(squad.join(as: Member(id: "uuid-a", name: "Andrew")), .alreadyMember)
    }

    func testActivitiesStartFromPresetsAndCanBeCustomized() {
        var squad = SampleSquad.squad()
        XCTAssertEqual(squad.activities, Squad.presetActivities)
        squad.activities = squad.activities.filter { $0 != "Drinks" } + ["  Pickleball ", "pickleball", "", "Anything"]
        XCTAssertFalse(squad.activities.contains("Drinks"))
        XCTAssertEqual(squad.activities.last, "Pickleball", "Trimmed, no duplicates, no blanks, Anything is built in")
        XCTAssertEqual(squad.activityChoices(includeAnything: true).first, "Anything")
        XCTAssertEqual(squad.activityChoices(includeAnything: false).first, "Dinner")
        squad.activities = []
        XCTAssertEqual(squad.activityChoices(includeAnything: false), ["Anything"])

        let data = try! JSONEncoder().encode(squad)
        XCTAssertEqual(try! JSONDecoder().decode(Squad.self, from: data).activities, [])
    }

    func testNewNameIsAddedAndCanLeave() {
        var squad = SampleSquad.squad()
        XCTAssertEqual(squad.join(as: Member(id: "uuid-t", name: "Tyler")), .added, "Tyler already joined, so no placeholder to take")
        XCTAssertEqual(squad.member("uuid-t")?.initials, "Ty")
        squad.leave("tyler")
        XCTAssertNil(squad.member("tyler"))
        XCTAssertNil(squad.member("andrew")?.partnerID)
    }
}

private struct SeededGenerator: RandomNumberGenerator {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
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

final class ProTests: XCTestCase {
    func testFreeIncludesOneSquad() {
        XCTAssertTrue(Pro.canAddSquad(currentCount: 0, isPro: false))
        XCTAssertFalse(Pro.canAddSquad(currentCount: 1, isPro: false))
    }

    func testProHasNoLimit() {
        XCTAssertTrue(Pro.canAddSquad(currentCount: 1, isPro: true))
        XCTAssertTrue(Pro.canAddSquad(currentCount: 12, isPro: true))
    }

    func testPeopleAlreadyInSeveralSquadsCantAddMoreWhenFree() {
        // In three squads from before Pro existed: they keep them, but a fourth needs Pro.
        XCTAssertFalse(Pro.canAddSquad(currentCount: 3, isPro: false))
    }

    func testOpeningASquadYoureInNeverNeedsPro() {
        XCTAssertFalse(Pro.joinNeedsPro(alreadyMember: true, currentCount: 1, isPro: false))
        XCTAssertTrue(Pro.joinNeedsPro(alreadyMember: false, currentCount: 1, isPro: false))
        XCTAssertFalse(Pro.joinNeedsPro(alreadyMember: false, currentCount: 0, isPro: false))
        XCTAssertFalse(Pro.joinNeedsPro(alreadyMember: false, currentCount: 1, isPro: true))
    }
}
