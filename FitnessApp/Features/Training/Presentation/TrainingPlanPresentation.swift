import Foundation

enum TrainingPlanPresentation {
    struct Window: Equatable {
        let startLocalDay: String
        let endLocalDay: String
        let timeZone: TimeZone

        var startDate: Date { TrainingLocalDate.date(startLocalDay, timeZone: timeZone)! }
        var endDate: Date { TrainingLocalDate.date(endLocalDay, timeZone: timeZone)! }
        var label: String { "\(startLocalDay) 至 \(endLocalDay)" }

        func status(on now: Date = .now) -> String {
            let today = TrainingLocalDate.key(now, timeZone: timeZone)
            if today < startLocalDay { return "待生效编排" }
            if today > endLocalDay { return "历史编排" }
            return "当前编排"
        }
    }

    static func window(for revision: TrainingProgramRevision) -> Window {
        if let source = revision.snapshot?.confirmedImport,
           let zone = TimeZone(identifier: source.timeZoneIdentifier),
           TrainingLocalDate.date(source.startLocalDay, timeZone: zone) != nil,
           TrainingLocalDate.date(source.endLocalDay, timeZone: zone) != nil,
           source.startLocalDay <= source.endLocalDay {
            return Window(startLocalDay: source.startLocalDay, endLocalDay: source.endLocalDay, timeZone: zone)
        }
        return Window(startLocalDay: FatLossCalendar.label(revision.effectiveDate),
            endLocalDay: FatLossCalendar.label(FatLossCalendar.adding(6, to: revision.effectiveDate)),
            timeZone: FatLossCalendar.calendar.timeZone)
    }

    static func cardioDraft(scheduleID: UUID, links: [ProgramWorkoutLink],
                            revisions: [TrainingProgramRevision]) -> ProgramCardioDraft? {
        guard let link = links.first(where: { $0.scheduledWorkoutID == scheduleID }),
              let revisionID = link.trainingProgramRevisionID,
              let revision = revisions.first(where: { $0.id == revisionID }) else { return nil }
        return revision.snapshot?.cardioWorkouts.first { $0.code == link.templateCode }
    }

    static func isJumpRope(_ cardio: ProgramCardioDraft, exercises: [Exercise]) -> Bool {
        if let exerciseID = cardio.catalogExerciseID {
            guard let exercise = exercises.first(where: { $0.id == exerciseID }) else { return false }
            return exercise.equipment == "跳绳" && exercise.volumeUnit == .second
        }
        return cardio.code.hasPrefix("ROPE_")
    }

    static func firstScheduledLocalDay(snapshot: TrainingProgramSnapshot, source: ConfirmedTrainingPlanSource) -> String {
        let zone = TimeZone(identifier: source.timeZoneIdentifier) ?? .current
        guard let start = MealLocalDay.date(source.startLocalDay, timeZone: zone),
              let firstOffset = (snapshot.strengthWorkouts.map(\.weekday) + snapshot.cardioWorkouts.map(\.weekday))
                .map({ ($0 + 5) % 7 }).min() else { return source.startLocalDay }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        return TrainingLocalDate.key(calendar.date(byAdding: .day, value: firstOffset, to: start)!, timeZone: zone)
    }

    static func selectedRevision(in revisions: [TrainingProgramRevision], selectedID: UUID?, now: Date = .now) -> TrainingProgramRevision? {
        if let selected = revisions.first(where: { $0.id == selectedID }) { return selected }
        let today = FatLossCalendar.day(now)
        let ordered = revisions.sorted {
            if $0.effectiveDate == $1.effectiveDate { return $0.revision > $1.revision }
            return $0.effectiveDate > $1.effectiveDate
        }
        if let current = ordered.first(where: { revision in
            if revision.snapshot?.confirmedImport != nil {
                let period = window(for: revision)
                return period.startLocalDay <= TrainingLocalDate.key(now, timeZone: period.timeZone)
            }
            return revision.effectiveDate <= today
        }) { return current }
        guard let firstFutureDate = ordered.last?.effectiveDate else { return nil }
        return ordered.first { $0.effectiveDate == firstFutureDate }
    }

    static func initialActualDate(selectedDate: Date, now: Date = .now) -> Date {
        min(selectedDate, now)
    }

    static func requiredRoundCount(for cardio: ProgramCardioDraft) -> Int {
        let requiredIntervals = cardio.intervals.components(separatedBy: "；状态良好可加").first ?? cardio.intervals
        return requiredIntervals
            .split(separator: "轮", omittingEmptySubsequences: false)
            .dropLast()
            .compactMap { segment in
                segment.split(whereSeparator: { !$0.isNumber }).last.flatMap { Int($0) }
            }
            .reduce(0, +)
    }

    static func roundedElapsedMinutes(for cardio: ProgramCardioDraft) -> Int {
        let seconds = cardio.elapsedSeconds ?? cardio.activeSeconds ?? 0
        return (seconds + 59) / 60
    }

    static func cardioVolumeSummary(_ cardio: ProgramCardioDraft, separator: String = " / ") -> String {
        let rounds = requiredRoundCount(for: cardio)
        if rounds > 0 {
            return "\(rounds) 轮\(separator)约 \(roundedElapsedMinutes(for: cardio)) 分钟"
        }
        if cardio.elapsedSeconds == nil,
           let lower = cardio.activeSeconds, let upper = cardio.activeSecondsUpper, upper > lower {
            return "\((lower + 59) / 60)–\((upper + 59) / 60) 分钟"
        }
        return "约 \(roundedElapsedMinutes(for: cardio)) 分钟"
    }
}
