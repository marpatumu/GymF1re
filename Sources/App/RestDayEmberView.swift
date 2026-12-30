import SwiftUI
import UIKit

// MARK: - D-Edition "余燃" Rest Day View (Pixel-Faithful Native SwiftUI Implementation)

struct RestDayEmberView: View {
    let day: Day
    let isTemporaryRest: Bool
    @Bindable var store: AppStore
    let onOpenNextWorkout: (DayPlan) -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var scrollMetrics = RestScrollMetrics(offsetY: 0, topInset: 158, width: 440)

    private static let bgColor = Color(red: 9/255, green: 9/255, blue: 10/255)
    private static let inkWhite = Color(red: 250/255, green: 250/255, blue: 248/255)
    private static let weekdayInk = Color(red: 227/255, green: 227/255, blue: 229/255)
    private static let detailInk = Color(red: 196/255, green: 196/255, blue: 199/255)
    private static let restoreInk = Color(red: 243/255, green: 243/255, blue: 242/255)
    private static let restoreFill = Color(red: 251/255, green: 250/255, blue: 249/255)
    private static let slashEmber = Color(red: 255/255, green: 87/255, blue: 34/255)

    private var nextWorkoutPlan: DayPlan? {
        store.scheduleEngine.upcomingSchedule(from: day.adding(1), days: 7)
            .first { $0.state == .upcoming && $0.template != nil }
    }

    private var explanationText: String {
        if isTemporaryRest {
            let rolling = store.database.preferences.scheduleMode == .rollingThreeOnOneOff
            return rolling ? "训练顺延一天，连练记录保留" : "之后按原计划训练，连练记录保留"
        }
        return "本轮训练已完成，今日休整恢复，补剂同休"
    }

