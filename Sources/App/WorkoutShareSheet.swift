import SwiftUI
import UIKit

struct WorkoutShareSheet: View {
    let workout: CompletedWorkout
    @Environment(\.dismiss) private var dismiss
    @State private var style: Style = .poster
    @State private var preview: UIImage?

    private enum Style: String, CaseIterable {
        case poster = "火焰海报"
        case receipt = "训练小票"
    }

    private var exercises: [ExerciseLog] {
        workout.exercises.filter { !$0.completedWorkingSets.isEmpty }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 18) {
                HStack(spacing: 4) {
                    ForEach(Style.allCases, id: \.self) { option in
                        Button { style = option } label: {
                            Text(option.rawValue)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(style == option ? Color.black : Color.primary)
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .background(style == option ? EmberTheme.emberGlow : Color.clear, in: Capsule())
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(style == option ? .isSelected : [])
                        .accessibilityIdentifier(option == .receipt ? "share-style-receipt" : "share-style-poster")
                    }
                }
                .padding(4)
                .background(.thinMaterial, in: Capsule())

                if let preview {
                    let image = Image(uiImage: preview)
                    image.resizable().scaledToFit()
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .shadow(color: .black.opacity(0.18), radius: 16, y: 8)
                        .accessibilityLabel("\(style.rawValue)，\(workout.day.id)，\(workout.displayTitle)，已练 \(exercises.count) 个动作，\(workout.totalCompletedSets) 组")
                        .accessibilityIdentifier("share-workout-sheet")
                        .frame(maxWidth: 400, maxHeight: .infinity)
                        .layoutPriority(-1)

                    ShareLink(item: image, preview: SharePreview("GymF1re · \(workout.displayTitle)", image: image)) {
                        Label("分享打卡图", systemImage: "square.and.arrow.up")
                            .font(.headline)
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .gymGlassButton(prominent: true)
                    .tint(EmberTheme.ember)
                    .accessibilityIdentifier("share-workout-image")
                } else {
                    ContentUnavailableView {
                        Label("打卡图生成失败", systemImage: "photo")
                    } description: {
                        Text("训练记录已保留。")
                    } actions: {
                        Button("重新生成", action: render)
                    }
                }
            }
            .frame(maxWidth: 440)
            .padding(20)
            .background { AtmosphericBackdrop() }
            .navigationTitle("分享打卡图")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("返回") { dismiss() }
                        .accessibilityIdentifier("share-workout-close")
                }
            }
            .onChange(of: style, initial: true) { _, _ in render() }
        }
    }

    private func render() {
        let renderer = ImageRenderer(content: card)
        renderer.scale = 3
        renderer.isOpaque = true
        preview = renderer.uiImage
    }

    private var card: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image("LaunchMark").resizable().scaledToFit().frame(width: 20, height: 27)
                Text("GymF1re").font(.system(size: 21, weight: .black)).italic()
                Spacer()
                Text(workout.day.id.replacingOccurrences(of: "-", with: "."))
                    .font(.system(size: 13, weight: .bold, design: .monospaced))
            }
            if style == .poster { poster } else { receipt }
            HStack {
                Text("FORGED BY DISCIPLINE.")
                    .font(.system(size: 11, weight: .black)).italic().tracking(1.1)
                Spacer()
                HStack(spacing: 4) {
                    ForEach(0..<3) { _ in
                        Rectangle().fill(EmberTheme.ember).frame(width: 5, height: 13).rotationEffect(.degrees(20))
                    }
                }
            }
        }
        .padding(24)
        .frame(width: 360, height: 480)
        .lineLimit(1)
        .foregroundStyle(style == .poster ? Color.white : Color.black)
        .background {
            if style == .poster {
                RadialGradient(colors: [Color(white: 0.055), Color(red: 0.20, green: 0.075, blue: 0.035),
                                        Color(white: 0.035)], center: .center, startRadius: 78, endRadius: 190)
            } else {
                Color(red: 0.985, green: 0.969, blue: 0.93)
            }
        }
    }

    @ViewBuilder private var poster: some View {
        ZStack {
            Circle().stroke(EmberTheme.ember.opacity(0.25), lineWidth: 1)
            ForEach(0..<72, id: \.self) { tick in
                let major = tick.isMultiple(of: 6)
                Capsule()
                    .fill(major ? EmberTheme.emberGlow : EmberTheme.ember.opacity(0.54))
                    .frame(width: major ? 3 : 1.5, height: major ? 16 : 7)
                    .offset(y: major ? -131 : -135.5)
                    .rotationEffect(.degrees(Double(tick) * 5))
            }
            VStack(spacing: 2) {
                Text(workout.displayTitle)
                    .font(.system(size: 24, weight: .bold)).minimumScaleFactor(0.6)
                Text("\(workout.totalCompletedSets)")
                    .font(.system(size: 116, weight: .black, design: .rounded)).italic()
                    .minimumScaleFactor(0.4)
                    .foregroundStyle(EmberTheme.emberGradient)
                    .frame(height: 120)
                Text("已练组数").font(.system(size: 15, weight: .semibold)).tracking(3)
            }
            .frame(width: 202)
        }
        .frame(width: 298, height: 298)
        .frame(maxHeight: .infinity)
        Text("\(exercises.count) 个动作")
            .font(.system(size: 16, weight: .bold))
            .padding(.bottom, 26)
    }

    @ViewBuilder private var receipt: some View {
        let logs = exercises
        let visibleCount = logs.count > 8 ? 7 : logs.count
        Rectangle().frame(height: 2).padding(.vertical, 16)
        HStack(alignment: .lastTextBaseline) {
            Text(workout.displayTitle).font(.system(size: 30, weight: .black)).minimumScaleFactor(0.55)
            Spacer()
            Text("训练记录").font(.system(size: 13, weight: .bold)).fixedSize()
        }
        .padding(.bottom, 16)
        VStack(spacing: 0) {
            ForEach(0..<visibleCount, id: \.self) { index in
                let log = logs[index]
                HStack(spacing: 10) {
                    Text(String(format: "%02d", index + 1))
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .foregroundStyle(Color(red: 0.73, green: 0.24, blue: 0.04))
                    Text(log.exerciseName).minimumScaleFactor(0.75)
                    Spacer(minLength: 0)
                    Text("\(log.completedWorkingSets.count) 组").monospacedDigit().fixedSize()
                }
                .frame(height: logs.count > 6 ? 26 : 34)
            }
            if logs.count > visibleCount {
                let remaining = logs.dropFirst(visibleCount)
                HStack {
                    Text("另 \(remaining.count) 个动作")
                    Spacer()
                    Text("\(remaining.reduce(0) { $0 + $1.completedWorkingSets.count }) 组")
                }
                .frame(height: 26)
            }
        }
        .font(.system(size: 15, weight: .medium))
        Spacer(minLength: 8)
        Rectangle().fill(EmberTheme.ember).frame(height: 2)
        HStack(alignment: .lastTextBaseline) {
            Text("已练 \(logs.count) 个动作").font(.system(size: 16, weight: .bold))
            Spacer()
            Text("\(workout.totalCompletedSets) 组").font(.system(size: 28, weight: .black))
        }
        .padding(.top, 10)
        .padding(.bottom, 22)
    }
}
