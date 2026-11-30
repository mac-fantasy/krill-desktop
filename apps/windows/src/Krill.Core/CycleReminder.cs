using System.Globalization;

namespace Krill.Core;

public sealed record CycleReminder(double Progress, TimeSpan Remaining)
{
    public bool IsWarning => Remaining > TimeSpan.Zero && Progress >= 0.5;
    public string Text => Remaining <= TimeSpan.Zero ? "周期已结束，等待同步新额度"
        : "距额度重置 " + (Remaining.TotalDays >= 1 ? $"{(int)Remaining.TotalDays} 天 {(int)Remaining.Hours} 小时"
            : Remaining.TotalHours >= 1 ? $"{(int)Remaining.TotalHours} 小时 {Remaining.Minutes} 分钟"
            : $"{Math.Max(1, (int)Math.Ceiling(Remaining.TotalMinutes))} 分钟")
          + (IsWarning ? " · 记得使用本周期额度" : "");

    public string AccentHex(bool lowQuota = false)
    {
        var start = lowQuota ? (243, 188, 115) : (124, 227, 205);
        var amber = (243, 188, 115);
        var red = (255, 107, 120);
        var warning = IsWarning ? Math.Clamp((Progress - 0.5) / 0.5, 0, 1) : 0;
        var (from, to, t) = warning <= 0.6 ? (start, amber, warning / 0.6) : (amber, red, (warning - 0.6) / 0.4);
        int Blend(int a, int b) => (int)Math.Round(a + (b - a) * t, MidpointRounding.AwayFromZero);
        return $"#{Blend(from.Item1, to.Item1):X2}{Blend(from.Item2, to.Item2):X2}{Blend(from.Item3, to.Item3):X2}";
    }

    public static CycleReminder? From(Subscription? subscription, RequestCountQuota? shared, DateTimeOffset now)
    {
        if (subscription is null || SubscriptionSelection.Availability(subscription, now) != SubscriptionAvailability.Available) return null;
        var start = subscription.Quota.WindowStartAt;
        var end = subscription.Quota.WindowResetAt;
        if (subscription.Plan.BillingType == "request_count" && !end.HasValue)
        {
            start = ParseCycleDate(shared?.CycleStart);
            end = ParseCycleDate(shared?.CycleEnd);
        }
        if (!end.HasValue) return null;
        // Infer only a known billing cadence, never the subscription's lifetime or a rolling 5h quota.
        start ??= subscription.Plan.BillingType switch
        {
            "usd_daily" => end.Value.AddDays(-1),
            "usd_weekly" => end.Value.AddDays(-7),
            "usd_monthly" => end.Value.ToUniversalTime().AddMonths(-1),
            _ => null
        };
        if (!start.HasValue || start >= end || now < start) return null;
        var remaining = end.Value - now;
        return new(remaining <= TimeSpan.Zero ? 0 : Math.Clamp((now - start.Value).TotalSeconds / (end.Value - start.Value).TotalSeconds, 0, 1), remaining);
    }

    private static DateTimeOffset? ParseCycleDate(string? value) =>
        DateTimeOffset.TryParseExact(value, ["yyyy-MM-dd", "yyyy-MM-dd'T'HH:mm:ssK", "yyyy-MM-dd'T'HH:mm:ss.FFFFFFFK"],
            CultureInfo.InvariantCulture, DateTimeStyles.AssumeLocal, out var date) ? date : null;
}
