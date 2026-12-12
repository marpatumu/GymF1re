import SwiftUI
import UIKit

struct WorkoutShareSheet: View {
    let workout: CompletedWorkout
    @Environment(\.dismiss) private var dismiss
    @AppStorage("share.lastWorkoutStyle") private var lastChoice = ""
    @State private var preview: UIImage?

    private enum Style: String, CaseIterable {
        case iron, rush, summit, tide, poster, receipt

        var name: String {
            switch self {
            case .iron: "黑铁"
            case .rush: "疾速"
            case .summit: "雪线"
            case .tide: "深潮"
            case .poster: "火焰海报"
            case .receipt: "训练小票"
            }
        }

        var photo: UIImage? {
            switch self {
            case .poster, .receipt: nil
            default: UIImage(named: "Share\(rawValue.capitalized).jpg")
            }
        }
    }

    private var style: Style {
        Style.allCases.first { lastChoice == "\(workout.id)-\($0.rawValue)" } ?? .iron
    }

    private var exercises: [ExerciseLog] {
        workout.exercises.filter { !$0.completedWorkingSets.isEmpty }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                if let preview {
                    let image = Image(uiImage: preview)
                    image.resizable().scaledToFit()
                        .accessibilityLabel("\(style.name)，\(workout.day.id)，\(workout.displayTitle)，已练 \(exercises.count) 个动作，\(workout.totalCompletedSets) 组")
                        .accessibilityIdentifier("share-workout-sheet")
                        .shadow(color: .black.opacity(0.18), radius: 16, y: 8)
                        .frame(maxWidth: 400, maxHeight: .infinity)
                        .layoutPriority(-1)

                    stylePicker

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
            .onChange(of: style, initial: true) { _, _ in render() }
        }
    }