    var body: some View {
        let width = max(320, scrollMetrics.width)
        let scale = width / 440.0
        let topInset = scrollMetrics.topInset
        let posterHeight = 600.0 * scale
        let compactActionLayout = dynamicTypeSize.isAccessibilitySize || width < 360
        let dateY = max(6.0 * scale, 170.0 * scale - topInset)
        let statusStartY = max(dateY + 260.0 * scale, 548.0 * scale - topInset)

        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                // Upper poster zone: overlays only the dynamic date + weekday at exact design y=170pt
                ZStack(alignment: .topLeading) {
                    Color.clear
                        .frame(width: width, height: statusStartY)

                    HStack(alignment: .bottom, spacing: 8.0 * scale) {
                        RestVectorDateView(
                            text: day.short,
                            capHeight: 25.0 * scale,
                            horizontalScale: 1.08,
                            skewDegrees: -9.0,
                            ink: Self.inkWhite,
                            separator: Self.slashEmber
                        )
                        Text(day.weekdayTitle)
                            .font(.system(size: 14.5 * scale, weight: .bold))
                            .tracking(0.7 * scale)
                            .foregroundStyle(Self.weekdayInk)
                            .modifier(RestSkewXModifier(degrees: -8.0, anchorHeight: 16.0 * scale))
                            .padding(.bottom, 1.0 * scale)
                    }
                    .padding(.leading, 26.0 * scale)
                    .padding(.top, dateY)
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("\(day.short) \(day.weekdayTitle)")
                }

                // Status title ("今天休息 //") + independent restore button (temp rest only)
                if compactActionLayout {
                    RestTodayTitleVector(scale: scale)
                        .padding(.leading, 23.0 * scale)

                    Text(explanationText)
                        .font(.system(size: 16.0 * scale, weight: .regular))
                        .tracking(0.35 * scale)
                        .foregroundStyle(Self.detailInk)
                        .padding(.leading, 25.0 * scale)
                        .padding(.trailing, 24.0 * scale)
                        .padding(.top, 18.0 * scale)

                    if isTemporaryRest {
                        restoreTodayButton(scale: scale, fullWidth: true)
                            .padding(.horizontal, 22.0 * scale)
                            .padding(.top, 16.0 * scale)
                    }
                } else {
                    HStack(alignment: .center, spacing: 12.0 * scale) {
                        RestTodayTitleVector(scale: scale)
                            .padding(.top, 2.0 * scale)
                        Spacer(minLength: 8.0 * scale)
                        if isTemporaryRest {
                            restoreTodayButton(scale: scale, fullWidth: false)
                        }
                    }
                    .padding(.leading, 23.0 * scale)
                    .padding(.trailing, 24.0 * scale)

                    Text(explanationText)
                        .font(.system(size: 16.0 * scale, weight: .regular))
                        .tracking(0.35 * scale)
                        .foregroundStyle(Self.detailInk)
                        .padding(.leading, 25.0 * scale)
                        .padding(.trailing, 24.0 * scale)
                        .padding(.top, 22.0 * scale)
                }

                // Bottom orange next-workout schedule card (y=680, w=396, h=120, rx=22 in 440pt canvas)
                if let next = nextWorkoutPlan {
                    RestNextWorkoutCard(
                        today: day,
                        nextPlan: next,
                        scale: scale
                    ) {
                        onOpenNextWorkout(next)
                    }
                    .padding(.horizontal, 22.0 * scale)
                    .padding(.top, compactActionLayout ? 24.0 * scale : 44.0 * scale)
                }

                Color.clear
                    .frame(height: 36.0 * scale)
            }
            .frame(width: width, alignment: .topLeading)
        }
        .onScrollGeometryChange(for: RestScrollMetrics.self) { geo in
            RestScrollMetrics(
                offsetY: geo.contentOffset.y + geo.contentInsets.top,
                topInset: geo.contentInsets.top > 0 ? geo.contentInsets.top : 158,
                width: geo.containerSize.width > 0 ? geo.containerSize.width : 440
            )
        } action: { _, newMetrics in
            if scrollMetrics != newMetrics {
                scrollMetrics = newMetrics
            }
        }
        .background(alignment: .top) {
            ZStack(alignment: .top) {
                Self.bgColor
                RestDayPosterLayer(width: width, height: posterHeight)
                    .offset(y: -scrollMetrics.offsetY)
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)
        }
        .environment(\.colorScheme, .dark)
    }

    private func restoreTodayButton(scale: CGFloat, fullWidth: Bool) -> some View {
        Button {
            withAnimation(.smooth(duration: 0.28)) {
                store.setTemporaryRest(false, on: day)
            }
        } label: {
            HStack(spacing: 8.0 * scale) {
                RestRestoreArrowGlyph(scale: scale)
                Text("恢复今日训练")
                    .font(.system(size: 14.0 * scale, weight: .regular))
                    .tracking(0.1 * scale)
                    .foregroundStyle(Self.restoreInk)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            .padding(.horizontal, 16.0 * scale)
            .frame(
                minWidth: fullWidth ? nil : 148.0 * scale,
                maxWidth: fullWidth ? .infinity : nil,
                minHeight: max(44.0, 45.0 * scale)
            )
            .background(
                Capsule()
                    .fill(Self.restoreFill.opacity(0.06))
            )
            .overlay(
                Capsule()
                    .strokeBorder(Self.restoreFill.opacity(0.22), lineWidth: 0.85)
                    .allowsHitTesting(false)
            )
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("恢复今日训练")
        .accessibilityHint("撤销本次临时休息，恢复今天的训练计划")
        .accessibilityIdentifier("undo-temporary-rest")
    }
}

private struct RestScrollMetrics: Equatable {
    let offsetY: CGFloat
    let topInset: CGFloat
    let width: CGFloat
}

// MARK: - Full-Bleed Poster Backdrop (Verbatim @3x Asset + Seamless Fade)

private struct RestDayPosterLayer: View {
    let width: CGFloat
    let height: CGFloat

    private static let cachedPoster: UIImage? = {
        guard let url = Bundle.main.url(forResource: "rest_day_poster", withExtension: "png") else {
            return nil
        }
        return UIImage(contentsOfFile: url.path)
    }()

    var body: some View {
        ZStack(alignment: .bottom) {
            if let poster = Self.cachedPoster {
                Image(uiImage: poster)
                    .resizable()
                    .scaledToFill()
                    .frame(width: width, height: height, alignment: .top)
                    .clipped()
            } else {
                Color(red: 9/255, green: 9/255, blue: 10/255)
                    .frame(width: width, height: height)
            }

            // Micro-feather seam guard to #09090A at poster bottom edge across non-440pt widths
            LinearGradient(
                colors: [
                    Color(red: 9/255, green: 9/255, blue: 10/255).opacity(0),
                    Color(red: 9/255, green: 9/255, blue: 10/255)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 18)
        }
        .frame(width: width, height: height, alignment: .top)
        .accessibilityHidden(true)
    }
}

// MARK: - Bottom Orange Next-Workout Card (05_计划卡背景 + 06_练胸日示例 + 07_跳转箭头)

private struct RestNextWorkoutCard: View {
    let today: Day
    let nextPlan: DayPlan
    let scale: CGFloat
    let onTap: () -> Void

    private static let cardDateInk = Color(red: 50/255, green: 17/255, blue: 5/255)
    private static let cardTitleInk = Color(red: 18/255, green: 13/255, blue: 11/255)
    private static let circleFill = Color(red: 16/255, green: 15/255, blue: 14/255)
    private static let arrowStroke = Color(red: 255/255, green: 249/255, blue: 244/255)

    private var relativePrefix: String? {
        if nextPlan.day == today.adding(1) { return "明天" }
        if nextPlan.day == today.adding(2) { return "后天" }
        return nil
    }

    private var accessibilityTitle: String {
        if let prefix = relativePrefix {
            return "\(prefix) · \(nextPlan.displayTitle)，\(nextPlan.day.short) \(nextPlan.day.weekdayTitle)"
        }
        return "\(nextPlan.day.short) \(nextPlan.day.weekdayTitle) · \(nextPlan.displayTitle)"
    }

    var body: some View {
        let radius = 22.0 * scale

        Button(action: onTap) {
            HStack(alignment: .center, spacing: 12.0 * scale) {
                VStack(alignment: .leading, spacing: 16.0 * scale) {
                    // Top date row: "明天 12/25 周五"
                    HStack(alignment: .bottom, spacing: 0) {
                        if let prefix = relativePrefix {
                            Text(prefix)
                                .font(.system(size: 15.0 * scale, weight: .bold))
                                .tracking(0.35 * scale)
                                .foregroundStyle(Self.cardDateInk)
                                .padding(.trailing, 9.0 * scale)
                        }

                        RestVectorDateView(
                            text: nextPlan.day.short,
                            capHeight: 14.0 * scale,
                            horizontalScale: 1.06,
                            skewDegrees: -7.0,
                            ink: Self.cardDateInk,
                            separator: Self.cardDateInk
                        )
                        .padding(.bottom, 1.5 * scale)
                        .padding(.trailing, 7.0 * scale)

                        Text(nextPlan.day.weekdayTitle)
                            .font(.system(size: 14.0 * scale, weight: .bold))
                            .tracking(0.25 * scale)
                            .foregroundStyle(Self.cardDateInk)
                    }

                    // Bottom training name: exact vector for "练胸日", -10° heavy italic for all others
                    if nextPlan.displayTitle == "练胸日" {
                        RestChestDayTitleVector(scale: scale)
                            .padding(.leading, -3.0 * scale)
                    } else {
                        Text(nextPlan.displayTitle)
                            .font(.system(size: 33.0 * scale, weight: .black))
                            .foregroundStyle(Self.cardTitleInk)
                            .lineLimit(2)
                            .minimumScaleFactor(0.75)
                            .fixedSize(horizontal: false, vertical: true)
                            .modifier(RestSkewXModifier(degrees: -10.0, anchorHeight: 34.0 * scale))
                    }
                }
                .padding(.leading, 23.0 * scale)
                .padding(.vertical, 22.0 * scale)

                Spacer(minLength: 8.0 * scale)

                // Circular jump arrow (07_跳转箭头.svg: d=51pt, right inset 24pt)
                ZStack {
                    Circle()
                        .fill(Self.circleFill)
                        .frame(width: 51.0 * scale, height: 51.0 * scale)
                    RestJumpArrowGlyph(scale: scale)
                }
                .padding(.trailing, 24.0 * scale)
            }
            .frame(maxWidth: .infinity, minHeight: 120.0 * scale, alignment: .leading)
            .background {
                RestScheduleCardBackground(cornerRadius: radius)
            }
            .contentShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(accessibilityTitle)
        .accessibilityHint("点击查看下次训练的动作明细")
        .accessibilityIdentifier("rest-next-workout")
    }
}

struct RestScheduleCardBackground: View {
    let cornerRadius: CGFloat

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        ZStack {
            shape.fill(
                LinearGradient(
                    stops: [
                        .init(color: Color(red: 255/255, green: 120/255, blue: 53/255), location: 0.0),
                        .init(color: Color(red: 255/255, green: 92/255, blue: 34/255), location: 0.5),
                        .init(color: Color(red: 255/255, green: 77/255, blue: 23/255), location: 1.0)
                    ],
                    startPoint: UnitPoint(x: 0.0, y: 0.15),
                    endPoint: UnitPoint(x: 1.0, y: 0.52)
                )
            )

            // 17 diagonal speed stripes from 05_计划卡背景.svg
            Canvas { context, size in
                let sx = size.width / 396.0
                let sy = size.height / 120.0
                let stripeColor = Color(red: 115/255, green: 27/255, blue: 0/255)
                for i in 0..<17 {
                    let idx = CGFloat(i)
                    let x0 = (186.0 + idx * 7.85) * sx
                    let y0 = 124.0 * sy
                    let x1 = x0 + 61.0 * sx
                    let y1 = -4.0 * sy
                    let strokeWidth = (0.8 + idx * 0.286) * sx
                    let opacity = 0.116 + Double(i) * 0.0105
                    var path = Path()
                    path.move(to: CGPoint(x: x0, y: y0))
                    path.addLine(to: CGPoint(x: x1, y: y1))
                    context.stroke(
                        path,
                        with: .color(stripeColor.opacity(opacity)),
                        style: StrokeStyle(lineWidth: strokeWidth, lineCap: .round, lineJoin: .round)
                    )
                }
            }
            .clipShape(shape)
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Upcoming Workout Preview Sheet (Opened on Tapping Bottom Orange Card)

struct UpcomingWorkoutPreviewSheet: View {
    let plan: DayPlan
    let today: Day
    let isTemporaryRest: Bool
    @Bindable var store: AppStore

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @State private var selectedExercise: ExerciseDefinition? = nil

    private var dayHeadline: String {
        if plan.day == today.adding(1) { return "明天 · \(plan.day.short) \(plan.day.weekdayTitle)" }
        if plan.day == today.adding(2) { return "后天 · \(plan.day.short) \(plan.day.weekdayTitle)" }
        return "\(plan.day.short) · \(plan.day.weekdayTitle)"
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if let template = plan.template {
                        heroSummaryCard(template)
                        exercisePreviewSection(template)
                    } else {
                        ContentUnavailableView(
                            "暂无排期动作",
                            systemImage: "calendar",
                            description: Text("请前往计划页查看后续训练安排。")
                        )
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 10)
                .padding(.bottom, 32)
            }
            .background { AtmosphericBackdrop() }
            .navigationTitle("下次训练预告")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                        .accessibilityIdentifier("upcoming-preview-close")
                }
            }
            .sheet(item: $selectedExercise) { def in
                ExerciseDetailSheet(exercise: def, store: store)
            }
        }
    }

    private func heroSummaryCard(_ template: WorkoutTemplate) -> some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)

        return VStack(alignment: .leading, spacing: 14) {
            Text(dayHeadline)
                .font(.caption.monospaced().weight(.bold))
                .foregroundStyle(.secondary)

            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(template.title)
                        .font(.system(size: 30, weight: .black))
                        .foregroundStyle(EmberTheme.primaryInk(scheme))
                    EmberDoubleSlashGlyph(height: 22, color: EmberTheme.emberSlash(scheme))
                }
                Text("\(template.exercises.count) 个动作 · \(template.totalSets) 组 · 约 \(template.estimatedMinutes) 分钟")
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .foregroundStyle(EmberTheme.accentInk(scheme))
            }

            if isTemporaryRest {
                Button {
                    dismiss()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                        store.setTemporaryRest(false, on: today)
                    }
                } label: {
                    Label("撤销休息，今天开练", systemImage: "arrow.uturn.backward")
                        .font(.subheadline.weight(.bold))
                        .frame(maxWidth: .infinity, minHeight: 42)
                }
                .gymGlassButton(prominent: false)
            } else {
                Button {
                    dismiss()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                        store.startWorkout(template: template)
                    }
                } label: {
                    Label("精力充沛，提前开练", systemImage: "flame.fill")
                        .font(.subheadline.weight(.bold))
                        .frame(maxWidth: .infinity, minHeight: 42)
                }
                .gymGlassButton(prominent: true)
                .tint(EmberTheme.ember)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(EmberTheme.card(scheme), in: shape)
        .overlay(
            shape.strokeBorder(EmberTheme.hairline(scheme), lineWidth: 0.85)
                .allowsHitTesting(false)
        )
    }

    private func exercisePreviewSection(_ template: WorkoutTemplate) -> some View {
        let exerciseIDs = template.exercises.map(\.exerciseID)
        let status = store.mediaStore.offlineCount(for: exerciseIDs)

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("计划动作（\(template.exercises.count)）")
                    .font(.title3.weight(.heavy))
                Spacer()
                if status.total > 0 && status.ready >= status.total {
                    Label("离线就绪", systemImage: "checkmark.seal.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color(red: 52/255, green: 211/255, blue: 153/255))
                } else {
                    Text("点击查看详情与示范")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            ForEach(template.exercises) { planned in
                if let def = store.exercise(planned.exerciseID) {
                    let advice = OverloadAdvisor.suggest(
                        for: planned,
                        before: plan.day,
                        in: store.database.workouts,
                        catalog: store.exerciseCatalog,
                        isDeload: template.phaseIndex == 3
                    )
                    let accent = EmberTheme.muscleColor(def.muscle, scheme: scheme)

                    Button {
                        selectedExercise = def
                    } label: {
                        HStack(spacing: 12) {
                            OfflinePosterView(
                                exerciseID: def.id,
                                mediaStore: store.mediaStore,
                                width: 68,
                                height: 50,
                                cornerRadius: 12
                            )

                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 6) {
                                    Text(def.name)
                                        .font(.subheadline.weight(.bold))
                                        .foregroundStyle(Color.primary)
                                        .lineLimit(1)
                                    EmberBadge(text: def.muscle.title, foreground: accent, background: accent.opacity(0.14))
                                }
                                HStack(spacing: 8) {
                                    Text("\(planned.sets) 组 × \(planned.reps) \(def.targetUnitLabel)")
                                        .font(.caption.weight(.bold).monospacedDigit())
                                        .foregroundStyle(Color.primary)
                                    Text("休 \(WeightFormatter.restLabel(planned.restSeconds))")
                                        .font(.caption.monospacedDigit())
                                        .foregroundStyle(.secondary)
                                }
                                if let advice {
                                    Text(advice.badgeText)
                                        .font(.caption2.weight(.semibold))
                                        .foregroundStyle(advice.isUpgrade ? EmberTheme.accentInk(scheme) : Color.secondary)
                                }
                            }
                            Spacer(minLength: 4)
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.secondary)
                        }
                        .surfaceCard(padding: 12, radius: 20)
                    }
                    .buttonStyle(.plain)
                    .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                }
            }
        }
    }
}

