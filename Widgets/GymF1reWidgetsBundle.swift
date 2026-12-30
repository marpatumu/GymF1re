import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

@main
struct GymF1reWidgetsBundle: WidgetBundle {
    var body: some Widget {
        RestTimerLiveActivity()
    }
}

private enum LiveEmber {
    static let ember = Color(red: 1.0, green: 90/255, blue: 31/255)
    static let glow = Color(red: 1.0, green: 146/255, blue: 64/255)
    static let obsidian = Color(red: 14/255, green: 15/255, blue: 20/255)
}

private extension GymF1reRestAttributes.ContentState {
    var islandName: String {
        switch exerciseName {
        case let name where name.hasPrefix("换项 · "): "换项"
        case "杠铃平板卧推", "上斜杠铃卧推", "史密斯平板卧推", "史密斯上斜卧推", "哑铃平板卧推", "上斜哑铃卧推", "窄距杠铃卧推": "卧推"
        case "蝴蝶机夹胸", "高位绳索向下夹胸", "低位绳索向上夹胸": "夹胸"
        case "器械坐姿上斜推胸", "坐姿推胸器": "推胸"
        case "双杠臂屈伸（前倾练胸）": "双杠"
        case "标准俯卧撑": "俯卧撑"
        case "宽距正握引体向上", "辅助引体向上": "引体"
        case "宽距正握高位下拉", "窄距对握高位下拉", "反手高位下拉", "单臂绳索下拉": "下拉"
        case "窄距对握坐姿绳索划船", "正握坐姿绳索划船", "T 杆胸托划船", "俯身杠铃划船", "单臂哑铃划船": "划船"
        case "直臂绳索下压", "三头绳索下压", "直杆绳索下压": "下压"
        case "坐姿哑铃推肩", "史密斯坐姿推肩": "推肩"
        case "哑铃侧平举", "单侧绳索侧平举", "龙门架 Y 字侧平举": "侧平举"
        case "蝴蝶机反向飞鸟", "俯身哑铃反向飞鸟": "飞鸟"
        case "站姿绳索面拉": "面拉"
        case "单臂绳索肩伸位臂屈伸", "过顶绳索臂屈伸", "曲杆杠铃仰卧臂屈伸", "对握哑铃仰卧臂屈伸", "坐姿单只哑铃过顶臂屈伸": "臂屈伸"
        case "坐姿哑铃弯举", "站姿绳索锤式弯举", "上斜哑铃弯举", "曲杆杠铃弯举", "牧师凳弯举", "哑铃锤式弯举", "龙门架低位直杆弯举", "单臂身后绳索弯举": "弯举"
        case "摸膝卷腹", "锤式卷腹", "坐姿 V 字卷腹", "跪姿绳索卷腹": "卷腹"
        case "交替触踝": "触踝"
        case "仰卧举腿", "悬垂举腿": "举腿"
        case "仰卧蹬车": "蹬车"
        case "跪姿健腹轮": "健腹轮"
        case "标准平板支撑", "侧平板支撑": "平板"
        case "灵动岛倒计时测试": "测试"
        default: exerciseName.count <= 3 ? exerciseName : "休息"
        }
    }
}

