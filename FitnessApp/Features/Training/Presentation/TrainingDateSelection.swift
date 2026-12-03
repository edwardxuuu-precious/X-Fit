import Foundation
import Observation

enum TrainingLocalDate {
    private static let calendarLock = NSLock()
    private static var cachedCalendars: [String: Calendar] = [:]

    static func gregorianCalendar(for timeZone: TimeZone = .current) -> Calendar {
        let id = timeZone.identifier
        calendarLock.lock()
        if let existing = cachedCalendars[id] {
            calendarLock.unlock()
            return existing
        }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        cachedCalendars[id] = calendar
        calendarLock.unlock()
        return calendar
    }

    static func key(_ date: Date, timeZone: TimeZone = .current) -> String {
        let calendar = gregorianCalendar(for: timeZone)
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        let year = parts.year ?? 0
        let month = parts.month ?? 0
        let day = parts.day ?? 0
        let y = (0..<1000).contains(year) ? String(format: "%04d", year) : "\(year)"
        let m = month < 10 ? "0\(month)" : "\(month)"
        let d = day < 10 ? "0\(day)" : "\(day)"
        return "\(y)-\(m)-\(d)"
    }

    static func date(_ key: String, timeZone: TimeZone = .current) -> Date? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        let calendar = gregorianCalendar(for: timeZone)
        guard let date = calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12)),
              Self.key(date, timeZone: timeZone) == key else { return nil }
        return date
    }

    private static let chineseNarrowWeekdays = ["日", "一", "二", "三", "四", "五", "六"]

    static func chineseNarrowWeekday(_ date: Date, timeZone: TimeZone = .current) -> String {
        let calendar = gregorianCalendar(for: timeZone)
        let index = calendar.component(.weekday, from: date) - 1
        guard chineseNarrowWeekdays.indices.contains(index) else { return "" }
        return chineseNarrowWeekdays[index]
    }
}

/// Civil-day offsets keep the lazy scroll content stable while the user is moving it.
struct TrainingDateStripTimeline {
    static let offsets = -36_525...36_525
    let anchor: Date
    let timeZone: TimeZone

    init(around date: Date, timeZone: TimeZone) {
        self.timeZone = timeZone
        anchor = TrainingLocalDate.date(TrainingLocalDate.key(date, timeZone: timeZone), timeZone: timeZone) ?? date
    }

    func date(at offset: Int) -> Date {
        let calendar = TrainingLocalDate.gregorianCalendar(for: timeZone)
        guard let date = calendar.date(byAdding: .day, value: offset, to: anchor) else {
            preconditionFailure("日期超出公历可表示范围")
        }
        return date
    }

    func offset(of date: Date) -> Int {
        let calendar = TrainingLocalDate.gregorianCalendar(for: timeZone)
        let localDate = TrainingLocalDate.date(TrainingLocalDate.key(date, timeZone: timeZone), timeZone: timeZone) ?? date
        return calendar.dateComponents([.day], from: anchor, to: localDate).day ?? 0
    }

    func contains(_ date: Date) -> Bool { Self.offsets.contains(offset(of: date)) }
}

enum TrainingHistoricalDateEditing {
    static func apply(to session: WorkoutSession, originalStartedAt: Date, editedStartedAt: Date,
                      calendar: Calendar = .current) {
        guard !calendar.isDate(originalStartedAt, inSameDayAs: editedStartedAt) else { return }
        session.plannedDate = calendar.startOfDay(for: editedStartedAt)
        session.trainingLocalDay = TrainingLocalDate.key(editedStartedAt, timeZone: calendar.timeZone)
        session.trainingTimeZoneIdentifier = calendar.timeZone.identifier
    }

    static func plannedDate(original: Date, originalStartedAt: Date, editedStartedAt: Date,
                            calendar: Calendar = .current) -> Date {
        calendar.isDate(originalStartedAt, inSameDayAs: editedStartedAt)
            ? original : calendar.startOfDay(for: editedStartedAt)
    }
}

/// Shared presentation selection, not a rewrite of stored workout dates.
@MainActor @Observable
final class TrainingDateSelection {
    static let shared = TrainingDateSelection()

    enum RefreshReason { case foreground, dayOrTimeZoneChanged, returnFromDetail, explicitToday }
    private(set) var selectedLocalDay: String
    private(set) var todayLocalDay: String
    private(set) var timeZone: TimeZone
    private(set) var scrollRevision = 0

    var selectedDate: Date { TrainingLocalDate.date(selectedLocalDay, timeZone: timeZone) ?? .now }
    var today: Date { TrainingLocalDate.date(todayLocalDay, timeZone: timeZone) ?? .now }

    init(now: Date = .now, timeZone: TimeZone = .current) {
        let day = TrainingLocalDate.key(now, timeZone: timeZone)
        selectedLocalDay = day
        todayLocalDay = day
        self.timeZone = timeZone
    }

    func select(localDay: String, scrollToSelection: Bool = false) {
        guard TrainingLocalDate.date(localDay, timeZone: timeZone) != nil else { return }
        selectedLocalDay = localDay
        if scrollToSelection {
            scrollRevision += 1
        }
    }

    func shiftWeek(by weeks: Int) {
        let calendar = TrainingLocalDate.gregorianCalendar(for: timeZone)
        guard let date = calendar.date(byAdding: .day, value: weeks * 7, to: selectedDate) else { return }
        select(localDay: TrainingLocalDate.key(date, timeZone: timeZone))
    }

    static func weekSwipeDirection(horizontal: CGFloat, vertical: CGFloat) -> Int? {
        guard abs(horizontal) >= 50, abs(horizontal) > abs(vertical) * 1.5 else { return nil }
        return horizontal < 0 ? 1 : -1
    }

    func refresh(now: Date = .now, timeZone: TimeZone = .current, reason: RefreshReason,
                 hasActiveSession: Bool = false, isEditing: Bool = false, isShowingDetail: Bool = false) {
        todayLocalDay = TrainingLocalDate.key(now, timeZone: timeZone)
        self.timeZone = timeZone
        guard reason != .returnFromDetail else { return }
        guard reason == .explicitToday || (!hasActiveSession && !isEditing && !isShowingDetail) else { return }
        selectedLocalDay = todayLocalDay
        scrollRevision += 1
    }
}