// MARK: - Vector Glyphs (Exact Paths from 设计包 date-glyphs.json & 组件/*.svg)

struct RestSkewXModifier: ViewModifier {
    let degrees: Double
    let anchorHeight: CGFloat

    func body(content: Content) -> some View {
        let radians = degrees * .pi / 180.0
        let shear = CGFloat(tan(radians))
        let tx = anchorHeight * abs(shear)
        content.transformEffect(CGAffineTransform(a: 1, b: 0, c: shear, d: 1, tx: tx, ty: 0))
    }
}

struct EmberDoubleSlashGlyph: View {
    let height: CGFloat
    let color: Color

    var body: some View {
        Canvas { context, size in
            let w = size.width
            let h = size.height
            let slant = w * 0.36
            let barW = w * 0.24
            var p = Path()
            // First slash
            p.move(to: CGPoint(x: slant, y: 0))
            p.addLine(to: CGPoint(x: slant + barW, y: 0))
            p.addLine(to: CGPoint(x: barW, y: h))
            p.addLine(to: CGPoint(x: 0, y: h))
            p.closeSubpath()
            // Second slash
            let offset = w * 0.40
            p.move(to: CGPoint(x: offset + slant, y: 0))
            p.addLine(to: CGPoint(x: offset + slant + barW, y: 0))
            p.addLine(to: CGPoint(x: offset + barW, y: h))
            p.addLine(to: CGPoint(x: offset, y: h))
            p.closeSubpath()
            context.fill(p, with: .color(color))
        }
        .frame(width: height * 1.15, height: height)
        .accessibilityHidden(true)
    }
}

