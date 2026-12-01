import ActivityKit
import SwiftUI
import WidgetKit

private let carrAccent = Color(red: 1.0, green: 0.85, blue: 0.30)

struct RideActivityLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: RideActivityAttributes.self) { context in
            RideLockScreenView(state: context.state)
                .activityBackgroundTint(Color(red: 0.06, green: 0.07, blue: 0.06))
                .activitySystemActionForegroundColor(carrAccent)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label {
                        Text("Carr · New ride")
                            .font(.caption)
                            .bold()
                    } icon: {
                        Image(systemName: "car.fill")
                    }
                    .foregroundColor(carrAccent)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(context.state.fare)
                        .font(.headline)
                        .bold()
                        .foregroundColor(.white)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(context.state.customerName)
                            .font(.subheadline)
                            .bold()
                            .foregroundColor(.white)
                        Text(context.state.pickup)
                            .font(.caption)
                            .foregroundColor(.gray)
                            .lineLimit(1)
                        HStack(spacing: 6) {
                            Image(systemName: "timer")
                            Text(
                                timerInterval: Date.now...context.state.expiresAt,
                                countsDown: true
                            )
                            .monospacedDigit()
                        }
                        .font(.caption)
                        .foregroundColor(carrAccent)
                    }
                }
            } compactLeading: {
                Image(systemName: "car.fill")
                    .foregroundColor(carrAccent)
            } compactTrailing: {
                Text(
                    timerInterval: Date.now...context.state.expiresAt,
                    countsDown: true
                )
                .monospacedDigit()
                .frame(maxWidth: 52)
                .foregroundColor(carrAccent)
            } minimal: {
                Image(systemName: "car.fill")
                    .foregroundColor(carrAccent)
            }
            .keylineTint(carrAccent)
        }
    }
}

private struct RideLockScreenView: View {
    let state: RideActivityAttributes.ContentState

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Carr · Ride request", systemImage: "car.fill")
                    .font(.caption)
                    .bold()
                    .foregroundColor(carrAccent)
                Spacer()
                Text(state.fare)
                    .font(.headline)
                    .bold()
                    .foregroundColor(.white)
            }
            Text(state.customerName)
                .font(.title3)
                .bold()
                .foregroundColor(.white)
            Text(state.pickup)
                .font(.subheadline)
                .foregroundColor(.gray)
                .lineLimit(1)
            ProgressView(
                timerInterval: Date.now...state.expiresAt,
                countsDown: true
            ) {
                Text("Offer expires")
                    .font(.caption2)
                    .foregroundColor(.gray)
            } currentValueLabel: {
                Text(
                    timerInterval: Date.now...state.expiresAt,
                    countsDown: true
                )
                .font(.caption)
                .monospacedDigit()
                .foregroundColor(carrAccent)
            }
            .tint(carrAccent)
        }
        .padding(16)
    }
}
