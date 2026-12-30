import SwiftUI
import UniformTypeIdentifiers

struct SettingsSheet: View {
    @Bindable var store: AppStore

    @State private var showingExporter = false
    @State private var showingImporter = false
    @State private var showingMediaPackImporter = false
    @State private var confirmingClearOffline = false
    @State private var confirmingResetSwaps = false
    @State private var exportDocument = GymF1reBackupDocument(data: Data())
    @State private var alertTitle = ""
    @State private var alertMessage = ""
    @State private var showingAlert = false

    private var reminderTimeBinding: Binding<Date> {
        Binding(
            get: {
                var comps = DateComponents()
                comps.hour = store.database.preferences.reminderHour
                comps.minute = store.database.preferences.reminderMinute
                return Calendar.current.date(from: comps) ?? Date()
            },
            set: { newDate in
                let comps = Calendar.current.dateComponents([.hour, .minute], from: newDate)
                store.updatePreferences { prefs in
                    prefs.reminderHour = comps.hour ?? 19
                    prefs.reminderMinute = comps.minute ?? 0
                }
            }
        )
    }

    var body: some View {
        Form {
            Section {
                let warmupCount = store.exerciseCatalog.exercises(in: .warmup).count
                LabeledContent(
                    "动作总数",
                    value: warmupCount > 0
                        ? "\(store.exerciseCatalog.activeExercises.count) 个（含 \(warmupCount) 个热身）"
                        : "\(store.exerciseCatalog.activeExercises.count) 个"
                )
                LabeledContent(
                    "已离线视频",
                    value: "\(store.mediaStore.offlineVideoCount) / \(store.mediaStore.availableVideoCount) 支"
                )
                .accessibilityIdentifier("settings-media-offline-count")
                LabeledContent("离线视频占用", value: MediaStore.formatBytes(store.mediaStore.offlineVideoBytes))
                LabeledContent("临时缓存", value: MediaStore.formatBytes(store.mediaStore.tempCacheBytes))

                Toggle("仅 Wi-Fi 自动下载", isOn: Binding(
                    get: { store.database.preferences.wifiOnlyAutoDownload },
                    set: { value in store.updatePreferences { $0.wifiOnlyAutoDownload = value } }
                ))

                Toggle("进入时自动准备今日示范", isOn: Binding(
                    get: { store.database.preferences.autoPrepareTodayVideos },
                    set: { value in store.updatePreferences { $0.autoPrepareTodayVideos = value } }
                ))

                if store.mediaStore.isBatchDownloading {
                    Button(role: .destructive) {
                        store.mediaStore.cancelBatchDownload()
                    } label: {
                        HStack {
                            Label(
                                "正在下载（\(store.mediaStore.batchDoneCount)/\(store.mediaStore.batchTotalCount)）· 点击取消",
                                systemImage: "stop.circle.fill"
                            )
                            Spacer()
                            ProgressView()
                        }
                    }
                    .accessibilityIdentifier("settings-media-cancel-download")
                } else {
                    Button {
                        store.mediaStore.downloadAllOfflineVideos()
                        store.showToast("已开始下载全部示范视频")
                    } label: {
                        Label(
                            store.mediaStore.offlineVideoCount >= store.mediaStore.availableVideoCount
                                ? "全部示范视频已离线"
                                : "一键下载全部示范视频（\(MediaStore.formatBytes(store.mediaStore.totalCatalogVideoBytes))）",
                            systemImage: "arrow.down.circle.fill"
                        )
                    }
                    .disabled(store.mediaStore.offlineVideoCount >= store.mediaStore.availableVideoCount)
                    .accessibilityIdentifier("settings-media-download-all")
                }

                Button {
                    Task {
                        let result = await store.mediaStore.syncFromCloud()
                        switch result {
                        case .success(let summary):
                            if summary.catalogUpdated || summary.manifestUpdated {
                                presentAlert(
                                    title: "动作库已更新",
                                    message: "已同步最新动作库（\(summary.exerciseCount) 个动作，\(summary.videoCount) 支示范视频）。"
                                )
                            } else {
                                store.showToast("动作库已是最新版本")
                            }
                        case .failure(let error):
                            presentAlert(title: "云端同步失败", message: error.localizedDescription)
                        }
                    }
                } label: {
                    HStack {
                        Label("检查云端动作库更新", systemImage: "arrow.triangle.2.circlepath.circle")
                        if store.mediaStore.isSyncingCloud {
                            Spacer()
                            ProgressView()
                        }
                    }
                }
                .disabled(store.mediaStore.isSyncingCloud)
                .accessibilityIdentifier("settings-media-sync-cloud")

                Button {
                    showingMediaPackImporter = true
                } label: {
                    Label("导入本地离线资源包（文件 App）", systemImage: "folder.badge.plus")
                }
                .accessibilityIdentifier("settings-media-import-pack")
                .fileImporter(
                    isPresented: $showingMediaPackImporter,
                    allowedContentTypes: [.folder],
                    allowsMultipleSelection: false
                ) { result in
                    handleMediaPackImport(result)
                }

                if store.mediaStore.tempCacheBytes > 0 {
                    Button {
                        store.mediaStore.clearTempCache()
                        store.showToast("已清理临时视频缓存")
                    } label: {
                        Label("清理临时缓存（不影响已离线视频）", systemImage: "sparkles")
                    }
                }

                if store.mediaStore.offlineVideoCount > 0 || store.mediaStore.offlineVideoBytes > 0 {
                    Button(role: .destructive) {
                        confirmingClearOffline = true
                    } label: {
                        Label("清空全部已离线视频", systemImage: "trash")
                    }
                }
            } header: {
                Text("动作库与离线资源")
            } footer: {
                Text("已离线视频保存在独立目录，不会随 SideStore 更新丢失，也不会被系统随意清理。支持云端私有同步或通过文件 App 导入本地资源包。")
            }

            Section {
                Picker("界面主题", selection: Binding(
                    get: { store.database.preferences.themeMode },
                    set: { mode in store.updatePreferences { $0.themeMode = mode } }
                )) {
                    ForEach(AppThemeMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                .pickerStyle(.segmented)

                Picker("训练排期模式", selection: Binding(
                    get: { store.database.preferences.scheduleMode },
                    set: { mode in store.updatePreferences { $0.scheduleMode = mode } }
                )) {
                    ForEach(ScheduleMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }

                if store.permanentSwapCount > 0 {
                    LabeledContent("已永久替换动作", value: "\(store.permanentSwapCount) 项")
                    Button(role: .destructive) {
                        confirmingResetSwaps = true
                    } label: {
                        Label("恢复全部官方默认动作", systemImage: "arrow.uturn.backward.circle")
                    }
                    .accessibilityIdentifier("settings-reset-swaps")
                }
            } header: {
                Text("外观与排期")
            } footer: {
                Text(store.database.preferences.scheduleMode.subtitle)
            }

            Section {
                Toggle("打勾一组后自动开启组间休息", isOn: Binding(
                    get: { store.database.preferences.autoStartRestTimer },
                    set: { value in store.updatePreferences { $0.autoStartRestTimer = value } }
                ))

                Toggle("示范视频默认静音（不打断音乐）", isOn: Binding(
                    get: { store.database.preferences.videoMutedByDefault },
                    set: { value in store.updatePreferences { $0.videoMutedByDefault = value } }
                ))

                Toggle("训练日每日提醒", isOn: Binding(
                    get: { store.database.preferences.reminderEnabled },
                    set: { value in store.updatePreferences { $0.reminderEnabled = value } }
                ))

                if store.database.preferences.reminderEnabled {
                    DatePicker("提醒时间", selection: reminderTimeBinding, displayedComponents: .hourAndMinute)
                }

                LabeledContent(
                    "灵动岛实时活动",
                    value: store.restTimer.liveActivity.isSupportedAndEnabled ? "已开启" : "需在系统设置开启"
                )

                if !store.restTimer.liveActivity.lastStatusNote.isEmpty {
                    LabeledContent("灵动岛状态", value: store.restTimer.liveActivity.lastStatusNote)
                        .font(.caption)
                }

                Button {
                    store.restTimer.start(
                        seconds: 25,
                        exerciseName: "灵动岛倒计时测试",
                        workoutTitle: AppBrand.name,
                        setProgress: "退回桌面或锁屏查看"
                    )
                    store.showToast("已启动 25 秒计时，退回桌面查看灵动岛")
                } label: {
                    Label("测试 25 秒灵动岛倒计时", systemImage: "timer.circle.fill")
                }
                .accessibilityIdentifier("settings-test-live-activity")
            } header: {
                Text("训练体验")
            } footer: {
                Text("休息结束时会轻震一次。锁屏或切到其他 App 后，声音和振动跟随系统通知设置。")
            }

            Section {
                Button {
                    prepareExport()
                } label: {
                    Label("导出 JSON 数据备份", systemImage: "square.and.arrow.up")
                }
                .accessibilityIdentifier("settings-export-button")

                Button {
                    showingImporter = true
                } label: {
                    Label("导入备份（支持旧版训记一键迁移）", systemImage: "square.and.arrow.down")
                }
                .accessibilityIdentifier("settings-import-button")
                .fileImporter(
                    isPresented: $showingImporter,
                    allowedContentTypes: [.json],
                    allowsMultipleSelection: false
                ) { result in
                    handleImport(result)
                }
            } header: {
                Text("数据备份与迁移")
            } footer: {
                Text("导出文件包含全部训练记录、负重历史与补剂打卡；导入时自动合并去重，不覆盖已有日期记录。支持直接导入旧版「训记」JSON 备份。")
            }

            Section {
                LabeledContent("版本", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—")
                LabeledContent("动作库版本", value: "v\(store.exerciseCatalog.contentVersion) · \(store.exerciseCatalog.activeExercises.count) 个动作")
                LabeledContent("数据存储", value: "训练记录纯本地 · 视频按需离线")
            } header: {
                Text("关于 \(AppBrand.name)")
            }
        }
        .navigationTitle("设置")
        .navigationBarTitleDisplayMode(.inline)
        .fileExporter(
            isPresented: $showingExporter,
            document: exportDocument,
            contentType: .json,
            defaultFilename: "\(AppBrand.name)-Backup-\(store.today.id)"
        ) { result in
            switch result {
            case .success:
                store.showToast("备份文件已导出")
            case .failure(let error):
                presentAlert(title: "导出失败", message: error.localizedDescription)
            }
        }
        .alert(alertTitle, isPresented: $showingAlert) {
            Button("好的", role: .cancel) {}
        } message: {
            Text(alertMessage)
        }
        .alert("清空全部已离线视频？", isPresented: $confirmingClearOffline) {
            Button("取消", role: .cancel) {}
            Button("确认清空", role: .destructive) {
                store.mediaStore.clearAllOfflineVideos()
                store.showToast("已清空全部已离线视频")
            }
        } message: {
            Text("清空后不会影响训练记录与动作要点，需要时可重新从云端下载或导入离线包。")
        }
        .alert("恢复全部官方默认动作？", isPresented: $confirmingResetSwaps) {
            Button("取消", role: .cancel) {}
            Button("确认恢复", role: .destructive) {
                _ = store.resetAllPermanentSwaps()
            }
        } message: {
            Text("将清除 \(store.permanentSwapCount) 项永久替换偏好，恢复官方推荐排期，不影响历史训练记录。")
        }
    }

    private func prepareExport() {
        do {
            let data = try store.exportBackupJSON()
            exportDocument = GymF1reBackupDocument(data: data)
            showingExporter = true
        } catch {
            presentAlert(title: "无法生成备份", message: error.localizedDescription)
        }
    }

    private func handleImport(_ result: Result<[URL], Error>) {
        switch result {
        case .failure(let error):
            presentAlert(title: "无法读取文件", message: error.localizedDescription)
        case .success(let urls):
            guard let url = urls.first else { return }
            let accessed = url.startAccessingSecurityScopedResource()
            defer { if accessed { url.stopAccessingSecurityScopedResource() } }
            do {
                let bytes = try Data(contentsOf: url)
                let summary = try store.importBackupJSON(bytes)
                presentAlert(
                    title: "导入成功（\(summary.sourceLabel)）",
                    message: "新增训练 \(summary.importedWorkouts) 次，跳过重复日期 \(summary.skippedWorkouts) 次，同步补剂记录 \(summary.importedSupplements) 条。"
                )
            } catch {
                presentAlert(title: "导入失败", message: error.localizedDescription)
            }
        }
    }

    private func handleMediaPackImport(_ result: Result<[URL], Error>) {
        switch result {
        case .failure(let error):
            presentAlert(title: "无法打开文件夹", message: error.localizedDescription)
        case .success(let urls):
            guard let folder = urls.first else { return }
            Task {
                let outcome = await store.mediaStore.importOfflinePack(from: folder)
                switch outcome {
                case .success(let summary):
                    presentAlert(
                        title: "离线资源包导入完成",
                        message: "新增离线视频 \(summary.importedVideos) 支，已存在跳过 \(summary.skippedExisting) 支" +
                            (summary.failedFiles > 0 ? "，校验失败 \(summary.failedFiles) 支。" : "。")
                    )
                case .failure(let error):
                    presentAlert(title: "导入失败", message: error.localizedDescription)
                }
            }
        }
    }

    private func presentAlert(title: String, message: String) {
        alertTitle = title
        alertMessage = message
        showingAlert = true
    }
}

private struct GymF1reBackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        self.data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
