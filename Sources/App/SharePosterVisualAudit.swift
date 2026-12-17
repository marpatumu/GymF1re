import SwiftUI
import UIKit

/// Renders all reference and stress-test 1440×1920 PNG share cards to Documents/ShareAudit
/// when launched with `--share-visual-audit` during UI tests for pixel-level verification.
struct SharePosterVisualAuditView: View {
    @State private var statusText = "RUNNING"
    @State private var isDone = false

    var body: some View {
        VStack(spacing: 16) {
            Text(statusText)
                .font(.headline.monospaced())
                .accessibilityIdentifier(isDone ? "share-visual-audit-done" : "share-visual-audit-running")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black)
        .foregroundStyle(Color.white)
        .task {
            let result = await Task.detached(priority: .userInitiated) {
                Self.exportAllAuditPNGs()
            }.value
            statusText = result
            isDone = true
        }
    }

    private nonisolated static func exportAllAuditPNGs() -> String {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let dir = docs.appendingPathComponent("ShareAudit", isDirectory: true)
        try? FileManager.default.removeItem(at: dir)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        // Exact design-pack reference record (record.json)
        let refRecord = SharePosterRecord(
            title: "练肩日",
            english: "Shoulder Day",
            dateISO: "2026-12-17",
            exercises: [
                SharePosterExercise(name: "单侧绳索侧平举", sets: 4, muscle: .shoulders),
                SharePosterExercise(name: "龙门架 Y 字侧平举", sets: 4, muscle: .shoulders),
                SharePosterExercise(name: "站姿绳索面拉", sets: 4, muscle: .shoulders),
                SharePosterExercise(name: "仰卧蹬车", sets: 4, muscle: .abs),
            ],
            showDetails: true
        )
        let refDuskSummary = SharePosterRecord(
            title: refRecord.title,
            english: refRecord.english,
            dateISO: refRecord.dateISO,
            exercises: refRecord.exercises,
            showDetails: false
        )

        // Real 5-exercise Chest A (tests WOFF fallback glyphs + 5 rows)
        let chest5 = SharePosterRecord(
            title: "练胸日",
            dateISO: "2026-12-17",
            exercises: [
                SharePosterExercise(name: "杠铃平板卧推", sets: 4, muscle: .chest),
                SharePosterExercise(name: "上斜哑铃卧推", sets: 4, muscle: .chest),
                SharePosterExercise(name: "蝴蝶机夹胸", sets: 3, muscle: .chest),
                SharePosterExercise(name: "过顶绳索臂屈伸", sets: 4, muscle: .triceps),
                SharePosterExercise(name: "跪姿绳索卷腹", sets: 3, muscle: .abs),
            ]
        )

        // Real 5-exercise Back A (tests WOFF fallback glyphs + pull-ups)
        let back5 = SharePosterRecord(
            title: "练背日",
            dateISO: "2026-12-17",
            exercises: [
                SharePosterExercise(name: "宽距正握引体向上", sets: 4, muscle: .back),
                SharePosterExercise(name: "T 杆胸托划船", sets: 4, muscle: .back),
                SharePosterExercise(name: "直臂绳索下压", sets: 3, muscle: .back),
                SharePosterExercise(name: "上斜哑铃弯举", sets: 4, muscle: .biceps),
                SharePosterExercise(name: "仰卧举腿", sets: 3, muscle: .abs),
            ]
        )

        let arms4 = SharePosterRecord(
            title: "练臂日",
            dateISO: "2026-12-17",
            exercises: [
                SharePosterExercise(name: "牧师凳弯举", sets: 4, muscle: .biceps),
                SharePosterExercise(name: "单臂身后绳索弯举", sets: 3, muscle: .biceps),
                SharePosterExercise(name: "坐姿单只哑铃过顶臂屈伸", sets: 4, muscle: .triceps),
                SharePosterExercise(name: "直杆绳索下压", sets: 4, muscle: .triceps),
            ]
        )

        let multiCombo = SharePosterRecord(
            title: "上肢综合",
            dateISO: "2026-12-17",
            exercises: [
                SharePosterExercise(name: "双杠臂屈伸（前倾练胸）", sets: 5, muscle: .chest),
                SharePosterExercise(name: "宽距正握引体向上", sets: 5, muscle: .back),
                SharePosterExercise(name: "坐姿哑铃推肩", sets: 4, muscle: .shoulders),
                SharePosterExercise(name: "曲杆杠铃弯举", sets: 3, muscle: .biceps),
            ]
        )

        // Stress test: 6, 7, 8 exercises + extra-long names + high set counts (up to 12 sets)
        let stress8 = SharePosterRecord(
            title: "练胸日",
            dateISO: "2026-12-17",
            exercises: [
                SharePosterExercise(name: "杠铃平板卧推", sets: 5, muscle: .chest),
                SharePosterExercise(name: "双杠臂屈伸（前倾练胸）", sets: 4, muscle: .chest),
                SharePosterExercise(name: "器械坐姿上斜推胸", sets: 4, muscle: .chest),
                SharePosterExercise(name: "蝴蝶机夹胸", sets: 3, muscle: .chest),
                SharePosterExercise(name: "坐姿单只哑铃过顶臂屈伸", sets: 6, muscle: .triceps),
                SharePosterExercise(name: "单臂绳索肩伸位臂屈伸", sets: 10, muscle: .triceps),
                SharePosterExercise(name: "窄距杠铃卧推", sets: 12, muscle: .triceps),
                SharePosterExercise(name: "跪姿绳索卷腹", sets: 4, muscle: .abs),
            ]
        )

        let stress6 = SharePosterRecord(
            title: "练背日",
            dateISO: "2026-12-17",
            exercises: Array(back5.exercises + [
                SharePosterExercise(name: "窄距对握坐姿绳索划船", sets: 8, muscle: .back),
            ])
        )

        let stress7 = SharePosterRecord(
            title: "练肩日",
            dateISO: "2026-12-17",
            exercises: [
                SharePosterExercise(name: "坐姿哑铃推肩", sets: 4, muscle: .shoulders),
                SharePosterExercise(name: "单侧绳索侧平举", sets: 5, muscle: .shoulders),
                SharePosterExercise(name: "龙门架 Y 字侧平举", sets: 4, muscle: .shoulders),
                SharePosterExercise(name: "蝴蝶机反向飞鸟", sets: 4, muscle: .shoulders),
                SharePosterExercise(name: "站姿绳索面拉", sets: 4, muscle: .shoulders),
                SharePosterExercise(name: "悬垂举腿", sets: 3, muscle: .abs),
                SharePosterExercise(name: "仰卧蹬车", sets: 3, muscle: .abs),
            ]
        )

        let jobs: [(String, SharePosterStyle, SharePosterRecord)] = [
            ("01-titan", .titan, refRecord),
            ("02-noir", .noir, refRecord),
            ("03-club", .club, refRecord),
            ("04-summit", .summit, refRecord),
            ("05-atlas", .atlas, refRecord),
            ("06-dusk", .dusk, refRecord),
            ("06-dusk-summary", .dusk, refDuskSummary),
            ("atlas-chest", .atlas, chest5),
            ("atlas-back", .atlas, back5),
            ("atlas-arms", .atlas, arms4),
            ("atlas-multi", .atlas, multiCombo),
            ("stress-5ex-titan", .titan, chest5),
            ("stress-6ex-noir", .noir, stress6),
            ("stress-6ex-club", .club, stress6),
            ("stress-7ex-summit", .summit, stress7),
            ("stress-8ex-atlas", .atlas, stress8),
            ("stress-5ex-dusk-chest", .dusk, chest5),
            ("stress-5ex-dusk-back", .dusk, back5),
        ]

        var okCount = 0
        for (name, style, rec) in jobs {
            guard let output = SharePosterRenderer.renderPNGData(style: style, record: rec, width: 1440),
                  let cg = output.image.cgImage,
                  cg.width == 1440,
                  cg.height == 1920 else {
                return "FAIL:\(name)"
            }
            let outURL = dir.appendingPathComponent("\(name).png")
            do {
                try output.pngData.write(to: outURL, options: .atomic)
                okCount += 1
            } catch {
                return "WRITE_FAIL:\(name)"
            }
        }
        return "\(okCount)/\(jobs.count) OK"
    }
}
