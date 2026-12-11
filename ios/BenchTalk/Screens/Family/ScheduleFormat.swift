import Foundation

/// The schedule's words for days and times, as the web writes them
/// (app/utils/dates.ts). The API sends calendar days ("2026-12-12") and wall
/// clock times ("09:00") at the field, never instants, so nothing here
/// converts time zones: 9:00 at the field is 9:00 on the card.
nonisolated enum ScheduleFormat {
    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "en_US")
        return calendar
    }()

    private static func day(_ iso: String) -> Date? { APIDate.day(iso, calendar: calendar) }

    private static func format(_ iso: String, _ template: String) -> String? {
        guard let date = day(iso) else { return nil }
        return (formatters[template] ?? makeFormatter(template)).string(from: date)
    }

    /// One formatter per template this file uses, made once. Making a
    /// DateFormatter is slow, and every schedule card asks for several dates
    /// as it scrolls into view. The dictionary never changes, and a formatter
    /// that's set up is safe to use from any thread.
    nonisolated(unsafe) private static let formatters: [String: DateFormatter] = Dictionary(
        uniqueKeysWithValues: ["MMMd", "MMMdyyyy", "EEE", "EEEE", "EEEMMMd", "EEEEMMMMd"].map { ($0, makeFormatter($0)) }
    )

    private static func makeFormatter(_ template: String) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.locale = calendar.locale
        formatter.setLocalizedDateFormatFromTemplate(template)
        return formatter
    }

    /// "Due Dec 5", with the year only when it isn't `today`'s, and whether
    /// it's past (app/utils/tasks.ts dueLabel).
    static func due(_ iso: String, today: String) -> (text: String, overdue: Bool) {
        let sameYear = iso.prefix(4) == today.prefix(4)
        return ("Due \(format(iso, sameYear ? "MMMd" : "MMMdyyyy") ?? iso)", !today.isEmpty && iso < today)
    }

    /// "9:00 AM" from "09:00"; nil for nil or anything else.
    static func time(_ hhmm: String?) -> String? {
        guard let hhmm else { return nil }
        let parts = hhmm.split(separator: ":").compactMap { Int($0) }
        guard parts.count >= 2, (0..<24).contains(parts[0]), (0..<60).contains(parts[1]) else { return nil }
        let hour = parts[0] % 12 == 0 ? 12 : parts[0] % 12
        return "\(hour):\(String(format: "%02d", parts[1])) \(parts[0] < 12 ? "AM" : "PM")"
    }

    /// "5:30 – 7:00 PM", or the start alone. Both AM/PM marks when they differ.
    static func timeRange(_ start: String?, _ end: String?) -> String? {
        guard let from = time(start) else { return nil }
        guard let to = time(end) else { return from }
        if from.suffix(2) == to.suffix(2) { return "\(from.dropLast(3)) – \(to)" }
        return "\(from) – \(to)"
    }

    /// The card's time line: a game's start, a practice's range.
    static func eventTime(_ type: EventType, start: String?, end: String?) -> String? {
        type == .practice ? timeRange(start, end) : time(start)
    }

    /// "SAT" for the date tile.
    static func weekdayShort(_ iso: String) -> String { format(iso, "EEE")?.uppercased() ?? "" }

    /// "12" for the date tile.
    static func dayOfMonth(_ iso: String) -> String { day(iso).map { String(calendar.component(.day, from: $0)) } ?? "" }

    /// "Saturday, December 12"
    static func longDate(_ iso: String) -> String { format(iso, "EEEEMMMMd") ?? iso }

    /// "Sat, Dec 12"
    static func shortDate(_ iso: String) -> String { format(iso, "EEEMMMd") ?? iso }

    /// "Saturday"
    static func weekday(_ iso: String) -> String { format(iso, "EEEE") ?? iso }

    /// "Today" or "Tomorrow", from the server's today; nil otherwise.
    static func relative(_ iso: String, today: String) -> String? {
        guard let date = day(iso), let now = day(today) else { return nil }
        switch calendar.dateComponents([.day], from: now, to: date).day {
        case 0: return "Today"
        case 1: return "Tomorrow"
        default: return nil
        }
    }

    /// "Dec 12 – 13", "Dec 31 – Jan 1", or "Dec 12" for one day.
    static func dateSpan(_ start: String, _ end: String) -> String {
        guard start != end, let first = day(start), let last = day(end) else { return format(start, "MMMd") ?? start }
        let sameMonth = calendar.component(.month, from: first) == calendar.component(.month, from: last)
        let endText = sameMonth ? String(calendar.component(.day, from: last)) : (format(end, "MMMd") ?? end)
        return "\(format(start, "MMMd") ?? start) – \(endText)"
    }

    /// "before the game", "during practice"
    static func timing(_ timing: EventJob.Timing?, _ type: EventType) -> String? {
        guard let timing, timing != .unknown else { return nil }
        return "\(timing.rawValue) \(type == .game ? "the game" : "practice")"
    }
}
