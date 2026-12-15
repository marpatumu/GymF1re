import CryptoKit
import Foundation
import Network
import Observation
import UIKit

struct MediaEndpointConfig: Codable, Equatable, Sendable {
    static let defaultBaseURLString = "https://gymf1re-media.marpatumu.workers.dev"
    static var defaultAccessKey: String {
        let raw = (Bundle.main.object(forInfoDictionaryKey: "GymF1reMediaAccessKey") as? String ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty, !raw.hasPrefix("$(") else { return "" }
        return raw
    }
    static let accessHeaderName = "X-GymF1re-Media-Key"

    var baseURLString: String
    var accessKey: String

    static var `default`: MediaEndpointConfig {
        MediaEndpointConfig(
            baseURLString: defaultBaseURLString,
            accessKey: defaultAccessKey
        )
    }

    var baseURL: URL? {
        let trimmed = baseURLString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return URL(string: trimmed)
    }

    func request(for relativePath: String, etag: String? = nil) -> URLRequest? {
        guard let base = baseURL else { return nil }
        let clean = relativePath.hasPrefix("/") ? String(relativePath.dropFirst()) : relativePath
        let url = base.appendingPathComponent(clean)
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 45)
        req.httpMethod = "GET"
        if !accessKey.isEmpty {
            req.setValue(accessKey, forHTTPHeaderField: Self.accessHeaderName)
        }
        if let etag, !etag.isEmpty {
            req.setValue(etag, forHTTPHeaderField: "If-None-Match")
        }
        return req
    }
}

enum VideoPlaySource: Equatable {
    case offlinePinned(URL)
    case tempCached(URL)
    case bundled(URL)

    var url: URL {
        switch self {
        case .offlinePinned(let u), .tempCached(let u), .bundled(let u): return u
        }
    }

    var badgeText: String {
        switch self {
        case .offlinePinned, .bundled: "已离线"
        case .tempCached: "已缓存"
        }
    }
}

enum VideoItemState: Equatable {
    case offline(URL)
    case cached(URL)
    case downloading(Double)
    case notDownloaded
    case failed(String)
    case noVideo

    var isPlayableLocally: Bool {
        switch self {
        case .offline, .cached: true
        default: false
        }
    }
}

struct MediaPackImportSummary: Equatable {
    let importedVideos: Int
    let skippedExisting: Int
    let failedFiles: Int
    let updatedCatalog: Bool
}

struct CloudSyncSummary: Equatable {
    let catalogUpdated: Bool
    let manifestUpdated: Bool
    let exerciseCount: Int
    let videoCount: Int
}

/// Manages 3-tier media storage (Application Support OfflineMedia / Library Caches LRU / tmp downloads),
/// remote catalog + manifest sync with ETag & rollback, and local Files App offline pack import.
@MainActor
@Observable
final class MediaStore {
    static let tempCacheLimitBytes: Int64 = 150 * 1024 * 1024 // 150 MB LRU cap
    private static let endpointDefaultsKey = "gymf1re.media-endpoint.v1"

    private(set) var exerciseCatalog: ExerciseCatalog
    private(set) var manifest: MediaManifestIndex
    private(set) var endpoint: MediaEndpointConfig

    // Reactive download & storage state
    private(set) var downloadProgress: [String: Double] = [:]
    private(set) var downloadErrors: [String: String] = [:]
    private(set) var offlineVideoSHAs: Set<String> = []
    private(set) var cachedPosterSHAs: Set<String> = []
    private(set) var tempCachedVideoSHAs: Set<String> = []
    private(set) var offlineVideoBytes: Int64 = 0
    private(set) var tempCacheBytes: Int64 = 0
    private(set) var isBatchDownloading = false
    private(set) var batchDoneCount = 0
    private(set) var batchTotalCount = 0
    private(set) var isSyncingCloud = false
    private(set) var lastSyncNote: String = ""
    private(set) var isNetworkConnected = true
    private(set) var isOnCellular = false
    var wifiOnlyAutoDownload = true

    @ObservationIgnored private let fm = FileManager.default
    @ObservationIgnored private let catalogDir: URL
    @ObservationIgnored private let offlineMediaDir: URL
    @ObservationIgnored private let tempCacheDir: URL
    @ObservationIgnored private let tmpDownloadDir: URL
    @ObservationIgnored private let downloadDelegate = MediaDownloadDelegate()
    @ObservationIgnored private let urlSession: URLSession
    @ObservationIgnored private var pathMonitor: NWPathMonitor?
    @ObservationIgnored private var activeDownloadTasks: [String: Task<URL?, Never>] = [:]
    @ObservationIgnored private var pendingPosterSHAs = Set<String>()
    @ObservationIgnored private var batchTask: Task<Void, Never>?

    init() {
        let appSupport = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fm.temporaryDirectory
        let rootDir = appSupport.appendingPathComponent("GymF1re", isDirectory: true)
        self.catalogDir = rootDir.appendingPathComponent("Catalog", isDirectory: true)
        self.offlineMediaDir = rootDir.appendingPathComponent("OfflineMedia", isDirectory: true)

        let caches = fm.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? fm.temporaryDirectory
        self.tempCacheDir = caches.appendingPathComponent("GymF1reMedia", isDirectory: true)
        self.tmpDownloadDir = fm.temporaryDirectory.appendingPathComponent("GymF1reMediaDownload", isDirectory: true)

        if let savedData = UserDefaults.standard.data(forKey: Self.endpointDefaultsKey),
           var decoded = try? JSONDecoder().decode(MediaEndpointConfig.self, from: savedData) {
            let bundledDefault = MediaEndpointConfig.default
            if decoded.baseURLString == MediaEndpointConfig.defaultBaseURLString,
               !bundledDefault.accessKey.isEmpty,
               decoded.accessKey != bundledDefault.accessKey {
                decoded.accessKey = bundledDefault.accessKey
                if let encoded = try? JSONEncoder().encode(decoded) {
                    UserDefaults.standard.set(encoded, forKey: Self.endpointDefaultsKey)
                }
            }
            self.endpoint = decoded
        } else {
            self.endpoint = .default
        }

        let config = URLSessionConfiguration.default
        config.waitsForConnectivity = false
        config.timeoutIntervalForRequest = 30
        config.timeoutIntervalForResource = 180
        self.urlSession = URLSession(configuration: config, delegate: downloadDelegate, delegateQueue: nil)

        self.exerciseCatalog = ExerciseCatalog.bundled
        self.manifest = MediaManifestIndex.loadBundled()

        prepareDirectories()
        loadPersistedCatalogAndManifest()
        cleanupStaleTempDownloads()
        pruneOrphanedMediaFiles()
        rescanDiskInventory()
        startNetworkMonitor()
    }

