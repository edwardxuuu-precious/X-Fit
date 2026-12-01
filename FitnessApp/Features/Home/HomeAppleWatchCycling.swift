import SwiftUI

struct HomeAppleWatchCycling {
    struct ManualRecord: Identifiable {
        let ride: ManualCyclingRide
        let session: WorkoutSession
        let schedule: ScheduledWorkout?
        let summary: CardioWorkoutSummary

        var id: UUID { ride.id }
    }

    struct Entry: Identifiable {
        let ride: AppleWatchRide
        var linked: ManualRecord?
        var candidates: [ManualRecord] = []

        var id: UUID { ride.id }
    }

    let entries: [Entry]

    var completed: [Entry] { entries.filter { $0.candidates.isEmpty } }
    var toReview: [Entry] { entries.filter { !$0.candidates.isEmpty } }
    var linkedSessionIDs: Set<UUID> { Set(entries.compactMap { $0.linked?.id }) }

    init(rides: [AppleWatchRide], choices: [UUID: AppleWatchRideChoice],
         localDay: String, entries: [TrainingScheduleMonthContent.Entry], localExercises: [SessionExercise], logs: [SetLog]) {
        let dayRides = rides.filter { $0.localDay == localDay }
        guard !dayRides.isEmpty else {
            self.entries = []
            return
        }

        let recordedSessionIDs = Set(logs.filter {
            $0.isCompleted && !$0.isWarmup && $0.actualReps > 0 && $0.actualEntrySource != .blank
        }.map(\.sessionID))
        let manualRecords = entries.compactMap { entry -> ManualRecord? in
            guard case let .session(session, schedule) = entry,
                  session.status == .completed, recordedSessionIDs.contains(session.id),
                  let summary = CardioWorkoutPresentation.actual(session, exercises: localExercises, logs: logs),
                  summary.durationSeconds != nil
            else { return nil }

            let kind: AppleWatchCyclingKind
            switch summary.symbolName {
            case "figure.outdoor.cycle": kind = .outdoor
            case "figure.indoor.cycle": kind = .indoor
            default: return nil
            }
            return ManualRecord(ride: ManualCyclingRide(id: session.id, localDay: localDay, kind: kind),
                session: session, schedule: schedule, summary: summary)
        }

        let rideByID = Dictionary(uniqueKeysWithValues: dayRides.map { ($0.id, $0) })
        let manualByID = Dictionary(uniqueKeysWithValues: manualRecords.map { ($0.id, $0) })
        let linkedIDs = Set(choices.compactMap { rideID, choice -> UUID? in
            guard case let .linked(manualID) = choice,
                  let ride = rideByID[rideID],
                  let record = manualByID[manualID],
                  record.ride.canMatch(ride) else { return nil }
            return manualID
        })
        self.entries = dayRides.map { ride in
            let compatible = manualRecords.filter { $0.ride.canMatch(ride) }
            switch choices[ride.id] {
            case let .linked(id): return Entry(ride: ride, linked: compatible.first { $0.id == id })
            case .separate: return Entry(ride: ride)
            case nil: return Entry(ride: ride, candidates: compatible.filter { !linkedIDs.contains($0.id) })
            }
        }
    }
}

struct AppleWatchCyclingFields: View {
    let ride: AppleWatchRide
    var detailed = false

    private var startTime: String {
        let clock = DateFormatter()
        clock.locale = Locale(identifier: "en_US_POSIX")
        clock.calendar = Calendar(identifier: .gregorian)
        clock.timeZone = TimeZone(identifier: ride.timeZoneIdentifier) ?? .gmt
        clock.dateFormat = detailed ? "M月d日 HH:mm" : "HH:mm"
        return clock.string(from: ride.startDate)
    }

    var body: some View {
        let duration = Duration.seconds(ride.duration).formatted(.units(allowed: [.hours, .minutes, .seconds],
            width: .abbreviated).locale(Locale(identifier: "zh_Hans_CN")))
        let distance = ride.distanceMeters.map {
            ($0 / 1_000).formatted(.number.precision(.fractionLength(0...2))) + " 公里"
        }
        let heartRate = ride.averageHeartRate.map {
            $0.formatted(.number.precision(.fractionLength(0))) + " 次/分"
        }
        VStack(alignment: .leading, spacing: detailed ? 12 : 5) {
            field("开始时间", startTime, id: "开始时间")
            field("实际运动时长", duration, id: "运动时长")
            field("距离", distance ?? "暂无数据", id: "距离")
            field("平均心率", heartRate ?? "暂无数据", id: "平均心率")
        }
        .font(detailed ? .subheadline : .caption)
    }

    private func field(_ label: String, _ value: String, id: String) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline) {
                Text(label).foregroundStyle(EditorialTheme.muted)
                Spacer(minLength: 8)
                Text(value).fontWeight(.medium).monospacedDigit().fixedSize()
                    .accessibilityIdentifier("Apple Watch 骑行-" + id)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(label).foregroundStyle(EditorialTheme.muted)
                Text(value).fontWeight(.medium).monospacedDigit()
                    .accessibilityIdentifier("Apple Watch 骑行-" + id)
            }
        }
    }
}

extension AppleWatchRide {
    var title: String {
        switch kind {
        case .indoor: return "室内骑行"
        case .outdoor: return "户外骑行"
        case nil: return "骑行"
        }
    }

    var symbolName: String {
        switch kind {
        case .indoor: return "figure.indoor.cycle"
        case .outdoor: return "figure.outdoor.cycle"
        case nil: return "bicycle"
        }
    }
}
