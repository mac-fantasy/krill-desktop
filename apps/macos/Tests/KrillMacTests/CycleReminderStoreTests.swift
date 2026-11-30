import AppKit
import KrillCore
import SwiftUI
import XCTest
@testable import KrillMac

final class CycleReminderStoreTests: XCTestCase {
    @MainActor
    func testLocalClockAndNewServerCycleUpdateMenuAndDashboard() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("KrillCycle-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = DashboardStore(storage: try LocalStorage(demo: true, directory: directory), demo: true)
        let start = try XCTUnwrap(ISO8601DateFormatter().date(from: "2099-10-01T00:00:00Z"))
        var quota = Quota(); quota.dailyLimitUsd = 100; quota.remainingUsd = 80
        quota.windowStartAt = start; quota.windowResetAt = start.addingTimeInterval(10 * 86400)
        var subscription = Subscription(id: 601, status: "active", plan: Plan(name: "周期提醒样例", billingType: "usd_weekly"), quota: quota, end: nil, priority: 0)
        func response() -> SubscriptionResponse { SubscriptionResponse(subscriptions: [subscription], creditBalanceUsd: 10, welfareBalanceUsd: nil) }
        store.applySubscriptions(response(), at: start)
        XCTAssertEqual(store.cycleReminder?.accentHex(), "#7CE3CD")
        XCTAssertFalse(store.hasCycleWarning)
        store.advanceSubscriptionTime(at: start.addingTimeInterval(9.5 * 86400))
        XCTAssertTrue(store.hasCycleWarning)
        XCTAssertEqual(store.cycleReminder?.accentHex(), "#FC7F77")
        XCTAssertTrue(store.menuTooltip.contains("记得使用本周期额度"))
        XCTAssertEqual(store.primaryRemaining, "$80.00"); XCTAssertEqual(store.menuText, "80%")
        try await capture(store, name: "cycle-red")
        store.advanceSubscriptionTime(at: start.addingTimeInterval(10 * 86400))
        XCTAssertFalse(store.hasCycleWarning)
        XCTAssertEqual(store.cycleReminderText, "周期已结束，等待同步新额度")
        XCTAssertEqual(store.primaryRemaining, "$80.00") // Never invent a refreshed balance offline.
        subscription.quota.windowStartAt = start.addingTimeInterval(10 * 86400)
        subscription.quota.windowResetAt = start.addingTimeInterval(20 * 86400)
        subscription.quota.remainingUsd = 100
        store.applySubscriptions(response(), at: start.addingTimeInterval(10 * 86400))
        XCTAssertEqual(store.cycleReminder?.accentHex(), "#7CE3CD")
        XCTAssertFalse(store.hasCycleWarning); XCTAssertEqual(store.menuText, "100%")
        try await capture(store, name: "cycle-renewed")
        store.signOut()
        XCTAssertNil(store.cycleReminder); XCTAssertTrue(store.cycleReminderText.isEmpty)
        XCTAssertFalse(store.hasCycleWarning)
    }

    @MainActor
    private func capture(_ store: DashboardStore, name: String) async throws {
        guard let path = ProcessInfo.processInfo.environment["KRILL_CYCLE_SCREENSHOTS"] else { return }
        try FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: true)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 500, height: 780), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentViewController = NSHostingController(rootView: DashboardView(store: store))
        window.setContentSize(NSSize(width: 500, height: 780))
        window.makeKeyAndOrderFront(nil)
        defer { window.close() }
        try await Task.sleep(for: .milliseconds(250))
        let view = try XCTUnwrap(window.contentView)
        XCTAssertEqual(view.bounds.size, NSSize(width: 500, height: 780))
        view.layoutSubtreeIfNeeded()
        let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: bitmap)
        try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: path + "/" + name + ".png"))
    }
}