    deinit {
        pathMonitor?.cancel()
        urlSession.invalidateAndCancel()
    }

    // MARK: - Queries

    var availableVideoCount: Int { manifest.videoCount(in: exerciseCatalog) }

    var offlineVideoCount: Int {
        manifest.activeEntries(in: exerciseCatalog).filter { entry in
            guard let v = entry.video else { return false }
            return offlineVideoSHAs.contains(v.sha256) || manifest.bundledVideoURL(for: entry.exerciseID) != nil
        }.count
    }

    var totalCatalogVideoBytes: Int64 {
        Int64(manifest.totalVideoBytes(in: exerciseCatalog))
    }

    func exercise(_ id: String) -> ExerciseDefinition? {
        exerciseCatalog.exercise(id)
    }

    func alternatives(for exerciseID: String) -> [ExerciseDefinition] {
        exerciseCatalog.alternatives(for: exerciseID)
    }

    func mediaEntry(for exerciseID: String) -> MediaManifestEntry? {
        manifest.entry(for: exerciseID)
    }

    func resolvePlayableVideo(for exerciseID: String) -> VideoPlaySource? {
        guard let video = manifest.entry(for: exerciseID)?.video else { return nil }
        let offlineURL = offlineVideoURL(sha: video.sha256)
        if fm.fileExists(atPath: offlineURL.path) {
            return .offlinePinned(offlineURL)
        }
        let cacheURL = tempCachedVideoURL(sha: video.sha256)
        if fm.fileExists(atPath: cacheURL.path) {
            touchFile(cacheURL)
            return .tempCached(cacheURL)
        }
        if let bundled = manifest.bundledVideoURL(for: exerciseID) {
            return .bundled(bundled)
        }
        return nil
    }

    func posterURL(for exerciseID: String) -> URL? {
        guard let poster = manifest.entry(for: exerciseID)?.poster else { return nil }
        let offline = offlinePosterURL(sha: poster.sha256)
        if cachedPosterSHAs.contains(poster.sha256), fm.fileExists(atPath: offline.path) { return offline }
        return manifest.bundledPosterURL(for: exerciseID)
    }

    func ensurePosterLoaded(for exerciseID: String) {
        guard !AppStore.isUITesting, canAutoDownload(wifiOnly: wifiOnlyAutoDownload),
              let poster = manifest.entry(for: exerciseID)?.poster,
              posterURL(for: exerciseID) == nil,
              let request = endpoint.request(for: "p/\(poster.sha256).jpg"),
              pendingPosterSHAs.insert(poster.sha256).inserted else { return }

        Task(priority: .utility) { [weak self] in
            guard let self else { return }
            defer { self.pendingPosterSHAs.remove(poster.sha256) }
            do {
                let staged = try await self.downloadFile(request: request) { _ in }
                defer { try? self.fm.removeItem(at: staged) }
                guard try await Self.verifyFileOffMain(url: staged, expectedSHA: poster.sha256, expectedBytes: poster.byteCount) else { return }
                try self.atomicInstall(from: staged, to: self.offlinePosterURL(sha: poster.sha256), excludeFromBackup: true)
                self.cachedPosterSHAs.insert(poster.sha256)
            } catch {
                return
            }
        }
    }

    func videoState(for exerciseID: String) -> VideoItemState {
        guard manifest.entry(for: exerciseID)?.video != nil else { return .noVideo }
        if let progress = downloadProgress[exerciseID] {
            return .downloading(progress)
        }
        if let source = resolvePlayableVideo(for: exerciseID) {
            switch source {
            case .offlinePinned(let url), .bundled(let url): return .offline(url)
            case .tempCached(let url): return .cached(url)
            }
        }
        if let err = downloadErrors[exerciseID] {
            return .failed(err)
        }
        return .notDownloaded
    }

    func offlineCount(for exerciseIDs: [String]) -> (ready: Int, total: Int) {
        let withVideo = exerciseIDs.filter { manifest.entry(for: $0)?.video != nil }
        let ready = withVideo.filter { resolvePlayableVideo(for: $0) != nil }.count
        return (ready, withVideo.count)
    }

    func canAutoDownload(wifiOnly: Bool) -> Bool {
        guard isNetworkConnected else { return false }
        return !wifiOnly || !isOnCellular
    }

    // MARK: - Single & Batch Downloads

