import Foundation
import SwiftDate

enum Config {
    static let treatWarningsAsErrors = true
    static let withSignPosts = false
    /// Target CGM reading cadence minus 30s slop, matching LibreLoop's forwarding throttle.
    static let cgmReadingInterval: TimeInterval = 90
    static let loopInterval = cgmReadingInterval
    static let eхpirationInterval = 10.minutes.timeInterval
}
