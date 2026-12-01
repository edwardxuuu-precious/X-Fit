import Foundation

enum MealPhotoEntry { case camera, library }
enum MealPhotoMode {
    case new(date: Date)
    case append(existingCount: Int)

    var isAppending: Bool { if case .append = self { return true }; return false }
    @MainActor var capacity: Int {
        switch self {
        case .new: return MealPhotoService.maximumPhotosPerMeal
        case .append(let count): return max(0, MealPhotoService.maximumPhotosPerMeal - count)
        }
    }
}

struct MealDraftTiming {
    enum Origin { case awaitingPhoto, camera, needsConfirmation, library, user }
    private(set) var date: Date
    private(set) var mealType: MealType
    private(set) var origin: Origin = .awaitingPhoto
    private(set) var firstSource: MealPhotoEntry?
    private var timeWasEdited = false
    private var mealTypeWasEdited = false
    private var timeConfirmed = false
    private let allowsCameraDefault: Bool
    private let calendar: Calendar

    init(date: Date, now: Date = .now, calendar: Calendar = .current) {
        self.calendar = calendar
        allowsCameraDefault = calendar.isDate(date, inSameDayAs: now)
        self.date = allowsCameraDefault ? now : date
        mealType = Self.type(for: self.date, calendar: calendar)
    }

    mutating func acceptPhoto(source: MealPhotoEntry, takenAt: Date?) {
        guard firstSource == nil else { return }
        firstSource = source
        guard source == .camera, allowsCameraDefault, let takenAt else {
            if !timeWasEdited { origin = source == .library ? .library : .needsConfirmation }
            return
        }
        if !timeWasEdited { date = takenAt; origin = .camera; timeConfirmed = true }
        if !mealTypeWasEdited { mealType = Self.type(for: date, calendar: calendar) }
    }

    mutating func userSetDate(_ value: Date) {
        date = value; timeWasEdited = true; timeConfirmed = true; origin = .user
    }
    mutating func userSetMealType(_ value: MealType) { mealType = value; mealTypeWasEdited = true }
    mutating func confirmDisplayedTime() { timeWasEdited = true; timeConfirmed = true; origin = .user }
    mutating func resetIfEmpty() {
        firstSource = nil
        if !timeWasEdited {
            origin = .awaitingPhoto
            timeConfirmed = false
        }
    }
    var canSave: Bool { timeConfirmed }
    var hasUserEdits: Bool { timeWasEdited || mealTypeWasEdited }
    var explanation: String {
        switch origin {
        case .camera: return "已采用第一张照片的拍摄时间，可修改。"
        case .user: return "用餐时间已确认。"
        case .library: return "相册补录不会读取照片时间，请核对用餐时间。"
        case .awaitingPhoto: return "首张新拍照片有可靠时间时自动带入，否则请核对。"
        case .needsConfirmation: return "未读到可靠拍摄时间，或正在补录过去日期，请核对用餐时间。"
        }
    }
    private static func type(for date: Date, calendar: Calendar) -> MealType {
        let hour = calendar.component(.hour, from: date)
        return hour < 10 ? .breakfast : hour < 15 ? .lunch : hour < 21 ? .dinner : .snack
    }
}