struct RestVectorDateView: View {
    let text: String
    let capHeight: CGFloat
    let horizontalScale: CGFloat
    let skewDegrees: Double
    let ink: Color
    let separator: Color

    private var glyphItems: [(char: Character, advance: CGFloat, path: Path)] {
        text.compactMap { ch in
            guard let spec = RestVectorAssets.dateGlyphs[ch] else { return nil }
            return (ch, spec.advance, spec.path)
        }
    }

    private var totalWidth: CGFloat {
        let scaleX = (capHeight / 100.0) * horizontalScale
        let skewOffset = capHeight * CGFloat(tan(abs(skewDegrees) * .pi / 180.0))
        guard !glyphItems.isEmpty else { return 0 }
        let sumAdvance = glyphItems.dropLast().reduce(CGFloat(0)) { $0 + $1.advance }
        let lastAdvance = glyphItems.last?.advance ?? 0
        // Trim trailing right-sidebearing slightly for tight optical kerning with weekday text
        let effectiveAdvance = sumAdvance + max(0, lastAdvance - 8.0)
        return skewOffset + effectiveAdvance * scaleX
    }

    var body: some View {
        let scaleY = capHeight / 100.0
        let scaleX = scaleY * horizontalScale
        let shear = CGFloat(tan(skewDegrees * .pi / 180.0))
        let skewOffset = capHeight * abs(shear)
        let items = glyphItems

        Canvas { context, _ in
            var cursorX: CGFloat = 0
            for item in items {
                // Exact SVG order: translate(skewOffset, 0) * skewX(deg) * scale(scaleX, scaleY) * translate(cursorX, 0)
                let tGlyph = CGAffineTransform(translationX: cursorX, y: 0)
                let tScale = CGAffineTransform(scaleX: scaleX, y: scaleY)
                let tSkew = CGAffineTransform(a: 1, b: 0, c: shear, d: 1, tx: skewOffset, ty: 0)
                let full = tGlyph.concatenating(tScale).concatenating(tSkew)
                let transformed = item.path.applying(full)
                let color = (item.char == "/" || item.char == ".") ? separator : ink
                context.fill(transformed, with: .color(color), style: FillStyle(eoFill: true))
                cursorX += item.advance
            }
        }
        .frame(width: totalWidth, height: capHeight)
        .accessibilityHidden(true)
    }
}

