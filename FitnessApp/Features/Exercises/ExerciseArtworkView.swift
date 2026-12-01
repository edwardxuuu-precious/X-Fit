import SwiftUI
import UIKit

@MainActor
enum ExerciseArtwork {
    @MainActor
    final class Catalog {
        private struct Identity: Hashable {
            let exerciseID: UUID
            let name: String
        }

        private enum Source: Decodable, Hashable {
            case legacyTile(Int)
            case namedImage(String)

            private enum CodingKeys: String, CodingKey { case kind, tile, asset }

            init(from decoder: Decoder) throws {
                let values = try decoder.container(keyedBy: CodingKeys.self)
                switch try values.decode(String.self, forKey: .kind) {
                case "legacyTile":
                    let tile = try values.decode(Int.self, forKey: .tile)
                    guard (0..<8).contains(tile), !values.contains(.asset) else {
                        throw ValidationError.invalidSource
                    }
                    self = .legacyTile(tile)
                case "namedImage":
                    let asset = try values.decode(String.self, forKey: .asset)
                    guard !asset.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                          !values.contains(.tile) else { throw ValidationError.invalidSource }
                    self = .namedImage(asset)
                default:
                    throw ValidationError.invalidSource
                }
            }
        }

        private struct Document: Decodable {
            struct Entry: Decodable {
                let exerciseID: UUID
                let names: [String]
                let artworkID: String
            }
            let schemaVersion: Int
            let artworks: [String: Source]
            let entries: [Entry]
        }

        private enum ValidationError: Error {
            case unsupportedSchema, emptyCatalog, invalidSource, invalidReference, duplicateIdentity
        }

        private let sources: [Identity: Source]
        private let bundle: Bundle
        private let images: NSCache<NSString, UIImage> = {
            let cache = NSCache<NSString, UIImage>()
            cache.countLimit = 160
            cache.totalCostLimit = 24 * 1024 * 1024
            return cache
        }()
        private var cachedAtlas: CGImage?

        init(data: Data, bundle: Bundle = .main) throws {
            let document = try JSONDecoder().decode(Document.self, from: data)
            guard document.schemaVersion == 1 else { throw ValidationError.unsupportedSchema }
            guard !document.artworks.isEmpty, !document.entries.isEmpty else { throw ValidationError.emptyCatalog }
            guard document.artworks.keys.allSatisfy({ !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) else {
                throw ValidationError.invalidReference
            }
            var sources: [Identity: Source] = [:]
            for entry in document.entries {
                guard !entry.names.isEmpty, let source = document.artworks[entry.artworkID] else {
                    throw ValidationError.invalidReference
                }
                for name in entry.names {
                    guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                        throw ValidationError.invalidReference
                    }
                    let identity = Identity(exerciseID: entry.exerciseID, name: name)
                    guard sources.updateValue(source, forKey: identity) == nil else {
                        throw ValidationError.duplicateIdentity
                    }
                }
            }
            self.sources = sources
            self.bundle = bundle
        }

        func image(exerciseID: UUID, name: String, targetSize: CGFloat? = nil) -> UIImage? {
            guard let source = sources[Identity(exerciseID: exerciseID, name: name)] else { return nil }
            let bucket: Int
            if let targetSize, targetSize <= 80 {
                bucket = 160
            } else {
                bucket = 0
            }
            let cacheKey: NSString
            switch source {
            case .namedImage(let asset):
                cacheKey = "named:\(asset):\(bucket)" as NSString
            case .legacyTile(let tile):
                cacheKey = "tile:\(tile):\(bucket)" as NSString
            }
            if let cached = images.object(forKey: cacheKey) { return cached }
            let baseImage: UIImage?
            switch source {
            case .namedImage(let asset):
                baseImage = UIImage(named: asset, in: bundle, compatibleWith: nil)
            case .legacyTile(let tile):
                let atlas = cachedAtlas ?? UIImage(named: "SavedPlanExerciseAtlas", in: bundle, compatibleWith: nil)?.cgImage
                cachedAtlas = atlas
                guard let atlas else { return nil }
                let column = tile % 4, row = tile / 4
                let left = column * atlas.width / 4, right = (column + 1) * atlas.width / 4
                let top = row * atlas.height / 2, bottom = (row + 1) * atlas.height / 2
                baseImage = atlas.cropping(to: CGRect(x: left, y: top, width: right - left, height: bottom - top))
                    .map { UIImage(cgImage: $0) }
            }
            guard let baseImage else { return nil }
            let resolved: UIImage
            if bucket > 0, let thumb = baseImage.preparingThumbnail(of: CGSize(width: bucket, height: bucket)) {
                resolved = thumb
            } else {
                resolved = baseImage
            }
            let cost = Int(resolved.size.width * resolved.scale * resolved.size.height * resolved.scale * 4)
            images.setObject(resolved, forKey: cacheKey, cost: max(1, cost))
            return resolved
        }
    }

    private static let catalog: Catalog? = {
        guard let url = Bundle.main.url(forResource: "ExerciseArtworkCatalog", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? Catalog(data: data)
    }()

    static func image(exerciseID: UUID, name: String, targetSize: CGFloat? = nil) -> UIImage? {
        catalog?.image(exerciseID: exerciseID, name: name, targetSize: targetSize)
    }
}

struct ExerciseArtworkView: View {
    let exerciseID: UUID
    let name: String
    var size: CGFloat = 52
    var previewTitle: String? = nil

    static func resolvedImage(exerciseID: UUID, name: String, size: CGFloat = 52) -> UIImage? {
        if ExerciseTechniqueCatalog.bundledHidesArtwork(id: exerciseID, rawName: name) {
            return nil
        }
        return ExerciseArtwork.image(exerciseID: exerciseID, name: name, targetSize: size)
    }

    private var image: UIImage? {
        Self.resolvedImage(exerciseID: exerciseID, name: name, size: size)
    }

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable().scaledToFit().padding(3)
                    .frame(width: size, height: size)
                    .accessibilityLabel("\(previewTitle ?? name)动作图示")
                    .accessibilityIdentifier("exercise-artwork-\(exerciseID.uuidString)")
            } else if previewTitle != nil {
                Text("暂无图示")
                    .font(.caption)
                    .foregroundStyle(AppTheme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(minWidth: size, minHeight: size)
                    .accessibilityIdentifier("exercise-artwork-unavailable-\(exerciseID.uuidString)")
            } else {
                Image(systemName: "dumbbell")
                    .font(.system(size: size * 0.43, weight: .medium))
                    .foregroundStyle(AppTheme.ink)
                    .frame(width: size, height: size)
            }
        }
        .background(.white, in: RoundedRectangle(cornerRadius: size * 0.21, style: .continuous))
        .accessibilityHidden(previewTitle == nil)
    }
}
