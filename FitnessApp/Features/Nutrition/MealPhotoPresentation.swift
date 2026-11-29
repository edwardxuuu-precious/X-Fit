import SwiftUI
import UIKit

struct MealStoredPhoto: View {
    let photo: MealPhotoAttachment
    var contentMode: ContentMode = .fill
    @State private var image: UIImage?
    @State private var loadFailed = false

    var body: some View {
        ZStack {
            AppTheme.elevatedSurface
            if let image {
                Image(uiImage: image).resizable().aspectRatio(contentMode: contentMode)
            } else if loadFailed {
                VStack(spacing: 10) {
                    SprintIcon(systemName: "photo", size: 40)
                    Text("照片暂不可用").font(.caption).foregroundStyle(AppTheme.secondaryText)
                }.padding(12)
            } else { ProgressView().tint(AppTheme.ink) }
        }
        .task(id: photo.id) {
            do {
                let bytes = try MealPhotoService().data(for: photo)
                guard let decoded = UIImage(data: bytes) else { throw MealPhotoError.corruptPhoto }
                image = decoded
                loadFailed = false
            } catch { loadFailed = true }
        }
        .accessibilityLabel(loadFailed ? "餐食照片暂不可用，原记录仍保留" : "餐食实拍照片")
    }
}

enum MealPhotoPresentation {
    static func time(_ meal: MealEntry) -> String {
        guard meal.recordedTimeKnown == true else { return "时间未记录" }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.timeZone = meal.captureTimeZoneIdentifier.flatMap(TimeZone.init(identifier:)) ?? MealLocalDay.legacyTimeZone
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: meal.date)
    }

    static func title(_ meal: MealEntry) -> String {
        meal.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "照片记录" : meal.name
    }
}

enum MealTimelineScope: Equatable {
    case week(anchor: Date)
    case day(String)

    var recordingDate: Date {
        switch self {
        case .week: return .now
        case .day(let key): return MealLocalDay.date(key) ?? .now
        }
    }
    var anchorDate: Date {
        switch self { case .week(let date): return date; case .day: return recordingDate }
    }
}

struct MealDaySection: Identifiable {
    let id: String
    let meals: [MealEntry]
}

extension MealPhotoPresentation {
    static func weekDays(containing date: Date, timeZone: TimeZone = .current) -> [String] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        calendar.firstWeekday = 2
        let start = calendar.startOfDay(for: date)
        let offset = (calendar.component(.weekday, from: start) + 5) % 7
        guard let monday = calendar.date(byAdding: .day, value: -offset, to: start) else { return [] }
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: monday) }
            .map { MealLocalDay.string(for: $0, timeZone: timeZone) }
    }

    static func sections(_ meals: [MealEntry], days: [String]) -> [MealDaySection] {
        let allowed = Set(days)
        let grouped = Dictionary(grouping: meals.filter { $0.isActiveMeal && allowed.contains($0.stableLocalDay) }, by: \.stableLocalDay)
        return days.sorted(by: >).map { key in
            MealDaySection(id: key, meals: (grouped[key] ?? []).sorted { a, b in
                let aKnown = a.recordedTimeKnown == true, bKnown = b.recordedTimeKnown == true
                if aKnown != bKnown { return aKnown }
                if aKnown && a.date != b.date { return a.date < b.date }
                return a.id.uuidString < b.id.uuidString
            })
        }
    }
}
