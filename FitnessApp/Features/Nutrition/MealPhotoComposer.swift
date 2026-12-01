import ImageIO
import PhotosUI
import SwiftUI
import UIKit

private struct MealDraftPhoto: Identifiable {
    let id = UUID()
    let image: UIImage
}

struct MealPhotoComposer: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let mode: MealPhotoMode
    let entry: MealPhotoEntry
    let onSave: ([Data], Date, MealType, String) throws -> Void
    @State private var photos: [MealDraftPhoto] = []
    @State private var selectedPhotoID: UUID?
    @State private var selection: [PhotosPickerItem] = []
    @State private var timing: MealDraftTiming
    @State private var note = ""
    @State private var showsCamera = false
    @State private var showsLibrary = false
    @State private var awaitingInitialLibraryPick = false
    @State private var pendingLibraryDismissTask: Task<Void, Never>?
    @State private var showsDiscard = false
    @State private var started = false
    @State private var cameraMessage: String?
    @State private var permissionDenied = false
    @State private var isLoading = false
    @State private var isSaving = false
    @State private var errorMessage: String?

    init(mode: MealPhotoMode, entry: MealPhotoEntry = .camera,
         onSave: @escaping ([Data], Date, MealType, String) throws -> Void) {
        self.mode = mode; self.entry = entry; self.onSave = onSave
        let date: Date
        switch mode { case .new(let value): date = value; case .append: date = .now }
        _timing = State(initialValue: MealDraftTiming(date: date))
    }
    private var hasDraftChanges: Bool { !photos.isEmpty || !note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || timing.hasUserEdits }
    private var canAdd: Bool { photos.count < mode.capacity && !isLoading && !isSaving }
    private var canSave: Bool { !photos.isEmpty && !isLoading && !isSaving && (mode.isAppending || timing.canSave) }
    private var selectedPhoto: MealDraftPhoto? { photos.first { $0.id == selectedPhotoID } ?? photos.first }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    photoPreview
                    if let cameraMessage {
                        VStack(alignment: .leading, spacing: 8) {
                            Label(cameraMessage, systemImage: "camera.fill")
                                .font(.subheadline).foregroundStyle(AppTheme.secondaryText)
                                .accessibilityIdentifier("餐食照片-相机提示")
                            Button("从相册添加照片") { showsLibrary = true }
                                .frame(minHeight: 44).accessibilityIdentifier("餐食照片-相册")
                                .disabled(!canAdd)
                            if permissionDenied, let url = URL(string: UIApplication.openSettingsURLString) {
                                Button("打开设置允许相机") { openURL(url) }.frame(minHeight: 44)
                                    .accessibilityIdentifier("餐食照片-打开设置")
                            }
                        }.cardSurface()
                    }
                    if isLoading { ProgressView("正在读取所选照片…") }
                    if !mode.isAppending { mealFields }
                    else {
                        Text("追加到这一餐，原用餐时间、餐次与营养保持不变。还可添加 \(mode.capacity - photos.count) 张。")
                            .font(.subheadline).foregroundStyle(AppTheme.secondaryText)
                    }
                    Label("离线保存 · 不自动上传", systemImage: "lock.shield")
                        .font(.caption).foregroundStyle(AppTheme.secondaryText)
                }.padding(20)
            }
            .sprintPage()
            .safeAreaInset(edge: .bottom) { bottomActions }
            .navigationTitle(mode.isAppending ? "追加餐食照片" : "拍照记录")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { if hasDraftChanges { showsDiscard = true } else { dismiss() } }
                        .disabled(isSaving).accessibilityIdentifier("餐食照片-取消")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button("从相册添加", systemImage: "photo.on.rectangle") { showsLibrary = true }.disabled(!canAdd)
                    } label: { Image(systemName: "ellipsis") }.accessibilityLabel("更多照片操作")
                }
            }
            .interactiveDismissDisabled(hasDraftChanges || isSaving)
            .fullScreenCover(isPresented: $showsCamera) {
                MealCameraCapture { shot in
                    showsCamera = false
                    if let shot { accept(shot.image, source: .camera, takenAt: shot.takenAt) }
                    else if !hasDraftChanges { dismiss() }
                }.ignoresSafeArea()
            }
            .photosPicker(isPresented: $showsLibrary, selection: $selection,
                          maxSelectionCount: max(1, mode.capacity - photos.count), matching: .images)
            .task {
                guard !started else { return }; started = true
                if entry == .camera {
                    await openCamera()
                } else {
                    awaitingInitialLibraryPick = true
                    showsLibrary = true
                }
            }
            .onChange(of: showsLibrary) { _, presented in
                if presented {
                    pendingLibraryDismissTask?.cancel()
                    pendingLibraryDismissTask = nil
                } else if awaitingInitialLibraryPick {
                    awaitingInitialLibraryPick = false
                    pendingLibraryDismissTask?.cancel()
                    pendingLibraryDismissTask = Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(250))
                        guard !Task.isCancelled, !showsLibrary, selection.isEmpty, !hasDraftChanges, !isLoading else { return }
                        dismiss()
                    }
                }
            }
            .onChange(of: selection) { _, items in
                if !items.isEmpty {
                    awaitingInitialLibraryPick = false
                    pendingLibraryDismissTask?.cancel()
                    pendingLibraryDismissTask = nil
                }
                Task { await loadPhotos(items) }
            }
            .onDisappear {
                pendingLibraryDismissTask?.cancel()
                pendingLibraryDismissTask = nil
            }
            .alert("放弃这次餐食草稿？", isPresented: $showsDiscard) {
                Button("放弃草稿", role: .destructive) { dismiss() }
                Button("继续编辑", role: .cancel) {}
            }
            .alert("无法保存照片", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
                Button("知道了", role: .cancel) { errorMessage = nil }
            } message: { Text(errorMessage ?? "") }
        }
        .sprintPage().tint(AppTheme.ink)
        .environment(\.calendar, Calendar.current).environment(\.timeZone, TimeZone.current)
        .environment(\.locale, Locale(identifier: "zh_CN"))
    }

    @ViewBuilder private var photoPreview: some View {
        if let selectedPhoto {
            Image(uiImage: selectedPhoto.image).resizable().scaledToFit()
                .frame(maxWidth: .infinity).frame(height: 260)
                .background(AppTheme.elevatedSurface)
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .overlay(alignment: .topTrailing) {
                    Button { remove(selectedPhoto.id) } label: {
                        Image(systemName: "xmark.circle.fill").font(.system(size: 22))
                            .symbolRenderingMode(.palette).foregroundStyle(.white, .black.opacity(0.7))
                            .frame(width: 44, height: 44)
                    }.accessibilityLabel("移除当前照片")
                }
                .accessibilityIdentifier("餐食照片-大图")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(Array(photos.enumerated()), id: \.element.id) { index, photo in
                        VStack(spacing: 4) {
                            Button { selectedPhotoID = photo.id } label: {
                                Image(uiImage: photo.image).resizable().scaledToFill().frame(width: 72, height: 72).clipped()
                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(selectedPhoto.id == photo.id ? AppTheme.ink : .clear, lineWidth: 3))
                            }.buttonStyle(.plain).accessibilityLabel("查看第 \(index + 1) 张照片")
                        }
                    }
                }.padding(3)
            }
            Text("\(photos.count) 张照片 · \(mode.isAppending ? "追加原餐" : "保存为一餐")")
                .font(.caption).foregroundStyle(AppTheme.secondaryText).accessibilityIdentifier("餐食照片-待保存数")
        } else {
            VStack(spacing: 12) {
                Image(systemName: "camera.viewfinder").font(.largeTitle).foregroundStyle(AppTheme.secondaryText)
                Text("一餐可以拍多张").font(.title2.bold())
                Text("拍完核对时间，再一起保存。").font(.subheadline).foregroundStyle(AppTheme.secondaryText)
            }.frame(maxWidth: .infinity).padding(.vertical, 24)
        }
    }

    private var mealFields: some View {
        VStack(alignment: .leading, spacing: 16) {
            if dynamicTypeSize.isAccessibilitySize {
                mealTypePicker.pickerStyle(.menu)
            } else { mealTypePicker.pickerStyle(.segmented) }
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 12) {
                    Text("用餐日期").font(.headline)
                    DatePicker("用餐日期", selection: mealDate, in: ...Date.now, displayedComponents: .date)
                        .datePickerStyle(.wheel)
                        .labelsHidden().accessibilityLabel("用餐日期")
                        .accessibilityIdentifier("餐食照片-记录日期")
                    Text("用餐时间").font(.headline)
                    DatePicker("用餐时间", selection: mealDate, in: ...Date.now, displayedComponents: .hourAndMinute)
                        .datePickerStyle(.wheel)
                        .labelsHidden().accessibilityLabel("用餐时间")
                        .accessibilityIdentifier("餐食照片-记录时间")
                }
            } else {
                DatePicker("用餐时间", selection: mealDate,
                           in: ...Date.now, displayedComponents: [.date, .hourAndMinute])
                    .accessibilityIdentifier("餐食照片-记录时间")
            }
            Text(timing.explanation).font(.caption).foregroundStyle(AppTheme.secondaryText)
                .accessibilityIdentifier("餐食照片-时间来源")
            if !timing.canSave {
                Button("确认此用餐时间") { timing.confirmDisplayedTime() }.frame(minHeight: 44)
                    .accessibilityIdentifier("餐食照片-确认时间")
            }
            TextField("备注 · 如吃了一半、两人分食", text: $note, axis: .vertical)
                .lineLimit(2...5).accessibilityIdentifier("餐食照片-备注")
        }
    }
    private var mealDate: Binding<Date> {
        Binding(get: { timing.date }, set: { timing.userSetDate($0) })
    }
    private var mealTypePicker: some View {
        Picker("餐次", selection: Binding(get: { timing.mealType }, set: { timing.userSetMealType($0) })) {
            ForEach(MealType.allCases) { type in Text(type.title).tag(type) }
        }.accessibilityIdentifier("餐食照片-餐次")
    }

    private var bottomActions: some View {
        let layout = dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 12))
        return layout {
            Button { Task { await openCamera() } } label: {
                Label(photos.isEmpty ? "拍照" : "继续拍摄", systemImage: "camera.fill")
                    .font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity).frame(minHeight: 56)
                    .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 15))
            }.disabled(!canAdd).accessibilityIdentifier("餐食照片-继续拍摄")
            Button(action: save) {
                Text(isSaving ? "正在保存…" : (mode.isAppending ? "保存追加照片" : "保存记录"))
                    .font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity).frame(minHeight: 56)
                    .foregroundStyle(.white).background(AppTheme.ink, in: RoundedRectangle(cornerRadius: 15))
            }.disabled(!canSave).opacity(canSave ? 1 : 0.4).accessibilityIdentifier("餐食照片-保存")
        }.buttonStyle(.plain).padding(.horizontal, 20).padding(.vertical, 12).background(AppTheme.background)
    }

    private func accept(_ image: UIImage, source: MealPhotoEntry, takenAt: Date? = nil) {
        guard photos.count < mode.capacity else { return }
        timing.acceptPhoto(source: source, takenAt: takenAt)
        let photo = MealDraftPhoto(image: image)
        photos.append(photo); selectedPhotoID = photo.id
    }
    private func remove(_ id: UUID) {
        photos.removeAll { $0.id == id }
        if selectedPhotoID == id { selectedPhotoID = photos.first?.id }
        if photos.isEmpty { timing.resetIfEmpty() }
    }
    @MainActor private func openCamera() async {
        guard canAdd else { return }
        #if DEBUG
        if CloudSyncRuntime.isTesting && CommandLine.arguments.contains("--ui-testing-meal-camera-fixture") {
            if !photos.isEmpty && CommandLine.arguments.contains("--ui-testing-meal-camera-cancel-after-first") { return }
            let renderer = UIGraphicsImageRenderer(size: CGSize(width: 64, height: 64))
            let image = renderer.image { context in
                UIColor.systemGreen.setFill(); context.fill(CGRect(x: 0, y: 0, width: 64, height: 64))
            }
            let timestamp: Date? = CommandLine.arguments.contains("--ui-testing-meal-camera-missing-time") ? nil : .now
            accept(image, source: .camera, takenAt: timestamp)
            return
        }
        #endif
        guard MealCameraAccess.isAvailable else { cameraMessage = "当前没有可用相机，可以从相册添加照片。"; return }
        guard await MealCameraAccess.request() else {
            permissionDenied = true; cameraMessage = "尚未允许相机访问。可以打开设置，或从相册添加。"; return
        }
        permissionDenied = false; cameraMessage = nil; showsCamera = true
    }
    @MainActor private func loadPhotos(_ items: [PhotosPickerItem]) async {
        guard !items.isEmpty, !isLoading else { return }
        isLoading = true
        defer { selection = []; isLoading = false }
        for item in items where photos.count < mode.capacity {
            do {
                guard let data = try await item.loadTransferable(type: Data.self) else {
                    errorMessage = "有一张照片无法读取，请重新选择。"; continue
                }
                let downsampled = await Task.detached(priority: .userInitiated) {
                    Self.downsampleImage(from: data, maxPixelSize: 2048)
                }.value
                guard let image = downsampled else {
                    errorMessage = "有一张照片无法读取，请重新选择。"; continue
                }
                accept(image, source: .library)
            } catch { errorMessage = error.localizedDescription }
        }
    }

    private nonisolated static func downsampleImage(from data: Data, maxPixelSize: Int) -> UIImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return UIImage(data: data) }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize
        ]
        if let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) {
            return UIImage(cgImage: cgImage)
        }
        return UIImage(data: data)
    }

    private nonisolated static func encodeJPEG(_ images: [UIImage]) throws -> [Data] {
        try images.map { image in
            let maxSide = max(image.size.width * image.scale, image.size.height * image.scale)
            let normalized: UIImage
            if maxSide > 2048 {
                let scale = 2048 / max(image.size.width, image.size.height)
                let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
                let format = UIGraphicsImageRendererFormat()
                format.scale = 1
                normalized = UIGraphicsImageRenderer(size: size, format: format).image { _ in
                    image.draw(in: CGRect(origin: .zero, size: size))
                }
            } else if image.imageOrientation != .up || image.scale != 1 {
                let size = CGSize(width: image.size.width * image.scale, height: image.size.height * image.scale)
                let format = UIGraphicsImageRendererFormat()
                format.scale = 1
                normalized = UIGraphicsImageRenderer(size: size, format: format).image { _ in
                    image.draw(in: CGRect(origin: .zero, size: size))
                }
            } else {
                normalized = image
            }
            guard let jpeg = normalized.jpegData(compressionQuality: 0.85) else {
                throw CocoaError(.fileWriteUnknown)
            }
            return jpeg
        }
    }

    private func save() {
        guard canSave else { return }
        isSaving = true
        let draftImages = photos.map(\.image)
        let savedDate = timing.date
        let savedMealType = timing.mealType
        let savedNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
        Task { @MainActor in
            do {
                let data = try await Task.detached(priority: .userInitiated) {
                    try Self.encodeJPEG(draftImages)
                }.value
                #if DEBUG
                if CloudSyncRuntime.isTesting && CommandLine.arguments.contains("--ui-testing-meal-save-failure") {
                    throw CocoaError(.fileWriteNoPermission)
                }
                #endif
                try onSave(data, savedDate, savedMealType, savedNote)
                dismiss()
            } catch {
                isSaving = false
                errorMessage = error.localizedDescription
            }
        }
    }
}
