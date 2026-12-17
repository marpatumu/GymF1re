import Photos
import SwiftUI
import UIKit
import UniformTypeIdentifiers

private struct SharePosterPNGFile: Transferable {
    let pngData: Data
    let filename: String

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .png) { item in
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent("GymF1reShare", isDirectory: true)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let safeName = item.filename.replacingOccurrences(of: "/", with: "-")
            let fileURL = dir.appendingPathComponent(safeName)
            try item.pngData.write(to: fileURL, options: .atomic)
            return SentTransferredFile(fileURL)
        }
        DataRepresentation(exportedContentType: .png) { item in
            item.pngData
        }
    }
}

private enum PhotoSaveState: Equatable {
    case idle
    case saving
    case saved
}

struct WorkoutShareSheet: View {
    let workout: CompletedWorkout
    @Environment(\.dismiss) private var dismiss
    @AppStorage("share.lastWorkoutStyle") private var lastChoice = ""
    @AppStorage("share.duskHideDetails") private var duskHideDetails = false

    @State private var renderedCache: [String: (image: UIImage, pngData: Data)] = [:]
    @State private var thumbnails: [SharePosterStyle: UIImage] = [:]
    @State private var renderFailed = false
    @State private var saveState: PhotoSaveState = .idle
    @State private var showPhotoPermissionAlert = false
    @State private var photoSaveError: String?

    private var style: SharePosterStyle {
        SharePosterStyle.allCases.first { lastChoice == "\(workout.id)-\($0.rawValue)" } ?? .titan
    }

    private var record: SharePosterRecord {
        SharePosterRecord(workout: workout, showDetails: style != .dusk || !duskHideDetails)
    }

    private var currentCacheKey: String {
        "\(style.rawValue)-\(style == .dusk ? (duskHideDetails ? "summary" : "full") : "full")"
    }

