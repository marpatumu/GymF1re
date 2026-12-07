import SwiftUI
import UniformTypeIdentifiers

struct SettingsSheet: View {
    @Bindable var store: AppStore
    @Environment(\.dismiss) private var dismiss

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
        NavigationStack {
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
                } header: {
                    Text("训练体验")
                } footer: {
                    Text("休息日会自动跳过训练提醒，并同步暂停补剂打卡。")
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
                    LabeledContent("版本", value: "GymF1re 1.0.0")
                    LabeledContent("离线视频库", value: "\(store.mediaCatalog.assetsByExerciseID.count)/\(ScientificProgram.exercises.count) 支高清示范")
                    LabeledContent("科学周期引擎", value: "RP MAV · Pelland 分数计组")
                    LabeledContent("数据存储", value: "纯本地离线 · 零追踪")
                } header: {
                    Text("关于 GymF1re")
                }
            }
            .navigationTitle("设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                        .fontWeight(.bold)
                        .accessibilityIdentifier("settings-done-button")
                }
            }
            .fileExporter(
                isPresented: $showingExporter,
                document: exportDocument,
                contentType: .json,
                defaultFilename: "GymF1re-Backup-\(store.today.id)"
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
        .accessibilityIdentifier("settings-sheet")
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
