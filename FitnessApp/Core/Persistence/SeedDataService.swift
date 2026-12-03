import Foundation
import SwiftData

@MainActor
enum SeedDataService {
    enum StartupPreparationOutcome: Equatable {
        case completed
        case deferred
    }

    static func prepareIfNeeded(
        in context: ModelContext,
        allowInitialSeed: Bool = true
    ) throws {
        _ = try prepareIfNeededWithOutcome(in: context, allowInitialSeed: allowInitialSeed)
    }

    @discardableResult
    static func prepareIfNeededWithOutcome(
        in context: ModelContext,
        allowInitialSeed: Bool = true
    ) throws -> StartupPreparationOutcome {
        let recovery = try ConfirmedProgramPlanRecovery.apply(in: context)
        guard recovery != .deferredPendingChanges, recovery != .deferredActiveWorkout else {
            return .deferred
        }
        let cleanup = try ArchivedExerciseCleanup.apply(in: context)
        let exerciseDescriptor = FetchDescriptor<Exercise>()
        let existingExercises = try context.fetch(exerciseDescriptor)
        var hasExercises = !existingExercises.isEmpty

        if existingExercises.isEmpty, allowInitialSeed {
            try seedStarterProgram(in: context)
            hasExercises = true
        }

        if hasExercises, try context.fetch(FetchDescriptor<NutritionTarget>()).isEmpty {
            context.insert(NutritionTarget())
        }

        try WeightedExerciseIdentityMigration.applyConfirmedCorrections(in: context)
        try ExerciseCatalogService.consolidateConfirmedSquatDuplicate(in: context)
        try ExerciseCatalogService.consolidateConfirmedAliases(in: context)
        try ExerciseCatalogService.consolidateConfirmedCatalogAndCardioSplit(in: context)
        try ScheduleService.reconcileConfirmedEarlyBackSession20261201(in: context)
        try BodyweightVolumeMigration.applyConfirmedAllowlist(in: context)
        // A cloud-restore placeholder must remain empty when initial seeding is
        // disabled. Supplements extend an existing catalog; they cannot seed one.
        if hasExercises {
            _ = try ExerciseCatalogService.ensureNotesCatalogSupplement(in: context)
        }
        normalizeImportedWorkoutNames(in: context)
        if hasExercises, TrainingPreferenceService.isRegistered(in: context) {
            #if DEBUG
            let includeAlternating = !CloudSyncRuntime.isUITesting || CommandLine.arguments.contains("--ui-testing-coach-week-alternating")
            let includeFullBody = includeAlternating && (!CloudSyncRuntime.isUITesting || CommandLine.arguments.contains("--ui-testing-coach-week-full-body"))
            let includeStandardTail = !CloudSyncRuntime.isUITesting
            #else
            let includeAlternating = true
            let includeFullBody = true
            let includeStandardTail = true
            #endif
            try TrainingPreferenceService.ensureStartupPreferences(
                in: context,
                includeAlternating: includeAlternating,
                includeFullBody: includeFullBody,
                includeStandardTail: includeStandardTail
            )
        }
        try ScheduleService.refreshUpcoming(in: context)
        if context.hasChanges {
            try context.save()
        }
        return cleanup == .delayed ? .deferred : .completed
    }