    @discardableResult
    func downloadVideo(for exerciseID: String, pinOffline: Bool) async -> URL? {
        guard let entry = manifest.entry(for: exerciseID), let video = entry.video else { return nil }

        // Already permanently offline?
        let pinnedURL = offlineVideoURL(sha: video.sha256)
        if fm.fileExists(atPath: pinnedURL.path) {
            downloadErrors.removeValue(forKey: exerciseID)
            return pinnedURL
        }

        // Already in temp cache? Promote instantly if pinOffline requested.
        let cachedURL = tempCachedVideoURL(sha: video.sha256)
        if fm.fileExists(atPath: cachedURL.path) {
            if pinOffline {
                if promoteCachedToOffline(sha: video.sha256) {
                    rescanDiskInventory()
                    return pinnedURL
                }
            } else {
                touchFile(cachedURL)
                return cachedURL
            }
        }

        if let existing = activeDownloadTasks[exerciseID] {
            return await existing.value
        }

        downloadErrors.removeValue(forKey: exerciseID)
        downloadProgress[exerciseID] = 0.02

        let task = Task<URL?, Never> { [weak self] in
            guard let self else { return nil }
            defer {
                self.downloadProgress.removeValue(forKey: exerciseID)
                self.activeDownloadTasks.removeValue(forKey: exerciseID)
            }
            guard let req = self.endpoint.request(for: video.path) else {
                self.downloadErrors[exerciseID] = "云端地址未配置"
                return nil
            }
            do {
                let staged = try await self.downloadFile(request: req) { [weak self] fraction in
                    Task { @MainActor in
                        self?.downloadProgress[exerciseID] = max(0.02, min(0.98, fraction))
                    }
                }
                defer { try? self.fm.removeItem(at: staged) }

                let verified = try await Self.verifyFileOffMain(url: staged, expectedSHA: video.sha256, expectedBytes: video.byteCount)
                guard verified else {
                    self.downloadErrors[exerciseID] = "文件完整性校验失败"
                    return nil
                }

                let destURL = pinOffline ? pinnedURL : cachedURL
                try self.atomicInstall(from: staged, to: destURL, excludeFromBackup: pinOffline)
                if !pinOffline {
                    self.evictTempCacheIfNeeded(excludingSHA: video.sha256)
                }
                self.ensurePosterLoaded(for: exerciseID)
                self.rescanDiskInventory()
                return destURL
            } catch is CancellationError {
                return nil
            } catch {
                self.downloadErrors[exerciseID] = Self.friendlyError(error)
                return nil
            }
        }
        activeDownloadTasks[exerciseID] = task
        return await task.value
    }

    func cancelDownload(for exerciseID: String) {
        activeDownloadTasks[exerciseID]?.cancel()
        activeDownloadTasks.removeValue(forKey: exerciseID)
        downloadProgress.removeValue(forKey: exerciseID)
    }

    func prepareVideos(for exerciseIDs: [String], pinOffline: Bool = true, respectWifiOnly: Bool = true, wifiOnlyPreference: Bool = true) {
        if respectWifiOnly && !canAutoDownload(wifiOnly: wifiOnlyPreference) { return }
        let needed = Array(Set(exerciseIDs)).filter { id in
            guard let video = manifest.entry(for: id)?.video else { return false }
            if pinOffline {
                return !offlineVideoSHAs.contains(video.sha256)
            }
            return resolvePlayableVideo(for: id) == nil
        }
        guard !needed.isEmpty else { return }
        startBatchDownload(exerciseIDs: needed, pinOffline: pinOffline)
    }

    func downloadAllOfflineVideos() {
        let needed = manifest.activeEntries(in: exerciseCatalog).compactMap { entry -> String? in
            guard let video = entry.video else { return nil }
            return offlineVideoSHAs.contains(video.sha256) ? nil : entry.exerciseID
        }
        guard !needed.isEmpty else { return }
        startBatchDownload(exerciseIDs: needed, pinOffline: true)
    }

    func cancelBatchDownload() {
        batchTask?.cancel()
        batchTask = nil
        for key in Array(activeDownloadTasks.keys) {
            activeDownloadTasks[key]?.cancel()
        }
        activeDownloadTasks.removeAll()
        downloadProgress.removeAll()
        isBatchDownloading = false
        batchDoneCount = 0
        batchTotalCount = 0
    }

    private func startBatchDownload(exerciseIDs: [String], pinOffline: Bool) {
        batchTask?.cancel()
        isBatchDownloading = true
        batchDoneCount = 0
        batchTotalCount = exerciseIDs.count

        batchTask = Task { [weak self] in
            guard let self else { return }
            defer {
                self.isBatchDownloading = false
                self.batchTask = nil
            }
            // Limit concurrency to 2 downloads at a time for smooth network & battery behavior.
            var index = 0
            await withTaskGroup(of: Void.self) { group in
                let maxConcurrent = 2
                while index < min(maxConcurrent, exerciseIDs.count) {
                    let id = exerciseIDs[index]
                    index += 1
                    group.addTask {
                        _ = await self.downloadVideo(for: id, pinOffline: pinOffline)
                        await MainActor.run { self.batchDoneCount += 1 }
                    }
                }
                while await group.next() != nil {
                    if Task.isCancelled { break }
                    if index < exerciseIDs.count {
                        let id = exerciseIDs[index]
                        index += 1
                        group.addTask {
                            _ = await self.downloadVideo(for: id, pinOffline: pinOffline)
                            await MainActor.run { self.batchDoneCount += 1 }
                        }
                    }
                }
            }
            self.rescanDiskInventory()
        }
    }

    // MARK: - Remote Catalog & Manifest Sync (ETag + Atomic Paired Rollback)

    private struct StagedCatalogFetch {
        let data: Data
        let document: ExerciseCatalogDocument
        let etag: String?
    }

    private struct StagedManifestFetch {
        let data: Data
        let document: MediaManifestDocument
        let etag: String?
    }

