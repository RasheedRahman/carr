import ActivityKit
import Foundation

@available(iOS 16.1, *)
struct RideActivityAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        var customerName: String
        var fare: String
        var pickup: String
        var expiresAt: Date
    }

    var rideId: String
}