    static func normalizedImportedWorkoutName(_ name: String) -> String {
        let suffixes = [" (Notes)", "（Notes）"]
        for suffix in suffixes where name.hasSuffix(suffix) {
            return String(name.dropLast(suffix.count))
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return name
    }

    private static func normalizeImportedWorkoutNames(in context: ModelContext) {
        guard let sessions = try? context.fetch(FetchDescriptor<WorkoutSession>()) else { return }
        for session in sessions where !session.importIdentifier.isEmpty {
            let normalized = normalizedImportedWorkoutName(session.templateName)
            if session.templateName != normalized {
                session.templateName = normalized
            }
        }
    }

    private static func seedStarterProgram(in context: ModelContext) throws {
        let usesCanonicalArtworkIDs = CommandLine.arguments.contains("--ui-testing-real-artwork-plan")
        func starterID(_ canonical: String) -> UUID {
            usesCanonicalArtworkIDs ? UUID(uuidString: canonical)! : UUID()
        }
        let exercises = [
            Exercise(id: starterID("270D5AE7-50F8-41ED-8A7E-8AE62576A607"), name: "杠铃卧推", muscleGroup: "胸部", equipment: "杠铃", defaultRestSeconds: 120),
            Exercise(id: starterID("63B78B46-BEC4-4710-8590-66A0E22C963D"), name: "上斜哑铃卧推", muscleGroup: "胸部", equipment: "哑铃", defaultRestSeconds: 90),
            Exercise(id: starterID("7BA6E768-A39E-4320-9940-D3F0C9D16A42"), name: usesCanonicalArtworkIDs ? "坐姿哑铃肩推" : "坐姿推举", muscleGroup: "肩部", equipment: "哑铃", defaultRestSeconds: 90),
            Exercise(id: starterID("BD28555C-EFC5-49A6-B267-5BF091C103FC"), name: "绳索下压", muscleGroup: "手臂", equipment: "龙门架", defaultRestSeconds: 60),
            Exercise(id: starterID("0150D49D-47CE-41E6-8E8F-27686C97280D"), name: "高位下拉", muscleGroup: "背部", equipment: "器械", defaultRestSeconds: 90),
            Exercise(id: starterID("45E9FB98-22C0-42EC-A9F4-FF848B786F2C"), name: "坐姿划船", muscleGroup: "背部", equipment: "器械", defaultRestSeconds: 90),
            Exercise(id: starterID("419F076E-F9D7-44C2-A6F0-31452FEC7F7A"), name: "面拉", muscleGroup: "肩部", equipment: "龙门架", defaultRestSeconds: 60),
            Exercise(id: starterID("0F843F55-D5D8-417A-B884-13D133D4CD27"), name: "哑铃弯举", muscleGroup: "手臂", equipment: "哑铃", defaultRestSeconds: 60),
            Exercise(name: "深蹲", muscleGroup: "腿部", equipment: "杠铃", defaultRestSeconds: 150),
            Exercise(id: starterID("08F996C2-F996-40FD-B69C-6BDD064EA720"), name: "罗马尼亚硬拉", muscleGroup: "腿部", equipment: "杠铃", defaultRestSeconds: 120),
            Exercise(id: starterID("906A3E8D-E6FF-4AD1-8BFC-E33B4F471675"), name: "腿举", muscleGroup: "腿部", equipment: "器械", defaultRestSeconds: 90),
            Exercise(id: starterID("9324DF5F-ADFF-4E7E-ADF9-338E78CCBE9E"), name: "站姿提踵", muscleGroup: "小腿", equipment: "器械", defaultRestSeconds: 60)
        ]
        exercises.forEach(context.insert)

        let todayWeekday = Date.now.weekdayNumber
        let push = WorkoutTemplate(name: "推 · 胸肩三头", weekday: todayWeekday, isActive: false)
        let pull = WorkoutTemplate(name: "拉 · 背部二头", weekday: Date.now.addingDays(2).weekdayNumber, isActive: false)
        let legs = WorkoutTemplate(name: "腿 · 下肢力量", weekday: Date.now.addingDays(4).weekdayNumber, isActive: false)
        [push, pull, legs].forEach(context.insert)

        add(push, exercises: [
            (exercises[0], 3, 8, 12, 40, 120),
            (exercises[1], 3, 8, 12, 16, 90),
            (exercises[2], 3, 8, 12, 12, 90),
            (exercises[3], 3, 10, 15, 15, 60)
        ], to: context)

        add(pull, exercises: [
            (exercises[4], 3, 8, 12, 35, 90),
            (exercises[5], 3, 8, 12, 35, 90),
            (exercises[6], 3, 12, 15, 12.5, 60),
            (exercises[7], 3, 10, 15, 10, 60)
        ], to: context)

        add(legs, exercises: [
            (exercises[8], 3, 6, 10, 50, 150),
            (exercises[9], 3, 8, 12, 45, 120),
            (exercises[10], 3, 10, 15, 60, 90),
            (exercises[11], 4, 10, 15, 30, 60)
        ], to: context)
    }

    private static func add(
        _ template: WorkoutTemplate,
        exercises: [(Exercise, Int, Int, Int, Double, Int)],
        to context: ModelContext
    ) {
        for (index, item) in exercises.enumerated() {
            context.insert(
                TemplateExercise(
                    templateID: template.id,
                    exerciseID: item.0.id,
                    order: index,
                    targetSets: item.1,
                    minReps: item.2,
                    maxReps: item.3,
                    targetWeight: item.4,
                    restSeconds: item.5
                )
            )
        }
    }
}
