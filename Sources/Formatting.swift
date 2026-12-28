import Foundation

enum Formatting {
    static let frenchLocale = Locale(identifier: "fr_FR")
    static let englishLocale = Locale(identifier: "en_US")
    static let utcTimeZone = TimeZone(identifier: "UTC") ?? TimeZone(secondsFromGMT: 0)!

    static var currentLocale: Locale {
        L10n.shared.language == .fr ? frenchLocale : englishLocale
    }

    static var utcCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = utcTimeZone
        calendar.locale = Locale(identifier: "en_US_POSIX")
        return calendar
    }

    // MARK: Pourcentages

    static func clampPercent(_ value: Double) -> Double {
        if value.isNaN || value.isInfinite { return 0 }
        return min(100, max(0, value))
    }

    static func roundedInt(_ value: Double) -> Int {
        Int(clampPercent(value).rounded())
    }

    /// Format compact pour la barre des menus : « 93% ».
    static func barPercent(_ value: Double) -> String {
        "\(roundedInt(value))%"
    }

    /// Format lisible : « 93 % » en français, « 93% » en anglais.
    static func intPercent(_ value: Double) -> String {
        L10n.shared.language == .fr ? "\(roundedInt(value)) %" : "\(roundedInt(value))%"
    }

    static func decimalPercent(_ value: Double, digits: Int = 1) -> String {
        let number = String(format: "%.\(digits)f", locale: currentLocale, localeIndependentValue(value))
        return L10n.shared.language == .fr ? number + " %" : number + "%"
    }

    private static func localeIndependentValue(_ value: Double) -> Double {
        value.isFinite ? value : 0
    }

    // MARK: Montants

    /// Format dollars : « $15,24 » en français, « $15.24 » en anglais.
    static func usd(_ value: Double, digits: Int = 2) -> String {
        let formatter = NumberFormatter()
        formatter.locale = currentLocale
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = digits
        formatter.maximumFractionDigits = digits
        formatter.usesGroupingSeparator = true
        let number = NSNumber(value: value.isFinite ? value : 0)
        let text = formatter.string(from: number) ?? String(format: "%.\(digits)f", value)
        return "$" + text
    }

    // MARK: Dates

    static func parseISO(_ raw: String?) -> Date? {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { return nil }
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = fractional.date(from: raw) { return date }
        let plain = ISO8601DateFormatter()
        plain.formatOptions = [.withInternetDateTime]
        if let date = plain.date(from: raw) { return date }
        let dayOnly = DateFormatter()
        dayOnly.locale = Locale(identifier: "en_US_POSIX")
        dayOnly.timeZone = utcTimeZone
        dayOnly.dateFormat = "yyyy-MM-dd"
        return dayOnly.date(from: raw)
    }

    static func isoDateString(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = utcTimeZone
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }

    static func resetAbsolute(_ date: Date, relativeTo now: Date = Date()) -> String {
        let calendar = Calendar.current
        let sameYear = calendar.component(.year, from: date) == calendar.component(.year, from: now)
        let formatter = DateFormatter()
        formatter.locale = currentLocale
        formatter.timeZone = .current
        if L10n.shared.language == .fr {
            formatter.dateFormat = sameYear ? "d MMM 'à' HH:mm" : "d MMM yyyy 'à' HH:mm"
        } else {
            formatter.dateFormat = sameYear ? "MMM d 'at' HH:mm" : "MMM d, yyyy 'at' HH:mm"
        }
        return formatter.string(from: date)
    }

    static func shortDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = currentLocale
        formatter.timeZone = .current
        formatter.dateFormat = L10n.shared.language == .fr ? "d MMM yyyy" : "MMM d, yyyy"
        return formatter.string(from: date)
    }

    static func timeOnly(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = currentLocale
        formatter.timeZone = .current
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: date)
    }

    static func resetRelative(_ date: Date, now: Date = Date()) -> String {
        let seconds = date.timeIntervalSince(now)
        if seconds <= 0 { return T("maintenant", "now") }
        let totalMinutes = Int(seconds / 60)
        if totalMinutes < 1 { return T("dans moins d'une minute", "in less than a minute") }
        let days = totalMinutes / 1440
        let hours = (totalMinutes % 1440) / 60
        let minutes = totalMinutes % 60
        if days >= 1 {
            if L10n.shared.language == .fr {
                return hours > 0 ? "dans \(days) j \(hours) h" : "dans \(days) j"
            }
            return hours > 0 ? "in \(days)d \(hours)h" : "in \(days)d"
        }
        if hours >= 1 {
            if L10n.shared.language == .fr {
                return minutes > 0 ? "dans \(hours) h \(minutes) min" : "dans \(hours) h"
            }
            return minutes > 0 ? "in \(hours)h \(minutes)min" : "in \(hours)h"
        }
        return L10n.shared.language == .fr ? "dans \(minutes) min" : "in \(minutes) min"
    }

    static func resetSummary(_ date: Date, now: Date = Date()) -> String {
        T("reset \(resetRelative(date, now: now)) · \(resetAbsolute(date, relativeTo: now))",
          "resets \(resetRelative(date, now: now)) · \(resetAbsolute(date, relativeTo: now))")
    }

    /// « à 22:58 », « hier à 22:58 » ou « le 26 déc. à 22:58 ».
    static func updatedText(_ date: Date, now: Date = Date()) -> String {
        let calendar = Calendar.current
        let time = timeOnly(date)
        if calendar.isDate(date, inSameDayAs: now) {
            return T("à \(time)", "at \(time)")
        }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now),
           calendar.isDate(date, inSameDayAs: yesterday) {
            return T("hier à \(time)", "yesterday at \(time)")
        }
        return T("le \(resetAbsolute(date, relativeTo: now))", "on \(resetAbsolute(date, relativeTo: now))")
    }

    static func ordinalDay(_ day: Int) -> String {
        if L10n.shared.language == .fr {
            return day == 1 ? "1er" : "\(day)"
        }
        let suffix: String
        switch day % 100 {
        case 11, 12, 13: suffix = "th"
        default:
            switch day % 10 {
            case 1: suffix = "st"
            case 2: suffix = "nd"
            case 3: suffix = "rd"
            default: suffix = "th"
            }
        }
        return "\(day)\(suffix)"
    }

    // MARK: Cycle RouterPlus

    /// Début et fin du cycle mensuel du Pass, à 00:00 UTC, avec un jour d'ancrage de 1 à 28.
    static func passCycle(anchorDay: Int, now: Date = Date()) -> (start: Date, end: Date) {
        let calendar = utcCalendar
        let day = min(28, max(1, anchorDay))
        let comps = calendar.dateComponents([.year, .month], from: now)
        let year = comps.year ?? 2026
        let month = comps.month ?? 1
        let firstOfMonth = calendar.date(from: DateComponents(year: year, month: month, day: 1)) ?? now
        let anchorThisMonth = calendar.date(byAdding: .day, value: day - 1, to: firstOfMonth) ?? firstOfMonth
        let start = now >= anchorThisMonth
            ? anchorThisMonth
            : (calendar.date(byAdding: .month, value: -1, to: anchorThisMonth) ?? anchorThisMonth)
        let end = calendar.date(byAdding: .month, value: 1, to: start) ?? start
        return (start, end)
    }

    // MARK: Tarif RouterPlus Pass

    static let passInputRatePerMillion = 0.30
    static let passCachedInputRatePerMillion = 0.006
    static let passOutputRatePerMillion = 1.20

    static func passCostUSD(inputTokens: Int64, cachedInputTokens: Int64, outputTokens: Int64) -> Double {
        let input = max(0, inputTokens)
        let cached = min(input, max(0, cachedInputTokens))
        let uncached = input - cached
        let output = max(0, outputTokens)
        let cost = (Double(uncached) * passInputRatePerMillion
                    + Double(cached) * passCachedInputRatePerMillion
                    + Double(output) * passOutputRatePerMillion) / 1_000_000.0
        return max(0, cost)
    }

    static func compactTokens(_ value: Int64) -> String {
        let number = Double(max(0, value))
        let billion = L10n.shared.language == .fr ? "Md" : "B"
        if number >= 1_000_000_000 {
            return String(format: "%.1f \(billion)", locale: currentLocale, number / 1_000_000_000)
        }
        if number >= 1_000_000 {
            return String(format: "%.1f M", locale: currentLocale, number / 1_000_000)
        }
        if number >= 1_000 {
            return String(format: "%.1f k", locale: currentLocale, number / 1_000)
        }
        return "\(Int64(number))"
    }

    static func integer(_ value: Double) -> String {
        let formatter = NumberFormatter()
        formatter.locale = currentLocale
        formatter.numberStyle = .decimal
        formatter.maximumFractionDigits = 0
        return formatter.string(from: NSNumber(value: value)) ?? "\(Int(value))"
    }

    static func shortPath(_ path: String) -> String {
        let home = NSHomeDirectory()
        if path.hasPrefix(home) { return "~" + path.dropFirst(home.count) }
        return path
    }
}
