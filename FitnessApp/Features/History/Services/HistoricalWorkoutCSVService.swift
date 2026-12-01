import Foundation
import SwiftData

struct HistoricalCSVPreview {
    let sessions: Int
    let exercises: Int
    let sets: Int
    let duplicateSessions: Int
}

struct HistoricalCSVImportSummary {
    let importedSessions: Int
    let skippedSessions: Int
    let createdExercises: Int
    let importedSets: Int
}

private struct HistoricalCSVRow {
    let line: Int
    let sessionID: String
    let date: Date
    let workout: String
    let durationMinutes: Int
    let workoutNotes: String
    let exercise: String
    let muscleGroup: String
    let equipment: String
    let setNumber: Int
    let weight: Double
    let volumeUnit: ExerciseVolumeUnit?
    let reps: Int
    let rir: Int?
    let startedAt: Date?
    let restDurationSeconds: Int?
    let exerciseNotes: String
}

enum HistoricalWorkoutCSVError: LocalizedError {
    case unreadableText
    case emptyFile
    case missingColumns([String])
    case duplicateColumns([String])
    case invalidValue(line: Int, field: String)

    var errorDescription: String? {
        switch self {
        case .unreadableText:
            return "CSV 不是可识别的 UTF-8 文本。"
        case .emptyFile:
            return "CSV 没有可导入的训练记录。"
        case let .missingColumns(columns):
            return "CSV 缺少字段：\(columns.joined(separator: ", "))"
        case let .duplicateColumns(columns):
            return "CSV 包含重复字段：\(columns.joined(separator: ", "))"
        case let .invalidValue(line, field):
            return "CSV 第 \(line) 行的 \(field) 无法识别。"
        }
    }
}

@MainActor
enum HistoricalWorkoutCSVService {
    static let requiredColumns = [
        "session_id",
        "date",
        "workout",
        "exercise",
        "set",
        "weight_kg",
        "reps"
    ]

    static func preview(_ data: Data, in context: ModelContext) throws -> HistoricalCSVPreview {
        let rows = try decode(data)
        let exerciseModels = try context.fetch(FetchDescriptor<Exercise>())
        try validateExerciseIdentities(rows, against: exerciseModels)
        let sessions = try context.fetch(FetchDescriptor<WorkoutSession>())
        let existing = Set(sessions.map(\.importIdentifier).filter { !$0.isEmpty })
        let existingSessionIDs = Set(sessions.map { $0.id.uuidString.lowercased() })
        let grouped = Dictionary(grouping: rows, by: \.sessionID)
        let duplicateCount = grouped.keys.filter {
            existing.contains(importIdentifier(for: $0))
                || existingSessionIDs.contains($0.lowercased())
        }.count
        return HistoricalCSVPreview(
            sessions: grouped.count,
            exercises: Set(rows.map { "\($0.sessionID)|\($0.exercise.lowercased())" }).count,
            sets: rows.count,
            duplicateSessions: duplicateCount
        )
    }