private struct RestCountdown: View {
    let state: GymF1reRestAttributes.ContentState
    let finished: Bool
    var compact = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isLuminanceReduced) private var dimmed

    var body: some View {
        let longTimer = state.endDate.timeIntervalSince(state.startDate) >= 600
        ZStack(alignment: .trailing) {
            if finished {
                Text(compact ? "继续" : "继续训练")
                    .font(.system(size: compact ? 15 : 19, weight: .bold))
                    .transition(.opacity)
            } else {
                Text(timerInterval: state.timerRange, countsDown: true, showsHours: false)
                    .font(.system(size: compact ? 17 : 32, weight: .bold, design: .rounded).monospacedDigit())
                    .multilineTextAlignment(.trailing)
                    .transition(.opacity)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .frame(width: compact ? (longTimer ? 50 : 42) : (longTimer ? 98 : 88), alignment: .trailing)
        .foregroundStyle(LiveEmber.glow)
        .animation(reduceMotion || dimmed ? nil : .easeOut(duration: 0.22), value: finished)
    }
}

struct RestTimerLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: GymF1reRestAttributes.self) { context in
            lockScreenBanner(state: context.state, finished: context.state.isFinished || context.isStale)
                .activityBackgroundTint(LiveEmber.obsidian.opacity(0.92))
                .activitySystemActionForegroundColor(Color.white)
                .widgetURL(URL(string: "gymf1re://train"))
        } dynamicIsland: { context in
            let state = context.state
            let finished = state.isFinished || context.isStale
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(context.attributes.workoutTitle)
                            .font(.subheadline.bold())
                        Text(state.setProgress)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(Color.white.opacity(0.72))
                    }
                    .lineLimit(1)
                    .padding(.leading, 6)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    RestCountdown(state: state, finished: finished)
                        .padding(.trailing, 6)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 6) {
                            statusIcon(finished)
                            Text(state.exerciseName)
                                .font(.headline.bold())
                                .lineLimit(1)
                        }
                        progress(state, finished: finished)
                        if !finished {
                            interactiveControls(sessionID: state.sessionID)
                        }
                    }
                    .padding(.horizontal, 6)
                    .padding(.top, 4)
                }
            } compactLeading: {
                if finished {
                    statusIcon(true)
                        .accessibilityLabel("休息结束")
                        .transition(.opacity)
                } else {
                    Text(state.islandName)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Color.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .accessibilityLabel(state.exerciseName)
                        .transition(.opacity)
                }
            } compactTrailing: {
                RestCountdown(state: state, finished: finished, compact: true)
            } minimal: {
                if finished {
                    statusIcon(true).accessibilityLabel("休息结束")
                } else {
                    ProgressView(timerInterval: state.timerRange, countsDown: true) {
                        EmptyView()
                    } currentValueLabel: {
                        EmptyView()
                    }
                    .progressViewStyle(.circular)
                    .tint(LiveEmber.ember)
                    .accessibilityLabel(state.exerciseName)
                }
            }
            .widgetURL(URL(string: "gymf1re://train"))
            .keylineTint(LiveEmber.ember)
        }
    }

    private func statusIcon(_ finished: Bool) -> some View {
        Image(systemName: finished ? "checkmark.circle.fill" : "timer")
            .font(.headline)
            .foregroundStyle(LiveEmber.glow)
            .contentTransition(.opacity)
    }

    @ViewBuilder
    private func progress(_ state: GymF1reRestAttributes.ContentState, finished: Bool) -> some View {
        if finished {
            Capsule().fill(LiveEmber.glow).frame(height: 4)
        } else {
            ProgressView(timerInterval: state.timerRange, countsDown: true) {
                EmptyView()
            } currentValueLabel: {
                EmptyView()
            }
            .tint(LiveEmber.ember)
        }
    }

    private func interactiveControls(sessionID: String) -> some View {
        HStack(spacing: 8) {
            Button(intent: AdjustRestTimerIntent(deltaSeconds: -15, sessionID: sessionID)) {
                Text("-15s")
                    .font(.caption.weight(.bold).monospacedDigit())
                    .foregroundStyle(Color.white)
                    .frame(maxWidth: .infinity, minHeight: 30)
                    .background(Color.white.opacity(0.14), in: Capsule())
            }
            .buttonStyle(.plain)

            Button(intent: AdjustRestTimerIntent(deltaSeconds: 15, sessionID: sessionID)) {
                Text("+15s")
                    .font(.caption.weight(.bold).monospacedDigit())
                    .foregroundStyle(LiveEmber.glow)
                    .frame(maxWidth: .infinity, minHeight: 30)
                    .background(LiveEmber.ember.opacity(0.24), in: Capsule())
            }
            .buttonStyle(.plain)

            Button(intent: StopRestTimerIntent(sessionID: sessionID)) {
                Text("跳过")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Color.white.opacity(0.88))
                    .frame(maxWidth: .infinity, minHeight: 30)
                    .background(Color.white.opacity(0.12), in: Capsule())
            }
            .buttonStyle(.plain)
        }
    }

    private func lockScreenBanner(state: GymF1reRestAttributes.ContentState, finished: Bool) -> some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                statusIcon(finished)
                VStack(alignment: .leading, spacing: 3) {
                    Text("\(AppBrand.name) · \(state.setProgress)")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.white.opacity(0.72))
                    Text(state.exerciseName)
                        .font(.headline)
                        .foregroundStyle(Color.white)
                        .lineLimit(2)
                }
                Spacer(minLength: 0)
                RestCountdown(state: state, finished: finished)
            }
            progress(state, finished: finished)
            if !finished {
                interactiveControls(sessionID: state.sessionID)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
    }
}
