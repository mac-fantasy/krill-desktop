import Foundation
import XCTest
@testable import KrillCore

final class CycleReminderTests: XCTestCase {
    private struct Fixture: Decodable {
        let name: String
        let now: Date
        let subscription: Subscription
        let shared: RequestCountQuota?
        let expectedProgress: Double?
        let expectedColor: String?
        let expectedWarning: Bool
    }

    func testSharedCycleBoundariesCadencesAndUnknownDates() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        let data = try Data(contentsOf: root.appendingPathComponent("../../../../contracts/fixtures/cycle-reminder.json").standardizedFileURL)
        for fixture in try KrillJSON.decoder().decode([Fixture].self, from: data) {
            let reminder = CycleReminder(subscription: fixture.subscription, shared: fixture.shared, at: fixture.now)
            if let expected = fixture.expectedProgress {
                XCTAssertEqual(try XCTUnwrap(reminder).progress, expected, accuracy: 0.000001, fixture.name)
                XCTAssertEqual(reminder?.accentHex(), fixture.expectedColor, fixture.name)
                XCTAssertEqual(reminder?.isWarning, fixture.expectedWarning, fixture.name)
                XCTAssertFalse(try XCTUnwrap(reminder).text.isEmpty, fixture.name)
            } else { XCTAssertNil(reminder, fixture.name) }
        }
    }

    func testDateOnlyRequestCyclesUseLocalCalendarAndLowQuotaKeepsItsWarning() throws {
        let json = #"{"subscription_id":1,"status":"active","plan":{"billing_type":"request_count"},"quota":{}}"#
        let subscription = try KrillJSON.decoder().decode(Subscription.self, from: Data(json.utf8))
        let shared = try KrillJSON.decoder().decode(RequestCountQuota.self, from: Data(#"{"cycle_start":"2099-10-01","cycle_end":"2099-10-11"}"#.utf8))
        let now = try XCTUnwrap(Calendar.current.date(from: DateComponents(year: 2099, month: 10, day: 3, hour: 12)))
        let reminder = try XCTUnwrap(CycleReminder(subscription: subscription, shared: shared, at: now))
        XCTAssertEqual(reminder.progress, 0.25, accuracy: 0.000001)
        XCTAssertEqual(reminder.accentHex(lowQuota: true), "#F3BC73")
    }
}