    static func importCSV(
        _ data: Data,
        into context: ModelContext
    ) throws -> HistoricalCSVImportSummary {
        let rows = try decode(data)
        var orderedSessionIDs: [String] = []
        var grouped: [String: [HistoricalCSVRow]] = [:]
        for row in rows {
            if grouped[row.sessionID] == nil {
                orderedSessionIDs.append(row.sessionID)
            }
            grouped[row.sessionID, default: []].append(row)
        }
        let existingSessions = try context.fetch(FetchDescriptor<WorkoutSession>())
        let existingImportIDs = Set(existingSessions.map(\.importIdentifier).filter { !$0.isEmpty })
        let existingSessionIDs = Set(existingSessions.map { $0.id.uuidString.lowercased() })
        var exerciseModels = try context.fetch(FetchDescriptor<Exercise>())
        try validateExerciseIdentities(rows, against: exerciseModels)

        let previousAutosave = context.autosaveEnabled
        context.autosaveEnabled = false
        defer { context.autosaveEnabled = previousAutosave }

        var importedSessions = 0
        var skippedSessions = 0
        var createdExercises = 0
        var importedSets = 0

        do {
            for sessionID in orderedSessionIDs {
                guard let sessionRows = grouped[sessionID], let first = sessionRows.first else { continue }
                let stableID = importIdentifier(for: sessionID)
                guard !existingImportIDs.contains(stableID),
                      !existingSessionIDs.contains(sessionID.lowercased()) else {
                    skippedSessions += 1
                    continue
                }

                var orderedExerciseKeys: [String] = []
                var rowsByExercise: [String: [HistoricalCSVRow]] = [:]
                for row in sessionRows {
                    let key = row.exercise.lowercased()
                    if rowsByExercise[key] == nil {
                        orderedExerciseKeys.append(key)
                    }
                    rowsByExercise[key, default: []].append(row)
                }
                var exerciseInputs: [HistoricalExerciseInput] = []

                for key in orderedExerciseKeys {
                    guard let actionRows = rowsByExercise[key], let action = actionRows.first else { continue }
                    let existing = activeExerciseMatch(named: action.exercise, in: exerciseModels)
                    let identities = Set(actionRows.map { row in
                        let resolved = resolvedMetadata(for: row, existing: existing)
                        return [
                            resolved.muscleGroup.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
                            resolved.equipment.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
                            resolved.volumeUnit.rawValue
                        ].joined(separator: "|")
                    })
                    guard identities.count == 1 else {
                        throw HistoricalWorkoutCSVError.invalidValue(
                            line: action.line,
                            field: "exercise（同场同名动作的肌群、器械或计量单位不一致）"
                        )
                    }

                    let resolved = resolvedMetadata(for: action, existing: existing)
                    let exercise: Exercise
                    if let existing {
                        if let importedUnit = action.volumeUnit,
                           existing.volumeUnit != importedUnit {
                            throw HistoricalWorkoutCSVError.invalidValue(
                                line: action.line,
                                field: "volume_unit（与动作库现有单位冲突）"
                            )
                        }
                        guard ExerciseCatalogService.semanticallyCompatible(
                            existing,
                            muscleGroup: resolved.muscleGroup,
                            equipment: resolved.equipment,
                            volumeUnit: resolved.volumeUnit
                        ) else {
                            throw HistoricalWorkoutCSVError.invalidValue(
                                line: action.line,
                                field: "exercise（同名动作与动作库中的肌群、器械或计量单位冲突）"
                            )
                        }
                        exercise = existing
                    } else if let existing = try ArchivedExerciseCleanup.compatibleRetiredAlias(named: action.exercise,
                        muscleGroup: resolved.muscleGroup,
                        equipment: resolved.equipment,
                        volumeUnit: resolved.volumeUnit, in: exerciseModels) {
                        exercise = existing
                    } else if let existing = ExerciseCatalogService.compatibleConfirmedAlias(named: action.exercise,
                        muscleGroup: resolved.muscleGroup,
                        equipment: resolved.equipment,
                        volumeUnit: resolved.volumeUnit, in: exerciseModels) {
                        exercise = existing
                    } else {
                        let newExercise = Exercise(
                            name: action.exercise,
                            muscleGroup: resolved.muscleGroup,
                            equipment: resolved.equipment,
                            defaultRestSeconds: 90,
                            isBuiltIn: false,
                            notes: "",
                            volumeUnit: resolved.volumeUnit
                        )
                        context.insert(newExercise)
                        exerciseModels.append(newExercise)
                        exercise = newExercise
                        createdExercises += 1
                    }

                    let orderedRows = actionRows.sorted { $0.setNumber < $1.setNumber }
                    exerciseInputs.append(
                        HistoricalExerciseInput(
                            exerciseID: exercise.id,
                            sets: orderedRows.map {
                                HistoricalSetInput(
                                    weight: $0.weight,
                                    reps: $0.reps,
                                    rir: $0.rir,
                                    startedAt: $0.startedAt,
                                    restDurationSeconds: $0.restDurationSeconds
                                )
                            },
                            performanceNotes: orderedRows
                                .map(\.exerciseNotes)
                                .first(where: { !$0.isEmpty }) ?? "",
                            rawExerciseName: action.exercise
                        )
                    )
                    importedSets += orderedRows.count
                }

                _ = try HistoricalWorkoutService.record(
                    HistoricalWorkoutInput(
                        name: first.workout,
                        startedAt: first.date,
                        durationMinutes: first.durationMinutes,
                        notes: first.workoutNotes,
                        exercises: exerciseInputs,
                        importIdentifier: stableID
                    ),
                    in: context,
                    save: false
                )
                importedSessions += 1
            }

            try context.save()
        } catch {
            context.rollback()
            throw error
        }
        return HistoricalCSVImportSummary(
            importedSessions: importedSessions,
            skippedSessions: skippedSessions,
            createdExercises: createdExercises,
            importedSets: importedSets
        )
    }