    func syncFromCloud() async -> Result<CloudSyncSummary, Error> {
        guard !isSyncingCloud else {
            return .success(CloudSyncSummary(
                catalogUpdated: false,
                manifestUpdated: false,
                exerciseCount: exerciseCatalog.activeExercises.count,
                videoCount: availableVideoCount
            ))
        }
        isSyncingCloud = true
        defer { isSyncingCloud = false }

        let catCurrentURL = catalogDir.appendingPathComponent("current-catalog.json")
        let catPrevURL = catalogDir.appendingPathComponent("previous-catalog.json")
        let catETagURL = catalogDir.appendingPathComponent("etag-catalog.txt")
        let manCurrentURL = catalogDir.appendingPathComponent("current-manifest.json")
        let manPrevURL = catalogDir.appendingPathComponent("previous-manifest.json")
        let manETagURL = catalogDir.appendingPathComponent("etag-manifest.txt")

        let oldCatalogETag = try? String(contentsOf: catETagURL, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)
        let oldManifestETag = try? String(contentsOf: manETagURL, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)

        do {
            // Stage 1: Fetch and validate BOTH payloads before mutating disk or in-memory state.
            let stagedCatalog = try await fetchCatalogForSync(oldETag: oldCatalogETag)
            let stagedManifest = try await fetchManifestForSync(oldETag: oldManifestETag)

            let nextCatalog = stagedCatalog.map { ExerciseCatalog.bundled.merging(overlay: $0.document) } ?? exerciseCatalog
            let nextManifest = stagedManifest.map { MediaManifestIndex.loadBundled().merging(overlay: $0.document) } ?? manifest

            // Stage 2: Commit both payloads atomically to disk; persist ETags only after both succeed.
            if stagedCatalog != nil || stagedManifest != nil {
                let trackedURLs = [catCurrentURL, catPrevURL, catETagURL, manCurrentURL, manPrevURL, manETagURL]
                let snapshots: [URL: Data?] = Dictionary(uniqueKeysWithValues: trackedURLs.map { url in
                    (url, fm.fileExists(atPath: url.path) ? (try? Data(contentsOf: url)) : nil)
                })
                do {
                    if let stagedCatalog {
                        try atomicSwapWithBackup(data: stagedCatalog.data, current: catCurrentURL, previous: catPrevURL)
                    }
                    if let stagedManifest {
                        try atomicSwapWithBackup(data: stagedManifest.data, current: manCurrentURL, previous: manPrevURL)
                    }
                    if let stagedCatalog, let newETag = stagedCatalog.etag {
                        try newETag.data(using: .utf8)?.write(to: catETagURL, options: .atomic)
                    }
                    if let stagedManifest, let newETag = stagedManifest.etag {
                        try newETag.data(using: .utf8)?.write(to: manETagURL, options: .atomic)
                    }
                } catch {
                    restoreFileSnapshots(snapshots)
                    throw error
                }

                exerciseCatalog = nextCatalog
                manifest = nextManifest
                pruneOrphanedMediaFiles()
                rescanDiskInventory()
            }

            let catUpdated = stagedCatalog != nil
            let manUpdated = stagedManifest != nil
            let summary = CloudSyncSummary(
                catalogUpdated: catUpdated,
                manifestUpdated: manUpdated,
                exerciseCount: exerciseCatalog.activeExercises.count,
                videoCount: availableVideoCount
            )
            if catUpdated || manUpdated {
                lastSyncNote = "已同步至最新动作库（v\(exerciseCatalog.contentVersion)）"
            } else {
                lastSyncNote = "已是最新动作库（v\(exerciseCatalog.contentVersion)）"
            }
            return .success(summary)
        } catch {
            lastSyncNote = "同步失败：\(Self.friendlyError(error))"
            return .failure(error)
        }
    }

    private func fetchCatalogForSync(oldETag: String?) async throws -> StagedCatalogFetch? {
        guard let req = endpoint.request(for: "ExerciseCatalog.json", etag: oldETag) else {
            throw URLError(.badURL)
        }
        let (data, response) = try await urlSession.data(for: req)
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        if http.statusCode == 304 { return nil }
        guard (200...299).contains(http.statusCode) else {
            throw NSError(domain: "GymF1reMedia", code: http.statusCode,
                          userInfo: [NSLocalizedDescriptionKey: http.statusCode == 403 ? "云端访问口令无效（403）" : "云端返回状态码 \(http.statusCode)"])
        }

        let doc = try JSONDecoder().decode(ExerciseCatalogDocument.self, from: data)
        try doc.validate(requiredExerciseIDs: ScientificProgram.requiredTemplateExerciseIDs)
        guard Self.isAppVersionSupported(doc.minAppVersion) else {
            throw NSError(
                domain: "GymF1reMedia",
                code: 426,
                userInfo: [NSLocalizedDescriptionKey: "云端动作库需要 App v\(doc.minAppVersion) 及以上版本，请先更新应用。"]
            )
        }
        let minAllowedVersion = max(ExerciseCatalog.bundled.contentVersion, exerciseCatalog.contentVersion)
        guard doc.contentVersion >= minAllowedVersion else {
            return nil
        }
        let merged = ExerciseCatalog.bundled.merging(overlay: doc)
        for reqID in ScientificProgram.requiredTemplateExerciseIDs {
            guard merged.exercise(reqID)?.status == .active else {
                throw CatalogValidationError.missingRequiredTemplateExercise(reqID)
            }
        }
        return StagedCatalogFetch(data: data, document: doc, etag: http.value(forHTTPHeaderField: "ETag"))
    }

    private func fetchManifestForSync(oldETag: String?) async throws -> StagedManifestFetch? {
        guard let req = endpoint.request(for: "MediaManifest.json", etag: oldETag) else {
            throw URLError(.badURL)
        }
        let (data, response) = try await urlSession.data(for: req)
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        if http.statusCode == 304 { return nil }
        guard (200...299).contains(http.statusCode) else {
            throw NSError(domain: "GymF1reMedia", code: http.statusCode,
                          userInfo: [NSLocalizedDescriptionKey: http.statusCode == 403 ? "云端访问口令无效（403）" : "云端返回状态码 \(http.statusCode)"])
        }

        let doc = try MediaManifestIndex.decodeSafe(data)
        guard Self.isAppVersionSupported(doc.minAppVersion) else {
            throw NSError(
                domain: "GymF1reMedia",
                code: 426,
                userInfo: [NSLocalizedDescriptionKey: "云端媒体清单需要 App v\(doc.minAppVersion) 及以上版本，请先更新应用。"]
            )
        }
        let bundledManifest = MediaManifestIndex.loadBundled()
        let minAllowedVersion = max(bundledManifest.contentVersion, manifest.contentVersion)
        guard doc.contentVersion >= minAllowedVersion else {
            return nil
        }
        return StagedManifestFetch(data: data, document: doc, etag: http.value(forHTTPHeaderField: "ETag"))
    }

