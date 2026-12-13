import SwiftUI
import UniformTypeIdentifiers

struct SettingsSheet: View {
    @Bindable var store: AppStore

    @State private var showingExporter = false
    @State private var showingImporter = false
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
                } header: {
                    Text("数据备份与迁移")
                } footer: {
                    Text("导出文件包含全部训练记录、负重历史与补剂打卡；导入时自动合并去重，不覆盖已有日期记录。支持直接导入旧版「训记」JSON 备份。")
                }

                Section {
                    LabeledContent("版本", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—")
                    LabeledContent("离线视频库", value: "\(store.mediaCatalog.assetsByExerciseID.count)/\(ScientificProgram.exercises.count) 支高清示范")
                    LabeledContent("数据存储", value: "纯本地离线 · 零追踪")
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
        .fileImporter(
            isPresented: $showingImporter,
            allowedContentTypes: [.json],
            allowsMultipleSelection: false
        ) { result in
            handleImport(result)
        }
        .alert(alertTitle, isPresented: $showingAlert) {
            Button("好的", role: .cancel) {}
        } message: {
            Text(alertMessage)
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
