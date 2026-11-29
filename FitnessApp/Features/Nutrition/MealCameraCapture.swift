import AVFoundation
import SwiftUI
import UIKit

/// System-boundary adapter only; capture never writes a meal or photo file.
struct MealCameraShot {
    let image: UIImage
    let takenAt: Date?
}

struct MealCameraCapture: UIViewControllerRepresentable {
    let onFinish: (MealCameraShot?) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onFinish: onFinish) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.cameraCaptureMode = .photo
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    final class Coordinator: NSObject, UINavigationControllerDelegate, UIImagePickerControllerDelegate {
        private let onFinish: (MealCameraShot?) -> Void
        private let openedAt = Date.now
        private let sessionZone = TimeZone.current
        init(onFinish: @escaping (MealCameraShot?) -> Void) { self.onFinish = onFinish }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            guard let image = info[.originalImage] as? UIImage else { onFinish(nil); return }
            let metadata = info[.mediaMetadata] as? [String: Any] ?? [:]
            let timestamp = MealCaptureTimestamp.read(metadata: metadata, sessionZone: sessionZone,
                                                      openedAt: openedAt, acceptedAt: .now)
            onFinish(MealCameraShot(image: image, takenAt: timestamp))
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { onFinish(nil) }
    }
}

enum MealCameraAccess {
    /// Only an explicit UI-test argument can replace camera hardware availability.
    static var isAvailable: Bool {
        #if DEBUG
        if CloudSyncRuntime.isTesting && CommandLine.arguments.contains("--ui-testing-meal-camera-unavailable") {
            return false
        }
        #endif
        return UIImagePickerController.isSourceTypeAvailable(.camera)
    }

    static func request() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: return true
        case .notDetermined: return await AVCaptureDevice.requestAccess(for: .video)
        case .denied, .restricted: return false
        @unknown default: return false
        }
    }
}
