import Foundation

public struct CycleReminder: Sendable {
    public let progress: Double
    public let remaining: TimeInterval
    public var isWarning: Bool { remaining > 0 && progress >= 0.5 }
    public var text: String {
        guard remaining > 0 else { return "周期已结束，等待同步新额度" }
        let minutes = Int(remaining / 60)
        let time = remaining >= 86_400 ? "\(minutes / 1440) 天 \(minutes / 60 % 24) 小时"
            : remaining >= 3600 ? "\(minutes / 60) 小时 \(minutes % 60) 分钟"
            : "\(max(1, Int(ceil(remaining / 60)))) 分钟"
        return "距额度重置 " + time + (isWarning ? " · 记得使用本周期额度" : "")
    }
    public func accentHex(lowQuota: Bool = false) -> String {
        let mint = [124.0, 227, 205], amber = [243.0, 188, 115], red = [255.0, 107, 120]
        let warning = isWarning ? min(1, max(0, (progress - 0.5) / 0.5)) : 0
        let from = warning <= 0.6 ? (lowQuota ? amber : mint) : amber
        let to = warning <= 0.6 ? amber : red
        let t = warning <= 0.6 ? warning / 0.6 : (warning - 0.6) / 0.4
        return "#" + zip(from, to).map { String(format: "%02X", Int(($0 + ($1 - $0) * t).rounded())) }.joined()
    }

    public init?(subscription: Subscription?, shared: RequestCountQuota?, at now: Date) {
        guard let subscription, subscription.availability(at: now) == .available else { return nil }
        var start = subscription.quota.windowStartAt
        var end = subscription.quota.windowResetAt
        if subscription.plan.billingType == "request_count", end == nil {
            start = Self.cycleDate(shared?.cycleStart)
            end = Self.cycleDate(shared?.cycleEnd)
        }
        guard let end else { return nil }
        if start == nil {
            switch subscription.plan.billingType {
            case "usd_daily": start = end.addingTimeInterval(-86_400)
            case "usd_weekly": start = end.addingTimeInterval(-7 * 86_400)
            case "usd_monthly":
                var calendar = Calendar(identifier: .gregorian); calendar.timeZone = TimeZone(secondsFromGMT: 0)!
                start = calendar.date(byAdding: .month, value: -1, to: end)
            default: break
            }
        }
        guard let start, start < end, now >= start else { return nil }
        remaining = end.timeIntervalSince(now)
        progress = remaining <= 0 ? 0 : min(1, max(0, now.timeIntervalSince(start) / end.timeIntervalSince(start)))
    }

    private static func cycleDate(_ value: String?) -> Date? {
        guard let value else { return nil }
        let iso = ISO8601DateFormatter()
        if let date = iso.date(from: value) { return date }
        iso.formatOptions.insert(.withFractionalSeconds)
        if let date = iso.date(from: value) { return date }
        guard value.range(of: #"^\d{4}-\d{2}-\d{2}$"#, options: .regularExpression) != nil else { return nil }
        let formatter = DateFormatter(); formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian); formatter.dateFormat = "yyyy-MM-dd"
        formatter.isLenient = false
        return formatter.date(from: value)
    }
}