    // MARK: - Local Offline Media Pack Import (Files App Directory)

    func importOfflinePack(from folderURL: URL) async -> Result<MediaPackImportSummary, Error> {
        let scoped = folderURL.startAccessingSecurityScopedResource()
        defer { if scoped { folderURL.stopAccessingSecurityScopedResource() } }

        var updatedCatalog = false
        // 1. Optional updated catalog/manifest inside folder (never downgrade newer bundled/active catalog)
        let catFile = folderURL.appendingPathComponent("ExerciseCatalog.json")
        if fm.fileExists(atPath: catFile.path),
           let data = try? Data(contentsOf: catFile),
           let doc = try? JSONDecoder().decode(ExerciseCatalogDocument.self, from: data),
           (try? doc.validate(requiredExerciseIDs: ScientificProgram.requiredTemplateExerciseIDs)) != nil,
           Self.isAppVersionSupported(doc.minAppVersion),
           doc.contentVersion >= max(ExerciseCatalog.bundled.contentVersion, exerciseCatalog.contentVersion) {
            let candidateCatalog = ExerciseCatalog.bundled.merging(overlay: doc)
            if ScientificProgram.requiredTemplateExerciseIDs.allSatisfy({ candidateCatalog.exercise($0)?.status == .active }) {
                let currentURL = catalogDir.appendingPathComponent("current-catalog.json")
                let prevURL = catalogDir.appendingPathComponent("previous-catalog.json")
                try? atomicSwapWithBackup(data: data, current: currentURL, previous: prevURL)
                try? fm.removeItem(at: catalogDir.appendingPathComponent("etag-catalog.txt"))
                exerciseCatalog = candidateCatalog
                updatedCatalog = true
            }
        }

        let manFile = folderURL.appendingPathComponent("MediaManifest.json")
        let bundledManifest = MediaManifestIndex.loadBundled()
        if fm.fileExists(atPath: manFile.path),
           let data = try? Data(contentsOf: manFile),
           let doc = try? MediaManifestIndex.decodeSafe(data),
           Self.isAppVersionSupported(doc.minAppVersion),
           doc.contentVersion >= max(bundledManifest.contentVersion, manifest.contentVersion) {
            let merged = manifest.merging(overlay: doc)
            let mergedDoc = MediaManifestDocument(
                schemaVersion: doc.schemaVersion,
                contentVersion: merged.contentVersion,
                minAppVersion: doc.minAppVersion,
                entries: merged.entries
            )
            if let encoded = try? JSONEncoder().encode(mergedDoc) {
                let currentURL = catalogDir.appendingPathComponent("current-manifest.json")
                let prevURL = catalogDir.appendingPathComponent("previous-manifest.json")
                try? atomicSwapWithBackup(data: encoded, current: currentURL, previous: prevURL)
                try? fm.removeItem(at: catalogDir.appendingPathComponent("etag-manifest.txt"))
            }
            manifest = merged
            updatedCatalog = true
        }

        if updatedCatalog {
            pruneOrphanedMediaFiles()
        }

        // 2. Import videos & posters matching active catalog + manifest
        var imported = 0
        var skipped = 0
        var failed = 0

        for entry in manifest.activeEntries(in: exerciseCatalog) {
            if let video = entry.video {
                let dest = offlineVideoURL(sha: video.sha256)
                if fm.fileExists(atPath: dest.path) {
                    skipped += 1
                } else {
                    let candidates = [
                        folderURL.appendingPathComponent(video.path),
                        folderURL.appendingPathComponent("videos").appendingPathComponent("\(video.sha256).mp4"),
                        folderURL.appendingPathComponent("\(video.sha256).mp4"),
                    ]
                    if let src = candidates.first(where: { fm.fileExists(atPath: $0.path) }) {
                        do {
                            let ok = try await Self.verifyFileOffMain(url: src, expectedSHA: video.sha256, expectedBytes: video.byteCount)
                            if ok {
                                try atomicCopyInstall(from: src, to: dest, excludeFromBackup: true)
                                imported += 1
                            } else {
                                failed += 1
                            }
                        } catch {
                            failed += 1
                        }
                    }
                }
            }
            if let poster = entry.poster {
                let destP = offlinePosterURL(sha: poster.sha256)
                if !fm.fileExists(atPath: destP.path) {
                    let candidates = [
                        folderURL.appendingPathComponent(poster.path),
                        folderURL.appendingPathComponent("\(poster.sha256).jpg"),
                    ]
                    if let src = candidates.first(where: { fm.fileExists(atPath: $0.path) }) {
                        do {
                            guard try await Self.verifyFileOffMain(url: src, expectedSHA: poster.sha256, expectedBytes: poster.byteCount) else {
                                failed += 1
                                continue
                            }
                            try atomicCopyInstall(from: src, to: destP, excludeFromBackup: true)
                            cachedPosterSHAs.insert(poster.sha256)
                        } catch {
                            failed += 1
                        }
                    }
                }
            }
        }

        rescanDiskInventory()
        return .success(MediaPackImportSummary(
            importedVideos: imported,
            skippedExisting: skipped,
            failedFiles: failed,
            updatedCatalog: updatedCatalog
        ))
    }

    // MARK: - Removal & Cache Maintenance

    func removeOfflineVideo(for exerciseID: String) {
        guard let sha = manifest.entry(for: exerciseID)?.video?.sha256 else { return }
        // Only remove file if no other active exercise shares the same SHA
        let shared = manifest.activeEntries(in: exerciseCatalog).filter { $0.video?.sha256 == sha }.count > 1
        guard !shared else { return }
        try? fm.removeItem(at: offlineVideoURL(sha: sha))
        rescanDiskInventory()
    }

