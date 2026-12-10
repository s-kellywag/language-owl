import Foundation
import UserNotifications

/// A local notification at the time the learner picks. No default time; permission is asked only when a time is set.
/// Scheduled as the next 14 separate days, so a day already finished can be left out.
enum ReminderScheduler {
    static let idPrefix = "daily-reminder-"

    static func body(minutes: Int) -> String { "Today's session is ready (\(minutes) min)." }

    static func requests(hour: Int, minute: Int, today: String, todayDone: Bool, title: String, minutes: Int,
                         days: Int = 14) -> [UNNotificationRequest] {
        (0..<days).compactMap { offset in
            if offset == 0 && todayDone { return nil }
            let day = DayClock.add(days: offset, to: today)
            let parts = day.split(separator: "-").compactMap { Int($0) }
            guard parts.count == 3 else { return nil }
            var dc = DateComponents()
            dc.timeZone = DayClock.zone
            dc.year = parts[0]; dc.month = parts[1]; dc.day = parts[2]
            dc.hour = hour; dc.minute = minute
            let content = UNMutableNotificationContent()
            content.title = title
            content.body = body(minutes: minutes)
            return UNNotificationRequest(identifier: idPrefix + day, content: content,
                                         trigger: UNCalendarNotificationTrigger(dateMatching: dc, repeats: false))
        }
    }

    static func requestPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert])) ?? false
    }

    static func reschedule(hour: Int, minute: Int, today: String, todayDone: Bool, title: String, minutes: Int) async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests()
        center.removePendingNotificationRequests(withIdentifiers: pending.map(\.identifier).filter { $0.hasPrefix(idPrefix) })
        for r in requests(hour: hour, minute: minute, today: today, todayDone: todayDone, title: title, minutes: minutes) {
            try? await center.add(r)
        }
    }

    static func clear() async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests()
        center.removePendingNotificationRequests(withIdentifiers: pending.map(\.identifier).filter { $0.hasPrefix(idPrefix) })
    }
}
