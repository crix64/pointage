// Pointage/Utils/Fmt.swift
// Formats de dates et de durées en français.

import Foundation

enum Fmt {
    static let fr = Locale(identifier: "fr_FR")

    static let frCalendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.locale = fr
        return c
    }()

    static let time: DateFormatter = make("HH:mm")
    static let timeSeconds: DateFormatter = make("HH:mm:ss")
    private static let longDateFormatter: DateFormatter = make("EEEE d MMMM yyyy")
    private static let shortDateFormatter: DateFormatter = make("EEE d MMM")
    private static let dateTimeFormatter: DateFormatter = make("dd/MM/yyyy HH:mm")

    private static func make(_ format: String) -> DateFormatter {
        let f = DateFormatter()
        f.locale = fr
        f.dateFormat = format
        return f
    }

    static func longDate(_ date: Date) -> String {
        longDateFormatter.string(from: date).capitalizedFirst
    }

    static func longDate(dayKey: String) -> String {
        guard let date = DayKey.date(from: dayKey) else { return dayKey }
        return longDate(date)
    }

    static func shortDate(_ date: Date) -> String {
        shortDateFormatter.string(from: date).capitalizedFirst
    }

    static func shortDate(dayKey: String) -> String {
        guard let date = DayKey.date(from: dayKey) else { return dayKey }
        return shortDate(date)
    }

    static func dateTime(_ date: Date) -> String {
        dateTimeFormatter.string(from: date)
    }

    /// Nom du jour pour `weekday` (1 = dimanche … 7 = samedi).
    static func weekdayName(_ weekday: Int) -> String {
        let symbols = frCalendar.weekdaySymbols
        let i = (weekday - 1) % 7
        return symbols.indices.contains(i) ? symbols[i].capitalizedFirst : ""
    }

    static func hm(minutes: Int) -> String {
        String(format: "%02d:%02d", minutes / 60, minutes % 60)
    }

    static func date(fromMinutes minutes: Int) -> Date {
        let today = Calendar.current.startOfDay(for: Date())
        return Calendar.current.date(byAdding: .minute, value: minutes, to: today) ?? today
    }

    static func minutes(from date: Date) -> Int {
        let c = Calendar.current.dateComponents([.hour, .minute], from: date)
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }

    static func duration(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds) / 60)
        let h = total / 60
        let m = total % 60
        if h == 0 { return "\(m) min" }
        return String(format: "%d h %02d", h, m)
    }
}

extension String {
    var capitalizedFirst: String {
        guard let first else { return self }
        return first.uppercased() + dropFirst()
    }
}