private struct RestTodayTitleVector: View {
    let scale: CGFloat

    var body: some View {
        Canvas { context, size in
            let sx = size.width / 208.0
            let sy = size.height / 42.0
            let shear = CGFloat(tan(-10.0 * .pi / 180.0))
            let baseTransform = CGAffineTransform(scaleX: 0.4018, y: 0.41)
                .concatenating(CGAffineTransform(a: 1, b: 0, c: shear, d: 1, tx: 7.229406209047064, ty: 0))
                .concatenating(CGAffineTransform(scaleX: sx, y: sy))

            let ink = Color(red: 250/255, green: 250/255, blue: 248/255)
            for item in RestVectorAssets.todayTitleGlyphs {
                let t = CGAffineTransform(translationX: item.x, y: 0).concatenating(baseTransform)
                context.fill(item.path.applying(t), with: .color(ink), style: FillStyle(eoFill: true))
            }

            let slashes = RestVectorAssets.todaySlashes.applying(CGAffineTransform(scaleX: sx, y: sy))
            context.fill(slashes, with: .color(Color(red: 255/255, green: 87/255, blue: 34/255)))
        }
        .frame(width: 208.0 * scale, height: 42.0 * scale)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("今天休息")
        .accessibilityAddTraits(.isHeader)
    }
}