    func clearTempCache() {
        let dir = tempCacheDir.appendingPathComponent("v", isDirectory: true)
        if let files = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) {
            for file in files { try? fm.removeItem(at: file) }
        }
        pruneOrphanedMediaFiles()
        rescanDiskInventory()
    }

    /// Removes offline/temp MP4s and cached posters whose SHA-256 is no longer referenced by any active exercise.
    func pruneOrphanedMediaFiles() {
        guard !exerciseCatalog.activeExercises.isEmpty, !manifest.entries.isEmpty else { return }
        let activeVideos = manifest.activeVideoSHAs(in: exerciseCatalog)
        let activePosters = manifest.activePosterSHAs(in: exerciseCatalog)

        for videoDir in [
            offlineMediaDir.appendingPathComponent("v", isDirectory: true),
            tempCacheDir.appendingPathComponent("v", isDirectory: true),
        ] {
            if let files = try? fm.contentsOfDirectory(at: videoDir, includingPropertiesForKeys: nil) {
                for file in files where file.pathExtension.lowercased() == "mp4" {
                    let stem = file.deletingPathExtension().lastPathComponent
                    if stem.count == 64 && !activeVideos.contains(stem) {
                        try? fm.removeItem(at: file)
                    }
                }
            }
        }

        let posterDir = offlineMediaDir.appendingPathComponent("p", isDirectory: true)
        if let files = try? fm.contentsOfDirectory(at: posterDir, includingPropertiesForKeys: nil) {
            for file in files where file.pathExtension.lowercased() == "jpg" {
                let stem = file.deletingPathExtension().lastPathComponent
                if !activePosters.contains(stem) {
                    try? fm.removeItem(at: file)
                }
            }
        }
    }

    func clearAllOfflineVideos() {
        cancelBatchDownload()
        let dir = offlineMediaDir.appendingPathComponent("v", isDirectory: true)
        if let files = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) {
            for file in files { try? fm.removeItem(at: file) }
        }
        downloadErrors.removeAll()
        rescanDiskInventory()
    }

    func updateEndpoint(_ newConfig: MediaEndpointConfig) {
        endpoint = newConfig
        if let encoded = try? JSONEncoder().encode(newConfig) {
            UserDefaults.standard.set(encoded, forKey: Self.endpointDefaultsKey)
        }
    }

    // MARK: - Internal Helpers

    private func prepareDirectories() {
        let dirs = [
            catalogDir,
            offlineMediaDir.appendingPathComponent("v", isDirectory: true),
            offlineMediaDir.appendingPathComponent("p", isDirectory: true),
            tempCacheDir.appendingPathComponent("v", isDirectory: true),
            tmpDownloadDir,
        ]
        for dir in dirs {
            try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        excludeFromBackup(offlineMediaDir)
    }

    private func loadPersistedCatalogAndManifest() {
        let bundledCatalog = ExerciseCatalog.bundled
        let bundledManifest = MediaManifestIndex.loadBundled()

        let currentCatURL = catalogDir.appendingPathComponent("current-catalog.json")
        let previousCatURL = catalogDir.appendingPathComponent("previous-catalog.json")
        let currentManURL = catalogDir.appendingPathComponent("current-manifest.json")
        let previousManURL = catalogDir.appendingPathComponent("previous-manifest.json")

        let currentCatExists = fm.fileExists(atPath: currentCatURL.path)
        let currentManExists = fm.fileExists(atPath: currentManURL.path)

        let currentCatDoc = decodeValidPersistedCatalog(at: currentCatURL, minVersion: bundledCatalog.contentVersion)
        let currentManDoc = decodeValidPersistedManifest(at: currentManURL, minVersion: bundledManifest.contentVersion)

        let currentPairCorrupt = (currentCatExists && currentCatDoc == nil) || (currentManExists && currentManDoc == nil)
        if currentPairCorrupt {
            // Roll back both together and clear stale ETags so next cloud sync re-fetches cleanly.
            try? fm.removeItem(at: catalogDir.appendingPathComponent("etag-catalog.txt"))
            try? fm.removeItem(at: catalogDir.appendingPathComponent("etag-manifest.txt"))
            if let prevCat = decodeValidPersistedCatalog(at: previousCatURL, minVersion: bundledCatalog.contentVersion) {
                exerciseCatalog = bundledCatalog.merging(overlay: prevCat)
            }
            if let prevMan = decodeValidPersistedManifest(at: previousManURL, minVersion: bundledManifest.contentVersion) {
                manifest = bundledManifest.merging(overlay: prevMan)
            }
            return
        }

        if let currentCatDoc {
            exerciseCatalog = bundledCatalog.merging(overlay: currentCatDoc)
        } else if let prevCat = decodeValidPersistedCatalog(at: previousCatURL, minVersion: bundledCatalog.contentVersion) {
            exerciseCatalog = bundledCatalog.merging(overlay: prevCat)
        }

        if let currentManDoc {
            manifest = bundledManifest.merging(overlay: currentManDoc)
        } else if let prevMan = decodeValidPersistedManifest(at: previousManURL, minVersion: bundledManifest.contentVersion) {
            manifest = bundledManifest.merging(overlay: prevMan)
        }
    }

    private func decodeValidPersistedCatalog(at url: URL, minVersion: Int) -> ExerciseCatalogDocument? {
        guard let data = try? Data(contentsOf: url),
              let doc = try? JSONDecoder().decode(ExerciseCatalogDocument.self, from: data),
              (try? doc.validate(requiredExerciseIDs: ScientificProgram.requiredTemplateExerciseIDs)) != nil,
              Self.isAppVersionSupported(doc.minAppVersion),
              doc.contentVersion >= minVersion else {
            return nil
        }
        let merged = ExerciseCatalog.bundled.merging(overlay: doc)
        guard ScientificProgram.requiredTemplateExerciseIDs.allSatisfy({ merged.exercise($0)?.status == .active }) else {
            return nil
        }
        return doc
    }

    private func decodeValidPersistedManifest(at url: URL, minVersion: Int) -> MediaManifestDocument? {
        guard let data = try? Data(contentsOf: url),
              let doc = try? MediaManifestIndex.decodeSafe(data),
              Self.isAppVersionSupported(doc.minAppVersion),
              doc.contentVersion >= minVersion else {
            return nil
        }
        return doc
    }

    private func restoreFileSnapshots(_ snapshots: [URL: Data?]) {
        for (url, originalData) in snapshots {
            if let originalData {
                try? originalData.write(to: url, options: .atomic)
            } else {
                try? fm.removeItem(at: url)
            }
        }
    }

    private static func isAppVersionSupported(_ minAppVersion: String) -> Bool {
        let required = minAppVersion.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !required.isEmpty else { return true }
        guard let currentRaw = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String else {
            return true
        }
        let current = currentRaw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !current.isEmpty else { return true }
        return compareSemanticVersion(current, required) != .orderedAscending
    }

    private static func compareSemanticVersion(_ lhs: String, _ rhs: String) -> ComparisonResult {
        let lParts = lhs.split(separator: ".").map { Int($0) ?? 0 }
        let rParts = rhs.split(separator: ".").map { Int($0) ?? 0 }
        let count = max(lParts.count, rParts.count)
        for i in 0..<count {
            let l = i < lParts.count ? lParts[i] : 0
            let r = i < rParts.count ? rParts[i] : 0
            if l < r { return .orderedAscending }
            if l > r { return .orderedDescending }
        }
        return .orderedSame
    }

    private func cleanupStaleTempDownloads() {
        guard let files = try? fm.contentsOfDirectory(at: tmpDownloadDir, includingPropertiesForKeys: nil) else { return }
        for f in files { try? fm.removeItem(at: f) }
    }

    private func rescanDiskInventory() {
        let posterDir = offlineMediaDir.appendingPathComponent("p", isDirectory: true)
        let posters = (try? fm.contentsOfDirectory(at: posterDir, includingPropertiesForKeys: nil)) ?? []
        cachedPosterSHAs = Set(posters.filter { $0.pathExtension == "jpg" }.map { $0.deletingPathExtension().lastPathComponent })
        let (offSHAs, offBytes) = scanVideoDir(offlineMediaDir.appendingPathComponent("v", isDirectory: true))
        let (tmpSHAs, tmpBytes) = scanVideoDir(tempCacheDir.appendingPathComponent("v", isDirectory: true))
        offlineVideoSHAs = offSHAs
        offlineVideoBytes = offBytes
        tempCachedVideoSHAs = tmpSHAs
        tempCacheBytes = tmpBytes
    }

    private func scanVideoDir(_ dir: URL) -> (Set<String>, Int64) {
        guard let files = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.fileSizeKey]) else {
            return ([], 0)
        }
        var shas = Set<String>()
        var total: Int64 = 0
        for file in files where file.pathExtension.lowercased() == "mp4" {
            let stem = file.deletingPathExtension().lastPathComponent
            if stem.count == 64 {
                shas.insert(stem)
                let size = (try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
                total += Int64(size)
            }
        }
        return (shas, total)
    }

    private func offlineVideoURL(sha: String) -> URL {
        offlineMediaDir.appendingPathComponent("v", isDirectory: true).appendingPathComponent("\(sha).mp4")
    }

    private func offlinePosterURL(sha: String) -> URL {
        offlineMediaDir.appendingPathComponent("p", isDirectory: true).appendingPathComponent("\(sha).jpg")
    }

    private func tempCachedVideoURL(sha: String) -> URL {
        tempCacheDir.appendingPathComponent("v", isDirectory: true).appendingPathComponent("\(sha).mp4")
    }

    private func promoteCachedToOffline(sha: String) -> Bool {
        let src = tempCachedVideoURL(sha: sha)
        let dst = offlineVideoURL(sha: sha)
        do {
            try atomicInstall(from: src, to: dst, excludeFromBackup: true)
            return true
        } catch {
            return false
        }
    }

    private func downloadFile(request: URLRequest, onProgress: @escaping @Sendable (Double) -> Void) async throws -> URL {
        let staged = tmpDownloadDir.appendingPathComponent("\(UUID().uuidString).tmp")
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                let task = urlSession.downloadTask(with: request)
                downloadDelegate.register(
                    taskID: task.taskIdentifier,
                    destination: staged,
                    onProgress: onProgress,
                    completion: { result in continuation.resume(with: result) }
                )
                task.resume()
            }
        } onCancel: {
            downloadDelegate.cancelAllMatching(destination: staged)
        }
    }

    private nonisolated static func verifyFileOffMain(url: URL, expectedSHA: String, expectedBytes: Int) async throws -> Bool {
        try await Task.detached(priority: .utility) {
            let attrs = try FileManager.default.attributesOfItem(atPath: url.path)
            let size = (attrs[.size] as? NSNumber)?.intValue ?? -1
            guard size == expectedBytes else { return false }
            let handle = try FileHandle(forReadingFrom: url)
            defer { try? handle.close() }
            var hasher = SHA256()
            while true {
                let chunk = try handle.read(upToCount: 256 * 1024) ?? Data()
                if chunk.isEmpty { break }
                hasher.update(data: chunk)
            }
            let digest = hasher.finalize().map { String(format: "%02x", $0) }.joined()
            return digest == expectedSHA
        }.value
    }

    private func atomicInstall(from src: URL, to dst: URL, excludeFromBackup: Bool) throws {
        try fm.createDirectory(at: dst.deletingLastPathComponent(), withIntermediateDirectories: true)
        if fm.fileExists(atPath: dst.path) {
            _ = try fm.replaceItemAt(dst, withItemAt: src)
        } else {
            try fm.moveItem(at: src, to: dst)
        }
        if excludeFromBackup { self.excludeFromBackup(dst) }
    }

    private func atomicCopyInstall(from src: URL, to dst: URL, excludeFromBackup: Bool) throws {
        let tmp = tmpDownloadDir.appendingPathComponent("\(UUID().uuidString).copy")
        try? fm.removeItem(at: tmp)
        try fm.copyItem(at: src, to: tmp)
        try atomicInstall(from: tmp, to: dst, excludeFromBackup: excludeFromBackup)
    }

    private func atomicSwapWithBackup(data: Data, current: URL, previous: URL) throws {
        if fm.fileExists(atPath: current.path) {
            try? fm.removeItem(at: previous)
            try? fm.copyItem(at: current, to: previous)
        }
        try data.write(to: current, options: .atomic)
    }

    private func evictTempCacheIfNeeded(excludingSHA activeSHA: String?) {
        let dir = tempCacheDir.appendingPathComponent("v", isDirectory: true)
        guard let files = try? fm.contentsOfDirectory(
            at: dir,
            includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey]
        ) else { return }

        struct Entry { let url: URL; let sha: String; let size: Int64; let modified: Date }
        var entries: [Entry] = files.compactMap { url in
            guard url.pathExtension.lowercased() == "mp4" else { return nil }
            let vals = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
            return Entry(
                url: url,
                sha: url.deletingPathExtension().lastPathComponent,
                size: Int64(vals?.fileSize ?? 0),
                modified: vals?.contentModificationDate ?? .distantPast
            )
        }
        var total = entries.reduce(Int64(0)) { $0 + $1.size }
        guard total > Self.tempCacheLimitBytes else { return }

        entries.sort { $0.modified < $1.modified } // Oldest first (LRU)
        for item in entries where total > Self.tempCacheLimitBytes {
            if item.sha == activeSHA { continue }
            try? fm.removeItem(at: item.url)
            total -= item.size
        }
    }

    private func touchFile(_ url: URL) {
        try? fm.setAttributes([.modificationDate: Date()], ofItemAtPath: url.path)
    }

    private func excludeFromBackup(_ url: URL) {
        var mutable = url
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? mutable.setResourceValues(values)
    }

    private func startNetworkMonitor() {
        let monitor = NWPathMonitor()
        monitor.pathUpdateHandler = { [weak self] path in
            Task { @MainActor in
                self?.isNetworkConnected = (path.status == .satisfied)
                self?.isOnCellular = path.isExpensive
            }
        }
        monitor.start(queue: DispatchQueue(label: "com.gymf1re.net-monitor", qos: .utility))
        self.pathMonitor = monitor
    }

    private static func friendlyError(_ error: Error) -> String {
        if let urlError = error as? URLError {
            switch urlError.code {
            case .notConnectedToInternet, .networkConnectionLost: return "当前无网络连接"
            case .timedOut: return "连接超时，请检查网络或代理"
            case .cannotFindHost, .cannotConnectToHost: return "无法连接云端媒体服务"
            default: return urlError.localizedDescription
            }
        }
        return error.localizedDescription
    }

    static func formatBytes(_ bytes: Int64) -> String {
        if bytes <= 0 { return "0 MB" }
        let mb = Double(bytes) / 1_000_000.0
        if mb < 1.0 {
            return String(format: "%.0f KB", Double(bytes) / 1000.0)
        }
        return String(format: "%.1f MB", mb)
    }
}