    private var stylePicker: some View {
        HStack(spacing: 4) {
            ForEach(Style.allCases, id: \.self) { option in
                let selected = option == style
                Button {
                    lastChoice = "\(workout.id)-\(option.rawValue)"
                } label: {
                    VStack(spacing: 6) {
                        Color.clear.frame(height: 48)
                            .overlay {
                                if let photo = option.photo {
                                    Image(uiImage: photo).resizable().scaledToFill()
                                } else if option == .poster {
                                    Color(white: 0.07).overlay {
                                        Image(systemName: "flame.circle").font(.title2).foregroundStyle(EmberTheme.emberGlow)
                                    }
                                } else {
                                    Color(white: 0.95).overlay {
                                        Image(systemName: "list.bullet.rectangle").font(.title3).foregroundStyle(.black)
                                    }
                                }
                            }
                            .clipShape(RoundedRectangle(cornerRadius: 9))
                            .padding(3)
                            .overlay {
                                RoundedRectangle(cornerRadius: 12).strokeBorder(selected ? EmberTheme.ember : .clear, lineWidth: 2)
                            }
                        Text(option == .receipt ? "小票" : String(option.name.prefix(2)))
                            .lineLimit(1).minimumScaleFactor(0.7)
                            .font(.caption.weight(selected ? .bold : .medium))
                            .foregroundStyle(selected ? EmberTheme.ember : Color.secondary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(option.name)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier("share-style-\(option.rawValue)")
            }
        }
    }

    private func render() {
        guard style == .poster || style == .receipt || style.photo != nil else {
            preview = nil
            return
        }
        let renderer = ImageRenderer(content: card)
        renderer.scale = 3
        renderer.isOpaque = true
        preview = renderer.uiImage
    }

    @ViewBuilder private var card: some View {
        if let photo = style.photo {
            ZStack {
                if style == .summit {
                    summit(photo)
                } else {
                    Image(uiImage: photo).resizable()
                    switch style {
                    case .iron: iron
                    case .rush: rush
                    case .tide: tide
                    default: EmptyView()
                    }
                }
            }
            .frame(width: 360, height: 480)
            .clipped()
            .lineLimit(1)
            .minimumScaleFactor(0.55)
            .foregroundStyle(.white)
        } else {
            classicCard
        }
    }

    private var classicCard: some View {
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

private extension WorkoutShareSheet {
    var dateStamp: some View {
        Text(workout.day.id.replacingOccurrences(of: "-", with: "."))
            .font(.system(size: 12, weight: .bold, design: .monospaced)).tracking(0.8)
    }

    var wordmark: some View {
        HStack(spacing: 6) {
            Image("LaunchMark").resizable().scaledToFit().frame(width: 16, height: 22)
            Text("GymF1re").font(.system(size: 18, weight: .black)).italic()
        }
    }

    var iron: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack { wordmark; Spacer(); dateStamp }
            Spacer()
            HStack(spacing: 8) {
                ForEach(0..<3) { _ in
                    Rectangle().fill(EmberTheme.ember).frame(width: 6, height: 17).rotationEffect(.degrees(20))
                }
            }
            .padding(.leading, 3)
            Text(workout.displayTitle)
                .font(.system(size: 51, weight: .black)).tracking(-2)
                .padding(.vertical, 10)
            Rectangle().fill(.white.opacity(0.55)).frame(height: 1)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("\(exercises.count)").font(.system(size: 34, weight: .heavy))
                Text("个动作")
                Spacer()
                Text("\(workout.totalCompletedSets)")
                    .font(.system(size: 48, weight: .black)).italic()
                    .foregroundStyle(EmberTheme.emberGlow)
                Text("组")
            }
            .font(.system(size: 16, weight: .bold))
            .padding(.top, 10)
        }
        .padding(24)
        .background(LinearGradient(stops: [
            .init(color: .black.opacity(0.72), location: 0),
            .init(color: .clear, location: 0.34),
            .init(color: .black.opacity(0.10), location: 0.47),
            .init(color: .black.opacity(0.93), location: 1)
        ], startPoint: .top, endPoint: .bottom))
    }

    var rush: some View {
        VStack(alignment: .trailing, spacing: 0) {
            HStack { dateStamp; Spacer(); wordmark }
            Spacer()
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text("\(workout.totalCompletedSets)")
                    .font(.system(size: 156, weight: .black)).italic()
                    .fontWidth(.condensed).tracking(-6)
                Text("组").font(.system(size: 27, weight: .black)).fixedSize()
            }
            HStack(spacing: 10) {
                Text(workout.displayTitle)
                Text("／").foregroundStyle(EmberTheme.ember)
                Text("\(exercises.count) 个动作")
            }
            .font(.system(size: 24, weight: .heavy))
            .padding(.bottom, 28)
            Text("FORGED BY DISCIPLINE.")
                .font(.system(size: 12, weight: .black)).italic().tracking(1.7)
                .padding(.horizontal, 12).padding(.vertical, 6)
                .background(Color(red: 0.88, green: 0.19, blue: 0.04))
        }
        .padding(24)
        .background(LinearGradient(colors: [.black.opacity(0.55), .clear, .black.opacity(0.14), .black.opacity(0.65)],
                                   startPoint: .top, endPoint: .bottom))
    }

    func summit(_ photo: UIImage) -> some View {
        let ink = Color(red: 0.09, green: 0.20, blue: 0.84)
        return VStack(alignment: .leading, spacing: 0) {
            HStack { wordmark; Spacer(); dateStamp }
            Rectangle().frame(height: 1).padding(.vertical, 14)
            HStack(alignment: .lastTextBaseline) {
                Text(workout.displayTitle).font(.system(size: 36, weight: .bold, design: .serif))
                Spacer()
                Text("\(exercises.count) 个动作").font(.system(size: 14, weight: .semibold))
            }
            .padding(.bottom, 14)
            Color.clear.overlay { Image(uiImage: photo).resizable().scaledToFill() }
                .clipped()
                .overlay(alignment: .bottomLeading) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text("\(workout.totalCompletedSets)").font(.system(size: 52, weight: .bold, design: .serif))
                        Text("组").font(.system(size: 16, weight: .bold))
                    }
                    .padding(.horizontal, 18).padding(.vertical, 6)
                    .foregroundStyle(.white).background(ink)
                }
            HStack {
                Text("FORGED BY DISCIPLINE.").tracking(1.2)
                Spacer()
                Text(workout.day.weekdayTitle)
            }
            .font(.system(size: 11, weight: .bold, design: .monospaced))
            .foregroundStyle(ink).padding(.top, 14)
        }
        .padding(22)
        .foregroundStyle(.black)
        .background(Color(red: 0.958, green: 0.958, blue: 0.945))
    }

    var tide: some View {
        let logs = exercises
        let count = logs.count > 5 ? 4 : logs.count
        let ice = Color(red: 0.59, green: 0.91, blue: 0.99)
        return VStack(spacing: 0) {
            dateStamp.foregroundStyle(ice)
            Text(workout.displayTitle)
                .font(.system(size: 34, weight: .semibold, design: .serif)).tracking(5)
                .padding(.top, 12)
            Text("\(logs.count) 个动作   ·   \(workout.totalCompletedSets) 组")
                .font(.system(size: 16, weight: .semibold)).padding(.top, 6)
            Spacer()
            ForEach(logs.prefix(count)) { log in
                HStack {
                    Text(log.exerciseName)
                    Spacer()
                    Text("\(log.completedWorkingSets.count) 组").foregroundStyle(ice)
                }
                .frame(height: 24)
            }
            if logs.count > count {
                HStack {
                    Text("另 \(logs.count - count) 个动作")
                    Spacer()
                    Text("\(logs.dropFirst(count).reduce(0) { $0 + $1.completedWorkingSets.count }) 组").foregroundStyle(ice)
                }
                .frame(height: 24)
            }
            Rectangle().fill(ice.opacity(0.5)).frame(height: 1).padding(.vertical, 12)
            wordmark
        }
        .font(.system(size: 14, weight: .medium)).monospacedDigit()
        .padding(24)
        .background(LinearGradient(stops: [
            .init(color: .black.opacity(0.32), location: 0),
            .init(color: .clear, location: 0.45),
            .init(color: Color(red: 0.01, green: 0.07, blue: 0.11).opacity(0.87), location: 0.65),
            .init(color: Color(red: 0.01, green: 0.06, blue: 0.09), location: 1)
        ], startPoint: .top, endPoint: .bottom))
    }
}