    private static func activeExerciseMatch(named name: String, in exercises: [Exercise]) -> Exercise? {
        exercises.first { !$0.isArchived && $0.name.caseInsensitiveCompare(name) == .orderedSame }
    }

    private static func resolvedMetadata(
        for row: HistoricalCSVRow,
        existing: Exercise?
    ) -> (muscleGroup: String, equipment: String, volumeUnit: ExerciseVolumeUnit) {
        let muscleGroup = row.muscleGroup.isEmpty ? (existing?.muscleGroup ?? "其他") : row.muscleGroup
        let equipment = row.equipment.isEmpty ? (existing?.equipment ?? "未记录") : row.equipment
        let volumeUnit = row.volumeUnit ?? existing?.volumeUnit ?? .kilogram
        return (muscleGroup, equipment, volumeUnit)
    }

    /// Validate the complete file before the first insert/save. This makes an
    /// identity conflict fail atomically instead of importing earlier sessions
    /// and discovering the conflict later in the file.
    private static func validateExerciseIdentities(
        _ rows: [HistoricalCSVRow],
        against exercises: [Exercise]
    ) throws {
        let rowsByName = Dictionary(grouping: rows) {
            $0.exercise.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        }
        for actionRows in rowsByName.values {
            guard let first = actionRows.first else { continue }
            let existing = activeExerciseMatch(named: first.exercise, in: exercises)
            let identities = Set(actionRows.map { row in
                let resolved = resolvedMetadata(for: row, existing: existing)
                return [
                    resolved.muscleGroup.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
                    resolved.equipment.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
                    resolved.volumeUnit.rawValue
                ].joined(separator: "|")
            })
            guard identities.count == 1 else {
                throw HistoricalWorkoutCSVError.invalidValue(
                    line: first.line,
                    field: "exercise（文件内同名动作的肌群、器械或计量单位不一致）"
                )
            }

            let resolved = resolvedMetadata(for: first, existing: existing)
            if existing == nil {
                _ = try ArchivedExerciseCleanup.compatibleRetiredAlias(named: first.exercise,
                    muscleGroup: resolved.muscleGroup,
                    equipment: resolved.equipment,
                    volumeUnit: resolved.volumeUnit, in: exercises)
                continue
            }
            guard let existing else { continue }
            if let importedUnit = first.volumeUnit, existing.volumeUnit != importedUnit {
                throw HistoricalWorkoutCSVError.invalidValue(
                    line: first.line,
                    field: "volume_unit（与动作库现有单位冲突）"
                )
            }
            guard ExerciseCatalogService.semanticallyCompatible(
                existing,
                muscleGroup: resolved.muscleGroup,
                equipment: resolved.equipment,
                volumeUnit: resolved.volumeUnit
            ) else {
                throw HistoricalWorkoutCSVError.invalidValue(
                    line: first.line,
                    field: "exercise（同名动作与动作库中的肌群、器械或计量单位冲突）"
                )
            }
        }
    }

