#if DEBUG
import Foundation
import SwiftData
import UIKit

enum MealRecordingUITestFixture {
    @MainActor static func prepare(in context: ModelContext) throws {
        guard CloudSyncRuntime.isTesting,
              CommandLine.arguments.contains("--ui-testing"),
              CommandLine.arguments.contains("--ui-testing-meal-week-fixture") else { return }
        let today = MealLocalDay.string(for: .now)
        let date = MealLocalDay.date(today)!
        for (index, type) in [MealType.lunch, .lunch, .snack].enumerated() {
            let meal = MealEntry(date: date.addingTimeInterval(Double(index) * 3600), mealType: type,
                name: ["同餐次第一餐", "同餐次第二餐", "手动加餐"][index], calories: 0, proteinGrams: 0, carbsGrams: 0, fatGrams: 0)
            meal.recordedLocalDay = today
            meal.captureTimeZoneIdentifier = TimeZone.current.identifier
            meal.recordedTimeKnown = index != 2
            meal.nutritionKnown = false
            context.insert(meal)
        }
        let previous = Calendar.current.date(byAdding: .day, value: -1, to: date)!
        let old = MealEntry(date: previous, mealType: .breakfast, name: "前日历史餐", calories: 0, proteinGrams: 0, carbsGrams: 0, fatGrams: 0)
        old.recordedLocalDay = MealLocalDay.string(for: previous)
        old.recordedTimeKnown = false
        context.insert(old)
        if CommandLine.arguments.contains("--ui-testing-meal-corrupt-photo") {
            let image = UIGraphicsImageRenderer(size: CGSize(width: 40, height: 40)).jpegData(withCompressionQuality: 0.8) { renderer in
                UIColor.systemBlue.setFill()
                renderer.fill(CGRect(x: 0, y: 0, width: 40, height: 40))
            }
            let service = MealPhotoService()
            let meal = try service.createMeal(photoData: [image, image], date: .now, mealType: .breakfast,
                note: "照片损坏测试", context: context)
            try FileManager.default.removeItem(at: service.photoURL(for: meal.mealPhotos[1]))
        }
        try context.save()
    }
}
#endif
