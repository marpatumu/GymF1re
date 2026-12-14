import Foundation

public enum MediaManifestError: LocalizedError, Equatable {
    case unsupportedFormat(String)
    case unsupportedSchemaVersion(Int)
    case emptyEntries
    case duplicateExerciseID(String)
    case invalidAssetHash(String)
    case invalidAssetPath(String)
    case invalidByteCount(String)

    public var errorDescription: String? {
        switch self {
        case .unsupportedFormat(let f): "媒体清单格式不支持：\(f)"
        case .unsupportedSchemaVersion(let v): "媒体清单版本 v\(v) 超出当前支持范围。"
        case .emptyEntries: "媒体清单为空，已保留上一版有效清单。"
        case .duplicateExerciseID(let id): "媒体清单包含重复动作 ID：\(id)"
        case .invalidAssetHash(let id): "媒体哈希格式无效：\(id)"
        case .invalidAssetPath(let path): "媒体相对路径不安全或无效：\(path)"
        case .invalidByteCount(let id): "媒体文件大小无效：\(id)"
        }
    }
}

public struct MediaAssetFile: Codable, Equatable, Sendable {
    public let sha256: String
    public let byteCount: Int
    public let path: String

    public init(sha256: String, byteCount: Int, path: String) {
        self.sha256 = sha256
        self.byteCount = byteCount
        self.path = path
    }

    public var fileName: String {
        URL(fileURLWithPath: path).lastPathComponent
    }

    public func validate(label: String) throws {
        let validHex = sha256.count == 64 && sha256.unicodeScalars.allSatisfy {
            ("0"..."9").contains($0) || ("a"..."f").contains($0)
        }
        guard validHex else { throw MediaManifestError.invalidAssetHash(label) }
        guard byteCount > 0 else { throw MediaManifestError.invalidByteCount(label) }
        guard !path.isEmpty,
              !path.hasPrefix("/"),
              !path.contains(".."),
              !path.contains("\\") else {
            throw MediaManifestError.invalidAssetPath(path)
        }
    }
}

public struct MediaManifestEntry: Codable, Equatable, Sendable {
    public let exerciseID: String
    public let video: MediaAssetFile?
    public let poster: MediaAssetFile?
    public let author: String
    public let sourceURL: String
    public let sourceStart: Double
    public let sourceEnd: Double

    public init(
        exerciseID: String,
        video: MediaAssetFile?,
        poster: MediaAssetFile?,
        author: String = "",
        sourceURL: String = "",
        sourceStart: Double = 0,
        sourceEnd: Double = 0
    ) {
        self.exerciseID = exerciseID
        self.video = video
        self.poster = poster
        self.author = author
        self.sourceURL = sourceURL
        self.sourceStart = sourceStart
        self.sourceEnd = sourceEnd
    }
}

public struct MediaManifestDocument: Codable, Equatable, Sendable {
    public static let expectedFormat = "gymf1re-media-manifest"
    public static let maxSupportedSchemaVersion = 2

    public let format: String
    public let schemaVersion: Int
    public let contentVersion: Int
    public let minAppVersion: String
    public let entries: [MediaManifestEntry]

    public init(
        format: String = Self.expectedFormat,
        schemaVersion: Int = 2,
        contentVersion: Int = 1,
        minAppVersion: String = "1.5.0",
        entries: [MediaManifestEntry]
    ) {
        self.format = format
        self.schemaVersion = schemaVersion
        self.contentVersion = contentVersion
        self.minAppVersion = minAppVersion
        self.entries = entries
    }

    public func validate() throws {
        guard format == Self.expectedFormat else {
            throw MediaManifestError.unsupportedFormat(format)
        }
        guard (1...Self.maxSupportedSchemaVersion).contains(schemaVersion) else {
            throw MediaManifestError.unsupportedSchemaVersion(schemaVersion)
        }
        guard !entries.isEmpty else {
            throw MediaManifestError.emptyEntries
        }
        var seen = Set<String>()
        for entry in entries {
            if !seen.insert(entry.exerciseID).inserted {
                throw MediaManifestError.duplicateExerciseID(entry.exerciseID)
            }
            if let v = entry.video { try v.validate(label: "\(entry.exerciseID).video") }
            if let p = entry.poster { try p.validate(label: "\(entry.exerciseID).poster") }
        }
    }
}

/// Safe, immutable manifest index (never crashes on duplicate IDs).
public struct MediaManifestIndex: Equatable, Sendable {
    public let contentVersion: Int
    public let entries: [MediaManifestEntry]
    public let entriesByExerciseID: [String: MediaManifestEntry]

    public init(entries: [MediaManifestEntry], contentVersion: Int = 1) {
        self.contentVersion = contentVersion
        var ordered: [MediaManifestEntry] = []
        var map: [String: MediaManifestEntry] = [:]
        for entry in entries {
            if map[entry.exerciseID] == nil {
                ordered.append(entry)
                map[entry.exerciseID] = entry
            } else {
                if let idx = ordered.firstIndex(where: { $0.exerciseID == entry.exerciseID }) {
                    ordered[idx] = entry
                }
                map[entry.exerciseID] = entry
            }
        }
        self.entries = ordered
        self.entriesByExerciseID = map
    }

    public init(document: MediaManifestDocument) {
        self.init(entries: document.entries, contentVersion: document.contentVersion)
    }

    public static func decodeSafe(_ data: Data) throws -> MediaManifestDocument {
        let doc = try JSONDecoder().decode(MediaManifestDocument.self, from: data)
        try doc.validate()
        return doc
    }

    public static func loadBundled(bundle: Bundle = .main) -> MediaManifestIndex {
        if let url = bundle.url(forResource: "MediaManifest", withExtension: "json"),
           let data = try? Data(contentsOf: url),
           let doc = try? decodeSafe(data) {
            return MediaManifestIndex(document: doc)
        }
        return MediaManifestIndex(entries: [], contentVersion: 0)
    }

    public func entry(for exerciseID: String) -> MediaManifestEntry? {
        entriesByExerciseID[exerciseID]
    }

    /// Merge incoming entries by exerciseID on top of existing entries without losing unrelated exercises.
    public func merging(overlay: MediaManifestDocument) -> MediaManifestIndex {
        var ordered = entries
        var indexByID = Dictionary(uniqueKeysWithValues: ordered.enumerated().map { ($0.element.exerciseID, $0.offset) })
        for incoming in overlay.entries {
            if let idx = indexByID[incoming.exerciseID] {
                ordered[idx] = incoming
            } else {
                indexByID[incoming.exerciseID] = ordered.count
                ordered.append(incoming)
            }
        }
        return MediaManifestIndex(entries: ordered, contentVersion: max(contentVersion, overlay.contentVersion))
    }

    public var totalVideoBytes: Int {
        var seen = Set<String>()
        return entries.compactMap(\.video).reduce(0) { sum, file in
            seen.insert(file.sha256).inserted ? sum + file.byteCount : sum
        }
    }

    public var videoCount: Int {
        entries.filter { $0.video != nil }.count
    }

    public func bundledPosterURL(for exerciseID: String, bundle: Bundle = .main) -> URL? {
        guard let poster = entriesByExerciseID[exerciseID]?.poster else { return nil }
        return bundle.url(forResource: poster.sha256, withExtension: "jpg")
    }

    public func bundledVideoURL(for exerciseID: String, bundle: Bundle = .main) -> URL? {
        guard let video = entriesByExerciseID[exerciseID]?.video else { return nil }
        return bundle.url(forResource: video.sha256, withExtension: "mp4")
    }
}
