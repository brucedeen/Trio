import Foundation
import UIKit

/// Hands a saved meal to a shortcut in the Shortcuts app, as one line of text, so a food tracker with a
/// "Log Meal" action (0xCal, which reads no nutrition from Apple Health) gets the meal without retyping it.
///
/// Off while no shortcut name is set. The meal is recorded when it is saved and sent once the Treatments
/// sheet has closed, so the hop to Shortcuts never interrupts a bolus. The run goes through x-callback-url,
/// so Shortcuts comes back to Trio when the shortcut is done.
enum MealLogShortcut {
    static let shortcutNameKey = "mealLogShortcutName"
    static let trioURLScheme = "trio"

    static var shortcutName: String {
        UserDefaults.standard.string(forKey: shortcutNameKey)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }

    static var isEnabled: Bool { !shortcutName.isEmpty }

    struct Item: Equatable {
        let name: String
        let count: Int
    }

    /// The presets of the meal being entered, kept current by the preset card.
    @MainActor static var presetItems: [Item] = []

    /// The text of the meal saved last, waiting for the sheet to close.
    @MainActor private static var pendingText: String?

    // MARK: - Text and URL

    /// "Pizza slice ×2, Apple: 65 g carbs, 10 g fat, 12 g protein (note)". Fat and protein only when present.
    static func text(items: [Item], carbs: Decimal, fat: Decimal, protein: Decimal, note: String) -> String {
        var amounts = ["\(format(carbs)) g carbs"]
        if fat > 0 { amounts.append("\(format(fat)) g fat") }
        if protein > 0 { amounts.append("\(format(protein)) g protein") }

        let foods = items.filter { !$0.name.isEmpty }.map { $0.count > 1 ? "\($0.name) ×\($0.count)" : $0.name }
        var text = foods.isEmpty ? amounts.joined(separator: ", ") : foods.joined(separator: ", ") + ": " + amounts
            .joined(separator: ", ")

        let trimmedNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedNote.isEmpty { text += " (\(trimmedNote))" }
        return text
    }

    /// Runs `shortcut` with `text` as its input; Shortcuts returns to Trio on success and stays open on an
    /// error, so a missing shortcut or a failed log is seen.
    static func url(shortcut: String, text: String) -> URL? {
        var components = URLComponents()
        components.scheme = "shortcuts"
        components.host = "x-callback-url"
        components.path = "/run-shortcut"
        components.queryItems = [
            URLQueryItem(name: "name", value: shortcut),
            URLQueryItem(name: "input", value: "text"),
            URLQueryItem(name: "text", value: text),
            URLQueryItem(name: "x-success", value: "\(trioURLScheme)://")
        ]
        return components.url
    }

    // MARK: - Flow

    /// Called where the meal is stored. Nothing is sent yet.
    @MainActor static func recordSavedMeal(carbs: Decimal, fat: Decimal, protein: Decimal, note: String) {
        guard isEnabled, carbs > 0 || fat > 0 || protein > 0 else { return }
        pendingText = text(items: presetItems, carbs: carbs, fat: fat, protein: protein, note: note)
    }

    /// Called when the Treatments sheet is gone: sends the recorded meal, if any, and forgets it.
    @MainActor static func sendPendingMeal() {
        defer {
            pendingText = nil
            presetItems = []
        }
        guard let text = pendingText else { return }
        send(text)
    }

    @MainActor static func send(_ text: String) {
        guard isEnabled, let url = url(shortcut: shortcutName, text: text) else { return }
        info(.treatments, "Handing the meal to the shortcut \"\(shortcutName)\"")
        UIApplication.shared.open(url)
    }

    private static func format(_ value: Decimal) -> String {
        value.formatted(.number.precision(.fractionLength(0 ... 1)).locale(Locale(identifier: "en_US_POSIX")))
    }
}