    private static func decode(_ data: Data) throws -> [HistoricalCSVRow] {
        guard var text = String(data: data, encoding: .utf8) else {
            throw HistoricalWorkoutCSVError.unreadableText
        }
        if text.hasPrefix("\u{FEFF}") {
            text.removeFirst()
        }
        let table = parseCSV(text)
        guard let rawHeaders = table.first, table.count > 1 else {
            throw HistoricalWorkoutCSVError.emptyFile
        }
        let headers = rawHeaders.map {
            $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        }
        var indexByHeader: [String: Int] = [:]
        var duplicateHeaders: [String] = []
        for (offset, header) in headers.enumerated() {
            guard !header.isEmpty else { continue }
            if indexByHeader[header] != nil {
                if !duplicateHeaders.contains(header) {
                    duplicateHeaders.append(header)
                }
            } else {
                indexByHeader[header] = offset
            }
        }
        guard duplicateHeaders.isEmpty else {
            throw HistoricalWorkoutCSVError.duplicateColumns(duplicateHeaders)
        }
        let missing = requiredColumns.filter { indexByHeader[$0] == nil }
        guard missing.isEmpty else {
            throw HistoricalWorkoutCSVError.missingColumns(missing)
        }

        func value(_ name: String, from columns: [String]) -> String {
            guard let index = indexByHeader[name], columns.indices.contains(index) else { return "" }
            return columns[index].trimmingCharacters(in: .whitespacesAndNewlines)
        }

        var result: [HistoricalCSVRow] = []
        for (offset, columns) in table.dropFirst().enumerated() {
            let line = offset + 2
            guard columns.contains(where: { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) else {
                continue
            }
            let completed = value("completed", from: columns).lowercased()
            if ["false", "0", "no"].contains(completed) {
                continue
            }
            let sessionID = value("session_id", from: columns)
            let workout = value("workout", from: columns)
            let exercise = value("exercise", from: columns)
            guard !sessionID.isEmpty else { throw HistoricalWorkoutCSVError.invalidValue(line: line, field: "session_id") }
            guard let date = parseDate(value("date", from: columns)) else {
                throw HistoricalWorkoutCSVError.invalidValue(line: line, field: "date")
            }
            guard !workout.isEmpty else { throw HistoricalWorkoutCSVError.invalidValue(line: line, field: "workout") }
            guard !exercise.isEmpty else { throw HistoricalWorkoutCSVError.invalidValue(line: line, field: "exercise") }
            guard let setNumber = Int(value("set", from: columns)), setNumber > 0 else {
                throw HistoricalWorkoutCSVError.invalidValue(line: line, field: "set")
            }
            guard let weight = Double(value("weight_kg", from: columns)), weight.isFinite, weight >= 0 else {
                throw HistoricalWorkoutCSVError.invalidValue(line: line, field: "weight_kg")
            }
            let volumeUnitText = value("volume_unit", from: columns)
            let volumeUnit = volumeUnitText.isEmpty
                ? nil
                : ExerciseVolumeUnit(rawValue: volumeUnitText)
            if !volumeUnitText.isEmpty, volumeUnit == nil {
                throw HistoricalWorkoutCSVError.invalidValue(line: line, field: "volume_unit")
            }
            guard let reps = Int(value("reps", from: columns)), reps > 0 else {
                throw HistoricalWorkoutCSVError.invalidValue(line: line, field: "reps")
            }
            let rirText = value("rir", from: columns)
            let rir: Int?
            if rirText.isEmpty {
                rir = nil
            } else if let parsedRIR = Int(rirText), (0...10).contains(parsedRIR) {
                rir = parsedRIR
            } else {
                throw HistoricalWorkoutCSVError.invalidValue(line: line, field: "rir")
            }
            let durationText = value("duration_minutes", from: columns)
            let durationMinutes: Int
            if durationText.isEmpty {
                durationMinutes = 60
            } else if let parsedDuration = Int(durationText), parsedDuration > 0 {
                durationMinutes = parsedDuration
            } else {
                throw HistoricalWorkoutCSVError.invalidValue(line: line, field: "duration_minutes")
            }
            let setStartedAtText = value("set_started_at", from: columns)
            let setStartedAt = setStartedAtText.isEmpty ? nil : parseDate(setStartedAtText)
            if !setStartedAtText.isEmpty, setStartedAt == nil {
                throw HistoricalWorkoutCSVError.invalidValue(line: line, field: "set_started_at")
            }
            let restText = value("rest_seconds", from: columns)
            let restDurationSeconds = restText.isEmpty ? nil : Int(restText)
            if !restText.isEmpty,
               restDurationSeconds == nil
                || !(0...RestDurationInput.maximumSeconds).contains(restDurationSeconds!) {
                throw HistoricalWorkoutCSVError.invalidValue(line: line, field: "rest_seconds")
            }

            result.append(
                HistoricalCSVRow(
                    line: line,
                    sessionID: sessionID,
                    date: date,
                    workout: workout,
                    durationMinutes: durationMinutes,
                    workoutNotes: value("workout_notes", from: columns),
                    exercise: exercise,
                    muscleGroup: value("muscle_group", from: columns),
                    equipment: value("equipment", from: columns),
                    setNumber: setNumber,
                    weight: weight,
                    volumeUnit: volumeUnit,
                    reps: reps,
                    rir: rir,
                    startedAt: setStartedAt,
                    restDurationSeconds: restDurationSeconds,
                    exerciseNotes: value("exercise_notes", from: columns)
                )
            )
        }

        guard !result.isEmpty else { throw HistoricalWorkoutCSVError.emptyFile }
        return result
    }

    private static let dateParserLock = NSLock()
    private static let isoDateParser = ISO8601DateFormatter()
    private static let dateTimeParser: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        return formatter
    }()
    private static let dateOnlyParser: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    private static func parseDate(_ value: String) -> Date? {
        dateParserLock.lock()
        defer { dateParserLock.unlock() }
        if let date = isoDateParser.date(from: value) { return date }

        let currentTimeZone = TimeZone.current
        dateTimeParser.timeZone = currentTimeZone
        if let date = dateTimeParser.date(from: value) { return date }

        dateOnlyParser.timeZone = currentTimeZone
        return dateOnlyParser.date(from: value)
    }