private final class MediaDownloadDelegate: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private struct Callback {
        let destination: URL
        let onProgress: @Sendable (Double) -> Void
        let completion: (Result<URL, Error>) -> Void
    }

    private let lock = NSLock()
    private var callbacks: [Int: Callback] = [:]
    private weak var lastSession: URLSession?

    func register(
        taskID: Int,
        destination: URL,
        onProgress: @escaping @Sendable (Double) -> Void,
        completion: @escaping (Result<URL, Error>) -> Void
    ) {
        lock.lock()
        callbacks[taskID] = Callback(destination: destination, onProgress: onProgress, completion: completion)
        lock.unlock()
    }

    func cancelAllMatching(destination: URL) {
        lock.lock()
        let matchingIDs = callbacks.filter { $0.value.destination == destination }.map(\.key)
        lock.unlock()
        guard !matchingIDs.isEmpty, let session = lastSession else { return }
        session.getAllTasks { tasks in
            for t in tasks where matchingIDs.contains(t.taskIdentifier) {
                t.cancel()
            }
        }
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        lastSession = session
        guard totalBytesExpectedToWrite > 0 else { return }
        let fraction = Double(totalBytesWritten) / Double(totalBytesExpectedToWrite)
        lock.lock()
        let cb = callbacks[downloadTask.taskIdentifier]
        lock.unlock()
        cb?.onProgress(fraction)
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        lastSession = session
        lock.lock()
        let cb = callbacks.removeValue(forKey: downloadTask.taskIdentifier)
        lock.unlock()
        guard let cb else { return }

        if let http = downloadTask.response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            let msg = http.statusCode == 403 ? "云端访问口令无效（403）" : "云端返回错误（HTTP \(http.statusCode)）"
            cb.completion(.failure(NSError(domain: "GymF1reMedia", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: msg])))
            return
        }
        do {
            let fm = FileManager.default
            try fm.createDirectory(at: cb.destination.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? fm.removeItem(at: cb.destination)
            try fm.moveItem(at: location, to: cb.destination)
            cb.completion(.success(cb.destination))
        } catch {
            cb.completion(.failure(error))
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let error else { return }
        lock.lock()
        let cb = callbacks.removeValue(forKey: task.taskIdentifier)
        lock.unlock()
        cb?.completion(.failure(error))
    }
}