private struct RestChestDayTitleVector: View {
    let scale: CGFloat

    var body: some View {
        Canvas { context, size in
            let sx = size.width / 115.0
            let sy = size.height / 35.0
            let shear = CGFloat(tan(-10.0 * .pi / 180.0))
            let baseTransform = CGAffineTransform(scaleX: 0.3468, y: 0.34)
                .concatenating(CGAffineTransform(a: 1, b: 0, c: shear, d: 1, tx: 5.995117344087809, ty: 0))
                .concatenating(CGAffineTransform(scaleX: sx, y: sy))

            let ink = Color(red: 18/255, green: 13/255, blue: 11/255)
            for item in RestVectorAssets.chestDayGlyphs {
                let t = CGAffineTransform(translationX: item.x, y: 0).concatenating(baseTransform)
                context.fill(item.path.applying(t), with: .color(ink), style: FillStyle(eoFill: true))
            }
        }
        .frame(width: 115.0 * scale, height: 35.0 * scale)
        .accessibilityHidden(true)
    }
}

private struct RestRestoreArrowGlyph: View {
    let scale: CGFloat

    var body: some View {
        Canvas { context, size in
            let s = size.width / 24.0
            let path = RestVectorAssets.restoreArrow.applying(CGAffineTransform(scaleX: s, y: s))
            context.stroke(
                path,
                with: .color(Color(red: 243/255, green: 243/255, blue: 242/255)),
                style: StrokeStyle(lineWidth: 2.2 * s, lineCap: .round, lineJoin: .round)
            )
        }
        .frame(width: 18.0 * scale, height: 18.0 * scale)
        .accessibilityHidden(true)
    }
}

struct RestJumpArrowGlyph: View {
    let scale: CGFloat

    var body: some View {
        Canvas { context, size in
            let s = size.width / 24.0
            let path = RestVectorAssets.jumpArrow.applying(CGAffineTransform(scaleX: s, y: s))
            context.stroke(
                path,
                with: .color(Color(red: 255/255, green: 249/255, blue: 244/255)),
                style: StrokeStyle(lineWidth: 2.0 * s, lineCap: .round, lineJoin: .round)
            )
        }
        .frame(width: 24.0 * scale, height: 24.0 * scale)
        .accessibilityHidden(true)
    }
}

// MARK: - Verbatim Parsed SVG Vector Assets & Minimal SVG Path Parser

private enum RestVectorAssets {
    struct DateGlyphSpec {
        let advance: CGFloat
        let path: Path
    }

    struct PositionedGlyph {
        let x: CGFloat
        let path: Path
    }

