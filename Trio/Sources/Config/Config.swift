import Foundation
import SwiftDate

enum Config {
    static let treatWarningsAsErrors = true
    static let withSignPosts = false
    /// Target CGM reading cadence. The chart's scrub-to-inspect snap
    /// (`MainChartHelper.Config.scrubSnapInterval`) also derives from this, so dragging
    /// resolves to the app's actual CGM cadence instead of a fixed 5 min.
    static let cgmReadingTargetCadence: TimeInterval = 120
    /// Target cadence minus 30s slop, matching LibreLoop's forwarding throttle.
    static let cgmReadingInterval: TimeInterval = cgmReadingTargetCadence - 30
    static let loopInterval = cgmReadingInterval
    static let eхpirationInterval = 10.minutes.timeInterval
}
