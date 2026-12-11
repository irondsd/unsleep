import Foundation

struct QuietHours {
    var enabled: Bool
    var start: Int
    var end: Int

    init(enabled: Bool, start: Int, end: Int) {
        self.enabled = enabled
        self.start = start
        self.end = end
    }

    init(defaults: UserDefaults) {
        enabled = defaults.bool(forKey: "quietHoursEnabled")
        start = Self.savedMinute("quietHoursStart", fallback: 23 * 60, defaults: defaults)
        end = Self.savedMinute("quietHoursEnd", fallback: 7 * 60, defaults: defaults)
    }

    func save(to defaults: UserDefaults) {
        defaults.set(start, forKey: "quietHoursStart")
        defaults.set(end, forKey: "quietHoursEnd")
        defaults.set(enabled, forKey: "quietHoursEnabled")
    }

    func contains(_ date: Date, calendar: Calendar = .autoupdatingCurrent) -> Bool {
        guard enabled, start != end else { return false }
        let minute = Self.minuteOfDay(for: date, calendar: calendar)
        if start < end { return minute >= start && minute < end }
        return minute >= start || minute < end
    }

    static func minuteOfDay(for date: Date, calendar: Calendar) -> Int {
        calendar.component(.hour, from: date) * 60 + calendar.component(.minute, from: date)
    }

    private static func savedMinute(_ key: String, fallback: Int, defaults: UserDefaults) -> Int {
        guard let value = defaults.object(forKey: key) as? Int, (0..<1440).contains(value) else {
            return fallback
        }
        return value
    }
}
