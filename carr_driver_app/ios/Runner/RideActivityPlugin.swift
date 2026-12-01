import ActivityKit
import Flutter
import UIKit

final class RideActivityPlugin: NSObject, FlutterPlugin {
    static func register(with registrar: FlutterPluginRegistrar) {
        let channel = FlutterMethodChannel(
            name: "carr/live_activity",
            binaryMessenger: registrar.messenger()
        )
        registrar.addMethodCallDelegate(RideActivityPlugin(), channel: channel)
    }

    func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        guard #available(iOS 16.2, *) else {
            result(false)
            return
        }

        switch call.method {
        case "isSupported":
            result(ActivityAuthorizationInfo().areActivitiesEnabled)
        case "start":
            guard
                let args = call.arguments as? [String: Any],
                let rideId = args["rideId"] as? String,
                let customerName = args["customerName"] as? String,
                let fare = args["fare"] as? String,
                let pickup = args["pickup"] as? String,
                let expiresMs = (args["expiresAtMs"] as? NSNumber)?.doubleValue
            else {
                result(false)
                return
            }
            let expiresAt = Date(timeIntervalSince1970: expiresMs / 1000)
            Task {
                await Self.endAll()
                do {
                    let attributes = RideActivityAttributes(rideId: rideId)
                    let state = RideActivityAttributes.ContentState(
                        customerName: customerName,
                        fare: fare,
                        pickup: pickup,
                        expiresAt: expiresAt
                    )
                    let content = ActivityContent(state: state, staleDate: expiresAt)
                    let activity = try Activity.request(
                        attributes: attributes,
                        content: content,
                        pushType: nil
                    )
                    DispatchQueue.main.async { result(activity.id) }
                } catch {
                    DispatchQueue.main.async { result(false) }
                }
            }
        case "end":
            Task {
                await Self.endAll()
                DispatchQueue.main.async { result(true) }
            }
        default:
            result(FlutterMethodNotImplemented)
        }
    }

    @available(iOS 16.2, *)
    private static func endAll() async {
        for activity in Activity<RideActivityAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }
}