    static let dateGlyphs: [Character: DateGlyphSpec] = [
        "0": DateGlyphSpec(advance: 61, path: parseSVGPath("M0 24Q0 -1 24 -1Q48 -1 48 24V76Q48 101 24 101Q0 101 0 76ZM16 23V77Q16 87 24 87Q32 87 32 77V23Q32 13 24 13Q16 13 16 23Z")),
        "1": DateGlyphSpec(advance: 43, path: parseSVGPath("M-1 14L17 0H29V100H13V23L-1 32Z")),
        "2": DateGlyphSpec(advance: 61, path: parseSVGPath("M0 34V23Q0 -1 24 -1Q48 -1 48 23Q48 39 37 54L17 85H47V100H0V87Q0 79 7 69L24 45Q32 34 32 23Q32 13 24 13Q16 13 16 23V34Z")),
        "3": DateGlyphSpec(advance: 61, path: parseSVGPath("M0 32V22Q0 -1 24 -1Q48 -1 48 22V32Q48 44 40 50Q48 54 48 67V78Q48 101 24 101Q0 101 0 78V68H16V78Q16 87 24 87Q32 87 32 78V67Q32 57 22 57H16V43H22Q32 43 32 33V22Q32 13 24 13Q16 13 16 22V32Z")),
        "4": DateGlyphSpec(advance: 61, path: parseSVGPath("M-1 64L24 0H44V64H51V77H44V100H28V77H-1ZM13 64H28V24Z")),
        "5": DateGlyphSpec(advance: 61, path: parseSVGPath("M4 0H47V15H18L17 39Q21 34 31 34Q48 34 48 56V78Q48 101 24 101Q0 101 0 78V68H16V78Q16 87 24 87Q32 87 32 78V57Q32 48 24 48Q16 48 16 57H1Z")),
        "6": DateGlyphSpec(advance: 61, path: parseSVGPath("M0 24Q0 -1 24 -1Q48 -1 48 23V28H32V23Q32 13 24 13Q16 13 16 23V42Q20 37 29 37Q48 37 48 58V78Q48 101 24 101Q0 101 0 78ZM16 59V78Q16 87 24 87Q32 87 32 78V59Q32 50 24 50Q16 50 16 59Z")),
        "7": DateGlyphSpec(advance: 61, path: parseSVGPath("M0 0H48V14L20 100H3L31 15H0Z")),
        "8": DateGlyphSpec(advance: 61, path: parseSVGPath("M0 24Q0 -1 24 -1Q48 -1 48 24V32Q48 45 40 49Q48 54 48 67V77Q48 101 24 101Q0 101 0 77V67Q0 54 8 49Q0 45 0 32ZM16 23V34Q16 43 24 43Q32 43 32 34V23Q32 13 24 13Q16 13 16 23ZM16 65V77Q16 87 24 87Q32 87 32 77V65Q32 56 24 56Q16 56 16 65Z")),
        "9": DateGlyphSpec(advance: 61, path: parseSVGPath("M48 76Q48 101 24 101Q0 101 0 77V72H16V77Q16 87 24 87Q32 87 32 77V58Q28 63 19 63Q0 63 0 42V22Q0 -1 24 -1Q48 -1 48 22ZM32 41V22Q32 13 24 13Q16 13 16 22V41Q16 50 24 50Q32 50 32 41Z")),
        "/": DateGlyphSpec(advance: 54, path: parseSVGPath("M31 -1H43L12 101H0Z")),
        ".": DateGlyphSpec(advance: 28, path: parseSVGPath("M0 83H16V100H0Z")),
    ]

    static let todayTitleGlyphs: [PositionedGlyph] = [
        PositionedGlyph(x: 0, path: parseSVGPath("M42 3H60Q74 21 99 31L91 45Q66 34 51 17Q33 37 8 47L1 33Q28 23 42 3Z M47 30L63 47L50 56L34 39Z M11 59H89L86 71L63 98H41L65 73H11Z")),
        PositionedGlyph(x: 105, path: parseSVGPath("M9 8H91V22H58V40H97V54H63Q73 76 98 84L90 98Q62 87 51 64Q41 85 10 98L1 84Q29 75 38 54H3V40H42V22H9Z")),
        PositionedGlyph(x: 210, path: parseSVGPath("M21 3H37L28 27V98H13V53L5 62L1 44Q14 28 21 3Z M56 4H71V23H96V38H75Q83 58 99 76L91 91Q78 75 71 58V98H56V58Q50 74 38 91L31 76Q46 57 52 38H33V23H56Z")),
        PositionedGlyph(x: 315, path: parseSVGPath("M40 3H59L55 11H88V63H12V11H36Z M27 21V26H73V21Z M27 35V40H73V35Z M27 49V54H73V49Z M12 67L25 71Q20 88 14 96L1 90Z M28 68H42V82Q42 85 46 85H61Q65 85 65.5 81L67 75L80 80Q78 97 66 97H40Q28 97 28 85Z M55 65L65 76L54 83L44 71Z M88 66L99 88L87 95L76 72Z")),
    ]

    static let todaySlashes: Path = parseSVGPath("M180 34L190 12H196L186 34zM190 34L200 12H206L196 34Z")

    static let chestDayGlyphs: [PositionedGlyph] = [
        PositionedGlyph(x: 0, path: parseSVGPath("M18 4H34L17 32L23 31L29 21L39 26L20 56L34 53V67L4 73L2 61L14 44L3 46L1 35Z M2 83L33 75V87L3 97Z M58 3H73L69 14H97V27H65L56 49H65V33H79V49H97V62H79V85Q79 97 67 97H56L53 84H62Q65 84 65 81V62H39V51L50 27H41V14H54Z M47 65L60 69Q56 83 44 96L33 89Z M91 65L100 89L88 95L80 70Z")),
        PositionedGlyph(x: 104, path: parseSVGPath("M7 7H38V85Q38 97 28 97H17L16 85H22Q25 85 25 82V67H18L13 97L1 91Q7 67 7 39Z M19 19V31H25V19Z M19 43V55H25V43Z M52 3L65 5L62 15H98L96 83Q95 97 83 97H70L66 85H78Q83 85 83 80L85 28H57L50 40L39 34Z M41 44H50V71H73V44H81V82H41Z M51 44L57 39L61 46L66 32L74 36L66 53L72 63L65 69L61 60L56 69L51 63L56 52Z")),
        PositionedGlyph(x: 208, path: parseSVGPath("M11 6H89V97H73V92H27V97H11Z M27 21V41H73V21Z M27 55V77H73V55Z")),
    ]

