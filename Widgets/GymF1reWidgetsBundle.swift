import ActivityKit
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

struct RestTimerLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: GymF1reRestAttributes.self) { context in
            lockScreenBanner(attributes: context.attributes, state: context.state)
                .activityBackgroundTint(LiveEmber.obsidian.opacity(0.92))
                .activitySystemActionForegroundColor(Color.white)
                .widgetURL(URL(string: "gymf1re://train"))
        } dynamicIsland: { context in
            let state = context.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    HStack(spacing: 8) {
                        Image(systemName: "flame.fill")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(LiveEmber.ember)
                            .frame(width: 30, height: 30)
                            .background(LiveEmber.ember.opacity(0.18), in: Circle())
                        VStack(alignment: .leading, spacing: 2) {
                            Text(state.exerciseName)
                                .font(.caption.weight(.bold))
                                .foregroundStyle(Color.white)
                                .lineLimit(1)
                            Text(state.setProgress)
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(Color.white.opacity(0.68))
                                .lineLimit(1)
                        }
                    }
                    .padding(.leading, 4)
                }

                DynamicIslandExpandedRegion(.trailing) {
                    VStack(alignment: .trailing, spacing: 2) {
                        if state.isFinished {
                            Text("开练!")
                                .font(.system(.title3, design: .rounded, weight: .black))
                                .foregroundStyle(LiveEmber.glow)
                        } else {
                            Text(timerInterval: state.timerRange, countsDown: true)
                                .font(.system(.title2, design: .rounded, weight: .black).monospacedDigit())
                                .foregroundStyle(LiveEmber.glow)
                                .multilineTextAlignment(.trailing)
                                .frame(minWidth: 56, maxWidth: 74, alignment: .trailing)
                        }
                        Text("组间休息")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(Color.white.opacity(0.55))
                    }
                    .padding(.trailing, 4)
                }

                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 6) {
                        if state.isFinished {
                            Capsule()
                                .fill(LiveEmber.ember)
                                .frame(height: 5)
                        } else {
                            ProgressView(timerInterval: state.timerRange, countsDown: true) {
                                EmptyView()
                            } currentValueLabel: {
                                EmptyView()
                            }
                            .tint(LiveEmber.ember)
                        }
                        HStack {
                            Text(context.attributes.workoutTitle)
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(Color.white.opacity(0.60))
                                .lineLimit(1)
                            Spacer()
                            Text("轻点回到 GymF1re")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(LiveEmber.glow.opacity(0.85))
                        }
                    }
                    .padding(.horizontal, 6)
                    .padding(.top, 2)
                }
            } compactLeading: {
                if state.isFinished {
                    Image(systemName: "flame.fill")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(LiveEmber.glow)
                } else {
                    ProgressView(
                        timerInterval: state.timerRange,
                        countsDown: true,
                        label: { EmptyView() },
                        currentValueLabel: {
                            Image(systemName: "flame.fill")
                                .font(.system(size: 8, weight: .bold))
                                .foregroundStyle(LiveEmber.glow)
                        }
                    )
                    .progressViewStyle(.circular)
                    .tint(LiveEmber.ember)
                }
            } compactTrailing: {
                if state.isFinished {
                    Text("开练")
                        .font(.caption2.weight(.black))
                        .foregroundStyle(LiveEmber.glow)
                } else {
                    Text(timerInterval: state.timerRange, countsDown: true)
                        .font(.system(.caption2, design: .rounded, weight: .black).monospacedDigit())
                        .foregroundStyle(LiveEmber.glow)
                        .frame(maxWidth: 42, alignment: .trailing)
                }
            } minimal: {
                if state.isFinished {
                    Image(systemName: "flame.fill")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(LiveEmber.glow)
                } else {
                    ProgressView(
                        timerInterval: state.timerRange,
                        countsDown: true,
                        label: { EmptyView() },
                        currentValueLabel: {
                            Image(systemName: "flame.fill")
                                .font(.system(size: 8, weight: .bold))
                                .foregroundStyle(LiveEmber.glow)
                        }
                    )
                    .progressViewStyle(.circular)
                    .tint(LiveEmber.ember)
                }
            }
            .widgetURL(URL(string: "gymf1re://train"))
            .keylineTint(LiveEmber.ember)
        }
    }

    private func lockScreenBanner(
        attributes: GymF1reRestAttributes,
        state: GymF1reRestAttributes.ContentState
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "flame.fill")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(LiveEmber.ember)
                    .frame(width: 34, height: 34)
                    .background(LiveEmber.ember.opacity(0.18), in: Circle())

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text("GymF1re")
                            .font(.caption2.weight(.black))
                            .foregroundStyle(LiveEmber.glow)
                        Text("· \(state.setProgress)")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(Color.white.opacity(0.65))
                    }
                    Text(state.exerciseName)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Color.white)
                        .lineLimit(1)
                }

                Spacer(minLength: 8)

                if state.isFinished {
                    Text("休息结束")
                        .font(.system(.headline, design: .rounded, weight: .black))
                        .foregroundStyle(LiveEmber.glow)
                } else {
                    Text(timerInterval: state.timerRange, countsDown: true)
                        .font(.system(.title2, design: .rounded, weight: .black).monospacedDigit())
                        .foregroundStyle(LiveEmber.glow)
                        .multilineTextAlignment(.trailing)
                        .frame(minWidth: 64, alignment: .trailing)
                }
            }

            if state.isFinished {
                Capsule()
                    .fill(LiveEmber.ember)
                    .frame(height: 5)
            } else {
                ProgressView(timerInterval: state.timerRange, countsDown: true) {
                    EmptyView()
                } currentValueLabel: {
                    EmptyView()
                }
                .tint(LiveEmber.ember)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
    }
}
