import Foundation

public struct BundledVideoAsset: Codable, Equatable, Sendable {
    public let exerciseID: String
    public let sourceURL: URL
    public let filePath: String
    public let sha256: String
    public let byteCount: Int
    public let author: String
    public let sourceStart: Double
    public let sourceEnd: Double
}

public struct BundledMediaCatalog: Sendable {
    private struct FileWrapper: Decodable {
        let format: String
        let version: Int
        let videos: [BundledVideoAsset]
    }

    public let assetsByExerciseID: [String: BundledVideoAsset]
    private let bundle: Bundle

    public init(bundle: Bundle = .main) {
        self.bundle = bundle
        if let url = bundle.url(forResource: "ExerciseVideoCatalog", withExtension: "json"),
           let data = try? Data(contentsOf: url),
           let decoded = try? JSONDecoder().decode(FileWrapper.self, from: data) {
            self.assetsByExerciseID = Dictionary(uniqueKeysWithValues: decoded.videos.map { ($0.exerciseID, $0) })
        } else {
            self.assetsByExerciseID = [:]
        }
    }

    public func asset(for exerciseID: String) -> BundledVideoAsset? {
        assetsByExerciseID[exerciseID]
    }

    public func videoURL(for exerciseID: String) -> URL? {
        guard let item = assetsByExerciseID[exerciseID] else { return nil }
        return bundle.url(forResource: item.sha256, withExtension: "mp4")
    }

    public func posterURL(for exerciseID: String) -> URL? {
        guard let item = assetsByExerciseID[exerciseID] else { return nil }
        return bundle.url(forResource: item.sha256, withExtension: "jpg")
    }
}
