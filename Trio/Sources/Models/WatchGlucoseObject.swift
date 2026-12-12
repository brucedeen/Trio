//
//  WatchGlucoseObject.swift
//  Trio
//
//  Created by Cengiz Deniz on 23.01.25.
//
import Foundation

struct WatchGlucoseObject: Hashable, Equatable, Codable {
    let date: Date
    /// In the phone's display units.
    let glucose: Double
    let color: String
    /// What goes to the watch: it converts and colors the reading itself.
    let mgdl: Int
}