    private static func importIdentifier(for sessionID: String) -> String {
        "history-csv:\(sessionID)"
    }

    private static func parseCSV(_ text: String) -> [[String]] {
        let scalars = Array(text.unicodeScalars)
        var rows: [[String]] = []
        var row: [String] = []
        var field = ""
        var inQuotes = false
        var index = 0

        while index < scalars.count {
            let scalar = scalars[index]
            if scalar == "\"" {
                if inQuotes, index + 1 < scalars.count, scalars[index + 1] == "\"" {
                    field.append("\"")
                    index += 1
                } else {
                    inQuotes.toggle()
                }
            } else if scalar == ",", !inQuotes {
                row.append(field)
                field = ""
            } else if scalar == "\r", !inQuotes {
                row.append(field)
                rows.append(row)
                row = []
                field = ""
                if index + 1 < scalars.count, scalars[index + 1] == "\n" {
                    index += 1
                }
            } else if scalar == "\n", !inQuotes {
                row.append(field)
                rows.append(row)
                row = []
                field = ""
            } else if scalar == "\r", inQuotes, index + 1 < scalars.count, scalars[index + 1] == "\n" {
                field.append("\n")
                index += 1
            } else {
                field.unicodeScalars.append(scalar)
            }
            index += 1
        }

        if !field.isEmpty || !row.isEmpty {
            row.append(field)
            rows.append(row)
        }
        return rows
    }
}
