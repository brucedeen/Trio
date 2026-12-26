import Foundation
import Testing
@testable import Trio

@Suite("Meal Log Shortcut") struct MealLogShortcutTests {
    private typealias Item = MealLogShortcut.Item

    @Test("Presets with counts, then the amounts") func textWithPresets() {
        let text = MealLogShortcut.text(
            items: [Item(name: "Pizza slice", count: 2), Item(name: "Apple", count: 1)],
            carbs: 65, fat: 10, protein: 12.5, note: ""
        )
        #expect(text == "Pizza slice ×2, Apple: 65 g carbs, 10 g fat, 12.5 g protein")
    }

    @Test("A meal typed by hand is just the amounts; zero fat and protein are left out") func textWithoutPresets() {
        #expect(MealLogShortcut.text(items: [], carbs: 45, fat: 0, protein: 0, note: "") == "45 g carbs")
        #expect(
            MealLogShortcut
                .text(items: [], carbs: 45, fat: 0, protein: 8, note: " late lunch ") == "45 g carbs, 8 g protein (late lunch)"
        )
    }

    @Test("The URL runs the named shortcut with the text and returns to Trio") func url() throws {
        let url = try #require(MealLogShortcut.url(shortcut: "Log Meal", text: "Rice & beans ×2: 60 g carbs"))
        #expect(url.scheme == "shortcuts")
        #expect(url.host == "x-callback-url")
        #expect(url.path == "/run-shortcut")
        let items = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems)
        let query = Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0.value ?? "") })
        #expect(query["name"] == "Log Meal")
        #expect(query["input"] == "text")
        #expect(query["text"] == "Rice & beans ×2: 60 g carbs")
        #expect(query["x-success"] == "trio://")
    }
}