    private var currentOutput: (image: UIImage, pngData: Data)? {
        renderedCache[currentCacheKey]
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 14) {
                if let output = currentOutput {
                    let previewImage = Image(uiImage: output.image)
                    previewImage
                        .resizable()
                        .aspectRatio(3.0 / 4.0, contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .accessibilityLabel(accessibilitySummary)
                        .accessibilityIdentifier("share-workout-sheet")
                        .shadow(color: .black.opacity(0.22), radius: 18, y: 8)
                        .frame(maxWidth: 400, maxHeight: .infinity)
                        .layoutPriority(-1)

                    if style == .dusk {
                        duskDetailToggle
                    }

                    stylePicker

                    HStack(spacing: 10) {
                        saveToPhotosButton(output: output)

                        ShareLink(
                            item: SharePosterPNGFile(
                                pngData: output.pngData,
                                filename: record.suggestedFilename(style: style)
                            ),
                            preview: SharePreview("\(AppBrand.name) · \(workout.displayTitle)", image: previewImage)
                        ) {
                            Label("分享打卡图", systemImage: "square.and.arrow.up")
                                .font(.headline)
                                .frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .gymGlassButton(prominent: true)
                        .tint(EmberTheme.ember)
                        .accessibilityIdentifier("share-workout-image")
                    }
                } else if renderFailed {
                    ContentUnavailableView {
                        Label("打卡图生成失败", systemImage: "photo")
                    } description: {
                        Text("训练记录已保留。")
                    } actions: {
                        Button("重新生成", action: renderCurrent)
                    }
                    if style == .dusk {
                        duskDetailToggle
                    }
                    stylePicker
                } else {
                    ProgressView("正在生成高清分享图…")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    stylePicker
                }
            }
            .frame(maxWidth: 440)
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background { AtmosphericBackdrop() }
            .navigationTitle("分享打卡图")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("返回") { dismiss() }
                        .accessibilityIdentifier("share-workout-close")
                }
            }
            .alert("未获得相册写入权限", isPresented: $showPhotoPermissionAlert) {
                Button("去设置") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                }
                Button("取消", role: .cancel) {}
            } message: {
                Text("请在系统设置中允许「训记FIRE」添加照片，以直接保存 1440×1920 高清打卡图。")
            }
            .alert(
                "保存失败",
                isPresented: Binding(
                    get: { photoSaveError != nil },
                    set: { if !$0 { photoSaveError = nil } }
                )
            ) {
                Button("好", role: .cancel) { photoSaveError = nil }
            } message: {
                Text(photoSaveError ?? "请稍后重试，或通过右侧「分享打卡图」保存。")
            }
            .onChange(of: currentCacheKey, initial: true) { _, _ in
                saveState = .idle
                renderCurrent()
            }
            .task(id: duskHideDetails) {
                await renderAllThumbnails()
            }
        }
    }

    private func saveToPhotosButton(output: (image: UIImage, pngData: Data)) -> some View {
        let filename = record.suggestedFilename(style: style)
        let isSaved = saveState == .saved
        return Button {
            Task { await saveToPhotoLibrary(pngData: output.pngData, filename: filename) }
        } label: {
            Group {
                switch saveState {
                case .idle:
                    Label("存相册", systemImage: "arrow.down.to.line")
                case .saving:
                    ProgressView()
                        .controlSize(.small)
                case .saved:
                    Label("已存相册", systemImage: "checkmark")
                }
            }
            .font(.subheadline.weight(.bold))
            .lineLimit(1)
            .foregroundStyle(isSaved ? Color(red: 52/255, green: 211/255, blue: 153/255) : Color.primary)
            .frame(minWidth: 112, minHeight: 44)
        }
        .gymGlassButton(prominent: false)
        .disabled(saveState == .saving)
        .accessibilityLabel(isSaved ? "已保存到相册" : "一键保存到相册")
        .accessibilityIdentifier("save-workout-image")
    }

    @MainActor
    private func saveToPhotoLibrary(pngData: Data, filename: String) async {
        guard saveState != .saving else { return }
        saveState = .saving
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else {
            saveState = .idle
            showPhotoPermissionAlert = true
            return
        }
        do {
            try await PHPhotoLibrary.shared().performChanges {
                let request = PHAssetCreationRequest.forAsset()
                let options = PHAssetResourceCreationOptions()
                options.originalFilename = filename
                options.uniformTypeIdentifier = UTType.png.identifier
                request.addResource(with: .photo, data: pngData, options: options)
            }
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            saveState = .saved
            let keyAtSave = currentCacheKey
            try? await Task.sleep(for: .seconds(2.2))
            if currentCacheKey == keyAtSave && saveState == .saved {
                saveState = .idle
            }
        } catch {
            saveState = .idle
            photoSaveError = error.localizedDescription
        }
    }

    private var accessibilitySummary: String {
        let base = "\(style.title)，\(workout.day.id)，\(workout.displayTitle)，已练 \(record.totalExercises) 个动作，\(record.totalSets) 组"
        if style == .dusk && duskHideDetails {
            return "\(base)，仅摘要"
        }
        return base
    }

    private var duskDetailToggle: some View {
        Button {
            withAnimation(.snappy(duration: 0.22)) {
                duskHideDetails.toggle()
            }
        } label: {
            HStack(spacing: 10) {
                Label("隐藏动作明细", systemImage: duskHideDetails ? "eye.slash.fill" : "list.bullet")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                Spacer()
                ZStack(alignment: duskHideDetails ? .trailing : .leading) {
                    Capsule()
                        .fill(duskHideDetails ? EmberTheme.ember : Color.secondary.opacity(0.32))
                        .frame(width: 46, height: 27)
                    Circle()
                        .fill(Color.white)
                        .shadow(color: .black.opacity(0.20), radius: 2, y: 1)
                        .frame(width: 23, height: 23)
                        .padding(2)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("隐藏动作明细")
        .accessibilityValue(duskHideDetails ? "已隐藏" : "已显示")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("share-dusk-hide-details")
    }

    private var stylePicker: some View {
        HStack(spacing: 6) {
            ForEach(SharePosterStyle.allCases) { option in
                let selected = option == style
                Button {
                    lastChoice = "\(workout.id)-\(option.rawValue)"
                } label: {
                    VStack(spacing: 6) {
                        Color.clear
                            .aspectRatio(3.0 / 4.0, contentMode: .fit)
                            .frame(maxHeight: 68)
                            .overlay {
                                if let thumb = thumbnails[option] {
                                    Image(uiImage: thumb)
                                        .resizable()
                                        .scaledToFill()
                                } else if let art = SharePosterRenderer.loadArt(option.artAssetName) {
                                    Image(uiImage: art)
                                        .resizable()
                                        .scaledToFill()
                                } else {
                                    Color(white: 0.14)
                                }
                            }
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .padding(2.5)
                            .overlay {
                                RoundedRectangle(cornerRadius: 10.5, style: .continuous)
                                    .strokeBorder(selected ? EmberTheme.ember : Color.white.opacity(0.10), lineWidth: selected ? 2 : 0.75)
                            }
                        Text(option.title)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                            .font(.caption.weight(selected ? .bold : .medium))
                            .foregroundStyle(selected ? EmberTheme.ember : Color.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(option.title)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier("share-style-\(option.rawValue)")
            }
        }
    }

    private func renderCurrent() {
        let key = currentCacheKey
        if renderedCache[key] != nil {
            renderFailed = false
            return
        }
        if let result = SharePosterRenderer.renderPNGData(
            style: style,
            record: record,
            width: SharePosterRenderer.exportWidth
        ) {
            renderedCache[key] = result
            renderFailed = false
        } else {
            renderFailed = true
        }
    }

    private func renderAllThumbnails() async {
        let baseWorkout = workout
        let hideDetails = duskHideDetails
        let generated: [SharePosterStyle: UIImage] = await Task.detached(priority: .userInitiated) {
            var map: [SharePosterStyle: UIImage] = [:]
            for option in SharePosterStyle.allCases {
                let rec = SharePosterRecord(workout: baseWorkout, showDetails: option != .dusk || !hideDetails)
                if let img = SharePosterRenderer.renderImage(style: option, record: rec, width: 156) {
                    map[option] = img
                }
            }
            return map
        }.value
        thumbnails = generated
    }
}
