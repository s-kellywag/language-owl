import Foundation

/// Every date in the app is a day in the learner's time zone (course.timeZone, else the phone's), never UTC's,
/// so "today" and the nightly agent's "tomorrow" agree.
enum DayClock {
    static var zone = TimeZone.current

    static var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = zone
        c.firstWeekday = 2 // Monday
        return c
    }

    private static func formatter(_ format: String, locale: Locale = Locale(identifier: "en_US_POSIX")) -> DateFormatter {
        let f = DateFormatter()
        f.locale = locale
        f.timeZone = zone
        f.calendar = calendar
        f.dateFormat = format
        return f
    }

    /// YYYY-MM-DD in the learner's zone.
    static func string(from date: Date) -> String { formatter("yyyy-MM-dd").string(from: date) }

    /// ISO 8601 with the zone's offset, for example 2026-12-01T19:12:00-05:00.
    static func timestamp(_ date: Date) -> String { formatter("yyyy-MM-dd'T'HH:mm:ssxxx").string(from: date) }

    /// Midday on a YYYY-MM-DD string (midday avoids any edge at midnight).
    static func date(from day: String) -> Date? { formatter("yyyy-MM-dd HH:mm").date(from: day + " 12:00") }

    /// The learner's day of a stored timestamp.
    static func day(ofTimestamp ts: String) -> String {
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime]
        if let d = iso.date(from: ts) { return string(from: d) }
        return String(ts.prefix(10))
    }

    static func add(days: Int, to day: String) -> String {
        guard let d = date(from: day), let r = calendar.date(byAdding: .day, value: days, to: d) else { return day }
        return string(from: r)
    }

    /// Whole days from a to b (b minus a).
    static func daysBetween(_ a: String, _ b: String) -> Int {
        guard let da = date(from: a), let db = date(from: b) else { return 0 }
        return calendar.dateComponents([.day], from: da, to: db).day ?? 0
    }

    /// Monday of the week that holds the given day.
    static func weekStart(of day: String) -> String {
        guard let d = date(from: day) else { return day }
        let wd = calendar.component(.weekday, from: d) // 1 = Sunday
        return add(days: -((wd + 5) % 7), to: day)
    }

    /// Long readable form for headers, for example "Tuesday, December 1".
    static func display(_ day: String) -> String {
        guard let d = date(from: day) else { return day }
        return formatter("EEEE, MMMM d").string(from: d)
    }

    /// The same day written in the course's language, for example "martes, 1 de diciembre".
    static func displayTarget(_ day: String) -> String {
        guard let d = date(from: day) else { return day }
        let f = formatter("", locale: Lang.locale)
        f.setLocalizedDateFormatFromTemplate("EEEEdMMMM")
        return f.string(from: d)
    }

    /// The course's own greeting for the hour.
    static func greeting(_ date: Date, words: Course.UIWords) -> String {
        let h = calendar.component(.hour, from: date)
        return h < 12 ? words.greetingMorning : (h < 18 ? words.greetingAfternoon : words.greetingEvening)
    }

    /// A short date that never breaks mid-token, for example "1 Dec".
    static func short(_ day: String) -> String {
        guard let d = date(from: day) else { return day }
        return formatter("d MMM").string(from: d)
    }
}
