import SwiftData
import SwiftUI

struct MealRecordingHomeView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.scenePhase) private var scenePhase
    @Query(sort: \MealEntry.date, order: .reverse) private var meals: [MealEntry]
    @State private var scope = MealTimelineScope.week(anchor: .now)
    @State private var lastKnownToday = MealLocalDay.string(for: .now)
    @State private var expandedDays: Set<String> = [MealLocalDay.string(for: .now)]
    @State private var showCalendar = false
    @State private var calendarDate = Date.now
    @State private var route: RecordingRoute?
    @State private var detail: MealEntry?

    private enum RecordingRoute: String, Identifiable {
        case camera, library, manual
        var id: String { rawValue }
    }
    private var days: [String] { MealPhotoPresentation.weekDays(containing: scope.anchorDate) }
    private var sections: [MealDaySection] {
        switch scope {
        case .week: return MealPhotoPresentation.sections(meals, days: days).filter { !$0.meals.isEmpty }
        case .day(let key): return MealPhotoPresentation.sections(meals, days: [key])
        }
    }
    private var count: Int { sections.reduce(0) { $0 + $1.meals.count } }
    private var future: Bool { MealLocalDay.string(for: scope.recordingDate) > MealLocalDay.string(for: .now) }

    var body: some View {
        let currentDays = days
        let currentSections = sections
        let currentCount = currentSections.reduce(0) { $0 + $1.meals.count }
        let activeMealCountsByDay: [String: Int] = {
            var counts: [String: Int] = [:]
            for meal in meals where meal.isActiveMeal {
                counts[meal.stableLocalDay, default: 0] += 1
            }
            return counts
        }()
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                heading
                recordingActions
                weekStrip(days: currentDays, mealCountsByDay: activeMealCountsByDay)
                HStack {
                    Text(scopeTitle).font(.title3.bold()).accessibilityIdentifier("饮食-浏览范围")
                    Spacer()
                    Button("本周") { scope = .week(anchor: .now) }
                        .font(.subheadline.weight(.semibold)).frame(minWidth: 44, minHeight: 44)
                        .accessibilityIdentifier("饮食-回本周")
                }
                Text("已记录\(currentCount)条餐食").font(.caption).foregroundStyle(AppTheme.secondaryText)
                    .accessibilityIdentifier("饮食-已记录餐数")
                if currentSections.isEmpty {
                    Text("本周还没有餐食记录").font(.subheadline).foregroundStyle(AppTheme.secondaryText).padding(.vertical, 24)
                }
                LazyVStack(spacing: 16) { ForEach(currentSections) { section in daySection(section) } }
                Text("未记录只表示没有餐食记录，不代表没有吃。")
                    .font(.caption).foregroundStyle(AppTheme.secondaryText)
                secondaryLinks
            }.padding(24)
        }
        .editorialPage().buttonStyle(.plain).toolbar(.hidden, for: .navigationBar)
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { refreshForCurrentDayIfNeeded() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
            refreshForCurrentDayIfNeeded()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
            refreshForCurrentDayIfNeeded()
        }
        .sheet(item: $route) { route in
            if route == .manual { MealEditorView(meal: nil, date: scope.recordingDate).legacyTrainingScreen() }
            else {
                MealPhotoComposer(mode: .new(date: scope.recordingDate), entry: route == .camera ? .camera : .library) { photos, date, type, note in
                    _ = try MealPhotoService().createMeal(photoData: photos, date: date, mealType: type, note: note, context: context)
                    expandedDays.insert(MealLocalDay.string(for: date))
                }.legacyTrainingScreen()
            }
        }
        .sheet(item: $detail) { MealPhotoDetailView(meal: $0).legacyTrainingScreen() }
        .sheet(isPresented: $showCalendar) {
            NavigationStack {
                ScrollView {
                    DatePicker("饮食日期", selection: $calendarDate, displayedComponents: .date)
                        .datePickerStyle(.graphical)
                        .padding(AppTheme.pageMargin)
                        .accessibilityIdentifier("饮食-日期选择器")
                }
                .sprintPage()
                .navigationTitle("选择日期")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("取消") { showCalendar = false }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("完成") {
                            scope = .day(MealLocalDay.string(for: calendarDate))
                            showCalendar = false
                        }
                        .frame(minHeight: AppTheme.minimumTouchTarget)
                    }
                }
            }
        }
    }

    private var scopeTitle: String {
        if case .day(let key) = scope { return key == MealLocalDay.string(for: .now) ? "今天的餐食" : key + " 餐食" }
        return "本周餐食"
    }
    private var heading: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 8) {
                Text("饮食").font(AppTheme.pageTitle)
            }
            Spacer(minLength: 8)
            Menu {
                Button("从相册补录", systemImage: "photo.on.rectangle") { route = .library }.disabled(future)
                Button("选择日期", systemImage: "calendar") { calendarDate = scope.recordingDate; showCalendar = true }
                    .accessibilityIdentifier("饮食-选择日期").accessibilityLabel("选择饮食日期")
            } label: { Image(systemName: "ellipsis").frame(width: 44, height: 44) }
                .accessibilityLabel("饮食更多操作").accessibilityIdentifier("饮食-更多")
        }
    }
    private var recordingActions: some View {
        let layout = dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(spacing: 12))
        return layout {
            Button { route = .camera } label: {
                Label("拍照记录", systemImage: "camera.fill").font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 56).foregroundStyle(.white)
                    .background(AppTheme.ink, in: RoundedRectangle(cornerRadius: 15))
            }.accessibilityIdentifier("饮食-拍照记餐")
            Button { route = .manual } label: {
                Label("手动记录", systemImage: "square.and.pencil").font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 56)
                    .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 15))
            }.accessibilityIdentifier("饮食-手动记录")
        }.disabled(future)
    }
    private func refreshForCurrentDayIfNeeded() {
        let today = MealLocalDay.string(for: .now)
        guard today != lastKnownToday else { return }
        lastKnownToday = today
        expandedDays.insert(today)
        if case .week = scope {
            scope = .week(anchor: .now)
        }
    }

    @ViewBuilder private func weekStrip(days: [String], mealCountsByDay: [String: Int]) -> some View {
        if dynamicTypeSize.isAccessibilitySize {
            ScrollView(.horizontal, showsIndicators: false) { weekDates(days: days, mealCountsByDay: mealCountsByDay) }
        } else { weekDates(days: days, mealCountsByDay: mealCountsByDay) }
    }
    private func weekDates(days: [String], mealCountsByDay: [String: Int]) -> some View {
        let today = MealLocalDay.string(for: .now)
        return HStack(spacing: 0) {
            ForEach(Array(days.enumerated()), id: \.element) { index, key in
                let count = mealCountsByDay[key, default: 0]
                let selected = scope == .day(key)
                let futureDay = key > today
                Button { scope = .day(key) } label: {
                    VStack(spacing: 8) {
                        Text(["一", "二", "三", "四", "五", "六", "日"][index]).font(.caption).foregroundStyle(AppTheme.secondaryText)
                        Text(String(key.suffix(2))).font(.subheadline.weight(.semibold).monospacedDigit())
                            .frame(width: 36, height: 36)
                            .background(selected ? AppTheme.accent : .clear, in: Circle())
                        Text(futureDay && count == 0 ? " " : count == 0 ? "未记录" : "\(count)餐").font(.caption2).foregroundStyle(AppTheme.secondaryText)
                    }.frame(minWidth: 44, maxWidth: .infinity, minHeight: 88)
                }.accessibilityLabel(futureDay && count == 0 ? "\(key)，未来日期" : "\(key)，\(count)条餐食")
                    .accessibilityAddTraits(selected ? .isSelected : [])
                    .accessibilityIdentifier("饮食-周日期-" + key)
            }
        }
    }
    private func daySection(_ section: MealDaySection) -> some View {
        let isDayScope: Bool = { if case .day = scope { return true }; return false }()
        let expanded = isDayScope || expandedDays.contains(section.id)
        let today = MealLocalDay.string(for: .now)
        let header = HStack {
            Text(dateTitle(section.id)).font(.subheadline.weight(.semibold))
            Spacer(minLength: 8)
            if section.id <= today || !section.meals.isEmpty {
                Text("\(section.meals.count)餐").font(.caption).foregroundStyle(AppTheme.secondaryText)
            }
            if !isDayScope {
                Image(systemName: expanded ? "chevron.up" : "chevron.down").font(.caption)
            }
        }.frame(minHeight: 44).contentShape(Rectangle())
        return VStack(alignment: .leading, spacing: 12) {
            if isDayScope {
                header.accessibilityIdentifier("饮食-日期分组-" + section.id)
            } else {
                Button {
                    if expandedDays.contains(section.id) { expandedDays.remove(section.id) } else { expandedDays.insert(section.id) }
                } label: {
                    header
                }.accessibilityIdentifier("饮食-日期分组-" + section.id)
            }
            if !expanded {
                HStack(spacing: 8) {
                    ForEach(Array(section.meals.flatMap(\.mealPhotos).prefix(5))) { photo in
                        MealStoredPhoto(photo: photo, maxPixelSize: 160).frame(width: 40, height: 40).clipped().clipShape(RoundedRectangle(cornerRadius: 7))
                    }
                }.accessibilityHidden(true)
            }
            if expanded {
                if section.meals.isEmpty {
                    Text(section.id > today ? "未来日期" : "这一天还没有餐食记录")
                        .font(.subheadline).foregroundStyle(AppTheme.secondaryText).padding(.vertical, 8)
                }
                ForEach(section.meals) { meal in mealRow(meal) }
            }
        }.padding(.bottom, 16).overlay(alignment: .bottom) { AppTheme.line.frame(height: 0.5) }
    }
    private func dateTitle(_ key: String) -> String {
        guard let date = MealLocalDay.date(key) else { return key }
        let calendar = Calendar.current
        let prefix: String
        if calendar.isDateInToday(date) { prefix = "今天" }
        else if calendar.isDateInYesterday(date) { prefix = "昨天" }
        else { prefix = date.formatted(.dateTime.weekday(.wide).locale(Locale(identifier: "zh_CN"))) }
        return prefix + " · " + date.formatted(.dateTime.month().day().locale(Locale(identifier: "zh_CN")))
    }
    private func mealRow(_ meal: MealEntry) -> some View {
        Button { detail = meal } label: {
            HStack(spacing: 14) {
                if let photo = meal.mealPhotos.first {
                    MealStoredPhoto(photo: photo, maxPixelSize: 300).frame(width: 90, height: 90).clipped().clipShape(RoundedRectangle(cornerRadius: 12))
                } else { SprintIcon(systemName: meal.mealType.systemImage, size: 48) }
                VStack(alignment: .leading, spacing: 6) {
                    Text(meal.mealType.title + " · " + MealPhotoPresentation.time(meal)).font(.subheadline.weight(.semibold))
                    Text(MealPhotoPresentation.title(meal)).font(.subheadline).lineLimit(2)
                    Text(meal.mealPhotos.isEmpty ? "手动记录" : "\(meal.mealPhotos.count)张照片 · \(meal.photoReviewStatus)")
                        .font(.caption).foregroundStyle(AppTheme.secondaryText)
                }.multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.caption)
            }.frame(maxWidth: .infinity, minHeight: 72).contentShape(Rectangle())
        }.accessibilityIdentifier("饮食-餐食-" + meal.id.uuidString)
    }
    private var secondaryLinks: some View {
        VStack(spacing: 0) {
            NavigationLink { MealWeekReviewView(date: scope.recordingDate).legacyTrainingScreen() } label: {
                EditorialRow(title: "餐食周回顾", icon: "calendar.badge.checkmark")
            }.accessibilityIdentifier("饮食-餐食周回顾")
        }
    }
}