    static let restoreArrow: Path = parseSVGPath("M8.8 4.8 3 10.5l5.8 5.7M3 10.5h11.6c4.2 0 6.2 2.2 6.2 5.2 0 2.9-2.1 5.1-5.9 5.1h-3.4")
    static let jumpArrow: Path = parseSVGPath("M4.5 19.5 19 5M5 5h14v14")

    /// Minimal deterministic SVG path parser supporting M/m/L/l/H/h/V/v/Q/q/C/c/Z/z.
    static func parseSVGPath(_ d: String) -> Path {
        var path = Path()
        let chars = Array(d.utf8)
        var i = 0
        let n = chars.count
        var cmd: UInt8 = 0
        var cur = CGPoint.zero
        var subpathStart = CGPoint.zero

        func skipSep() {
            while i < n {
                let c = chars[i]
                if c == 32 || c == 9 || c == 10 || c == 13 || c == 44 { i += 1 } else { break }
            }
        }

        func isCmd(_ c: UInt8) -> Bool {
            (c >= 65 && c <= 90) || (c >= 97 && c <= 122)
        }

        func readNumber() -> CGFloat? {
            skipSep()
            guard i < n else { return nil }
            let start = i
            if chars[i] == 45 || chars[i] == 43 { i += 1 } // - or +
            var seenDigit = false
            var seenDot = false
            while i < n {
                let c = chars[i]
                if c >= 48 && c <= 57 {
                    seenDigit = true
                    i += 1
                } else if c == 46 && !seenDot {
                    seenDot = true
                    i += 1
                } else {
                    break
                }
            }
            guard seenDigit else {
                i = start
                return nil
            }
            let slice = String(decoding: chars[start..<i], as: UTF8.self)
            guard let val = Double(slice) else { return nil }
            return CGFloat(val)
        }

        while true {
            skipSep()
            guard i < n else { break }
            if isCmd(chars[i]) {
                cmd = chars[i]
                i += 1
            } else if cmd == 0 {
                break
            }

            switch cmd {
            case 77, 109: // M / m
                guard let x = readNumber(), let y = readNumber() else { i = n; break }
                let pt = cmd == 109 ? CGPoint(x: cur.x + x, y: cur.y + y) : CGPoint(x: x, y: y)
                path.move(to: pt)
                cur = pt
                subpathStart = pt
                // Subsequent coordinate pairs after M/m are implicit L/l
                cmd = cmd == 109 ? 108 : 76
            case 76, 108: // L / l
                guard let x = readNumber(), let y = readNumber() else { i = n; break }
                let pt = cmd == 108 ? CGPoint(x: cur.x + x, y: cur.y + y) : CGPoint(x: x, y: y)
                path.addLine(to: pt)
                cur = pt
            case 72, 104: // H / h
                guard let x = readNumber() else { i = n; break }
                let nx = cmd == 104 ? cur.x + x : x
                cur = CGPoint(x: nx, y: cur.y)
                path.addLine(to: cur)
            case 86, 118: // V / v
                guard let y = readNumber() else { i = n; break }
                let ny = cmd == 118 ? cur.y + y : y
                cur = CGPoint(x: cur.x, y: ny)
                path.addLine(to: cur)
            case 81, 113: // Q / q
                guard let cx = readNumber(), let cy = readNumber(),
                      let x = readNumber(), let y = readNumber() else { i = n; break }
                let ctrl = cmd == 113 ? CGPoint(x: cur.x + cx, y: cur.y + cy) : CGPoint(x: cx, y: cy)
                let end = cmd == 113 ? CGPoint(x: cur.x + x, y: cur.y + y) : CGPoint(x: x, y: y)
                path.addQuadCurve(to: end, control: ctrl)
                cur = end
            case 67, 99: // C / c
                guard let c1x = readNumber(), let c1y = readNumber(),
                      let c2x = readNumber(), let c2y = readNumber(),
                      let x = readNumber(), let y = readNumber() else { i = n; break }
                let c1 = cmd == 99 ? CGPoint(x: cur.x + c1x, y: cur.y + c1y) : CGPoint(x: c1x, y: c1y)
                let c2 = cmd == 99 ? CGPoint(x: cur.x + c2x, y: cur.y + c2y) : CGPoint(x: c2x, y: c2y)
                let end = cmd == 99 ? CGPoint(x: cur.x + x, y: cur.y + y) : CGPoint(x: x, y: y)
                path.addCurve(to: end, control1: c1, control2: c2)
                cur = end
            case 90, 122: // Z / z
                path.closeSubpath()
                cur = subpathStart
                cmd = 0
            default:
                i = n
            }
        }
        return path
    }
}
