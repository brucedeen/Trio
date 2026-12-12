import Foundation
import Testing
@testable import Trio

@Suite("Watch Glucose Payload") struct WatchGlucosePayloadTests {
    private let now = Date(timeIntervalSince1970: 1_700_000_000)

    private func reading(minutesAgo: Double, mgdl: Int = 120) -> WatchGlucoseObject {
        WatchGlucoseObject(
            date: now.addingTimeInterval(-minutesAgo * 60),
            glucose: Double(mgdl),
            color: "#ffffff",
            mgdl: mgdl
        )
    }

    @Test("A reading travels as its date and mg/dL only") func pointFormat() {
        var state = WatchState(date: now)
        state.glucoseValues = [reading(minutesAgo: 1, mgdl: 123)]
        let payload = BaseWatchManager.watchStateToDictionary(from: state)
        let points = payload[WatchMessageKeys.glucoseValues] as? [[String: Any]]
        #expect(points?.count == 1)
        #expect(points?.first?[WatchMessageKeys.readingMgdl] as? Int == 123)
        #expect(points?.first?[WatchMessageKeys.readingDate] as? TimeInterval == now.timeIntervalSince1970 - 60)
        #expect(points?.first?.keys.sorted() == [WatchMessageKeys.readingDate, WatchMessageKeys.readingMgdl])
    }

    @Test("The CGM cadence travels in the payload") func cadenceInPayload() {
        let payload = BaseWatchManager.watchStateToDictionary(from: WatchState(date: now))
        #expect(payload[WatchMessageKeys.cgmCadence] as? TimeInterval == Trio.Config.cgmReadingTargetCadence)
    }

    @Test("Recent readings keep full resolution, older ones one per five minutes") func thinning() {
        // a day of 1-minute readings, oldest first
        let readings = stride(from: 24 * 60, through: 0, by: -1).map { reading(minutesAgo: Double($0)) }
        let thinned = BaseWatchManager.thinnedForWatch(readings, now: now)

        let cutoff = now.addingTimeInterval(-BaseWatchManager.fullResolutionWindow)
        let recent = thinned.filter { $0.date >= cutoff }
        let older = thinned.filter { $0.date < cutoff }
        #expect(recent.count == 3 * 60 + 1)
        #expect(thinned.map(\.date) == thinned.map(\.date).sorted())
        for (earlier, later) in zip(older, older.dropFirst()) {
            #expect(later.date.timeIntervalSince(earlier.date) >= BaseWatchManager.historySpacing)
        }
        #expect(older.count == (21 * 60) / 5)
        #expect(thinned.count < 500)
    }

    @Test("Five-minute readings are not thinned") func fiveMinuteReadingsUntouched() {
        let readings = stride(from: 24 * 60, through: 0, by: -5).map { reading(minutesAgo: Double($0)) }
        #expect(BaseWatchManager.thinnedForWatch(readings, now: now) == readings)
    }
}
