import Foundation
import SwiftUI
import Testing
@testable import Trio

@Suite("Watch Glucose Payload Decoding") struct WatchGlucosePayloadDecodingTests {
    private let now = Date(timeIntervalSince1970: 1_700_000_000)

    @Test("mg/dL readings are converted and colored by the range") func slimFormat() throws {
        let range = WatchGlucoseRange(low: 70, high: 180, isMmol: true)
        // as the dictionary arrives from WatchConnectivity: numbers, not typed Swift values
        let points: [[String: Any]] = [
            [WatchMessageKeys.readingDate: now.timeIntervalSince1970, WatchMessageKeys.readingMgdl: 180],
            [WatchMessageKeys.readingDate: now.timeIntervalSince1970 - 60, WatchMessageKeys.readingMgdl: NSNumber(value: 60)]
        ]
        let payload: [String: Any] = [WatchMessageKeys.glucoseValues: points]
        let readings = try #require(WatchState.glucoseValues(from: payload, range: range))
        #expect(readings.count == 2)
        // oldest first
        #expect(readings[0].date == now.addingTimeInterval(-60))
        #expect(readings[0].glucose == range.display(60))
        #expect(readings[0].color == range.color(60))
        #expect(readings[1].glucose == range.display(180))
        #expect(readings[1].color == range.color(180))
    }

    @Test("A phone that still sends display units and a color is understood") func legacyFormat() throws {
        let payload: [String: Any] = [
            WatchMessageKeys.glucoseValues: [
                ["date": now.timeIntervalSince1970, "glucose": 6.7, "color": "#FF0000"]
            ]
        ]
        let readings = try #require(WatchState.glucoseValues(from: payload, range: WatchGlucoseRange()))
        #expect(readings.count == 1)
        #expect(readings[0].glucose == 6.7)
        #expect(readings[0].color == Color(red: 1, green: 0, blue: 0))
    }

    @Test("Readings without a value are skipped") func malformed() throws {
        let payload: [String: Any] = [
            WatchMessageKeys.glucoseValues: [
                ["date": now.timeIntervalSince1970],
                ["mgdl": 100]
            ]
        ]
        let readings = try #require(WatchState.glucoseValues(from: payload, range: WatchGlucoseRange()))
        #expect(readings.isEmpty)
    }

    @Test("The freshness windows follow the CGM cadence") func cadenceWindows() {
        let saved = WatchState.cgmCadence
        defer { WatchState.cgmCadence = saved }
        WatchState.cgmCadence = 120
        #expect(WatchState.ownReadingFreshFor == 150)
        #expect(WatchState.phoneReadingsFreshFor == 150)
        #expect(WatchState.readingMatchTolerance == 60)
        WatchState.cgmCadence = 300
        #expect(WatchState.ownReadingFreshFor == 330)
        #expect(WatchState.readingMatchTolerance == 150)
    }
}
