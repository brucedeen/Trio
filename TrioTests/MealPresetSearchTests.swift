import Foundation
import Testing
@testable import Trio

@Suite("Meal Preset Search") struct MealPresetSearchTests {
    private let names = ["Apple", "Rice with chicken", "Chicken curry", "Crème brûlée", "Pizza slice", "Pizza"]

    private func search(_ query: String) -> [String] {
        MealPresetSearch.matches(in: names, query: query) { $0 }
    }

    @Test("An empty query keeps the given order") func emptyQuery() {
        #expect(search("") == names)
        #expect(search("   ") == names)
    }

    @Test("Every typed word must appear, in any order") func allWords() {
        #expect(search("chick rice") == ["Rice with chicken"])
        #expect(search("rice chick") == ["Rice with chicken"])
        #expect(search("chicken") == ["Chicken curry", "Rice with chicken"])
    }

    @Test("Names starting with the query come first, then word starts, then the rest") func ranking() {
        #expect(search("pizza") == ["Pizza", "Pizza slice"])
        // "ice" starts neither a name nor a word, so alphabetical
        #expect(search("ice") == ["Pizza slice", "Rice with chicken"])
        #expect(search("c").first == "Chicken curry")
    }

    @Test("Case and accents do not matter") func folding() {
        #expect(search("CREME") == ["Crème brûlée"])
        #expect(search("brulee") == ["Crème brûlée"])
    }

    @Test("Nothing matches a word that is in no name") func noMatch() {
        #expect(search("steak").isEmpty)
        #expect(search("pizza steak").isEmpty)
    }
}

@Suite("Meal Preset Ledger") struct MealPresetLedgerTests {
    private let toast = MealPresetLedger.Nutrients(carbs: 15, fat: 2, protein: 3)
    private let apple = MealPresetLedger.Nutrients(carbs: 20)

    @Test("Adding returns one serving, adding again one more") func add() {
        var ledger = MealPresetLedger()
        #expect(ledger.add(id: "toast", name: "Toast", serving: toast) == toast)
        #expect(ledger.add(id: "toast", name: "Toast", serving: toast) == toast)
        #expect(ledger.items.count == 1)
        #expect(ledger.count(of: "toast") == 2)
        #expect(ledger.total == toast * 2)
    }

    @Test("Servings stop at ten") func cap() {
        var ledger = MealPresetLedger()
        _ = ledger.add(id: "apple", name: "Apple", serving: apple)
        for _ in 1 ..< MealPresetLedger.maxServings {
            #expect(ledger.increment(id: "apple") == apple)
        }
        #expect(ledger.count(of: "apple") == 10)
        #expect(ledger.increment(id: "apple") == nil)
        #expect(ledger.add(id: "apple", name: "Apple", serving: apple) == .zero)
        #expect(ledger.count(of: "apple") == 10)
    }

    @Test("Decrementing stops at one; removing takes every serving out") func decrementAndRemove() {
        var ledger = MealPresetLedger()
        _ = ledger.add(id: "toast", name: "Toast", serving: toast)
        _ = ledger.increment(id: "toast")
        _ = ledger.increment(id: "toast")
        #expect(ledger.decrement(id: "toast") == -toast)
        #expect(ledger.decrement(id: "toast") == -toast)
        #expect(ledger.decrement(id: "toast") == nil)
        #expect(ledger.count(of: "toast") == 1)

        _ = ledger.increment(id: "toast")
        #expect(ledger.remove(id: "toast") == -(toast * 2))
        #expect(ledger.items.isEmpty)
        #expect(ledger.remove(id: "toast") == nil)
    }

    @Test("A preset saved from the form is listed without adding to the form") func adopt() {
        var ledger = MealPresetLedger()
        let typed = MealPresetLedger.Nutrients(carbs: 30, fat: 5)
        ledger.adopt(id: "new", name: "New dish", serving: typed)
        #expect(ledger.count(of: "new") == 1)
        #expect(ledger.total == typed)
        ledger.adopt(id: "new", name: "New dish", serving: typed)
        #expect(ledger.count(of: "new") == 1)
        // the servings on the list come off what was typed by hand
        let form = MealPresetLedger.Nutrients(carbs: 50, fat: 5)
        #expect((form - ledger.total).clampedToZero == MealPresetLedger.Nutrients(carbs: 20))
        #expect((MealPresetLedger.Nutrients(carbs: 10) - ledger.total).clampedToZero.isEmpty)
        #expect(ledger.remove(id: "new") == -typed)
    }

    @Test("Deltas across several presets add up to the total") func total() {
        var ledger = MealPresetLedger()
        var form = MealPresetLedger.Nutrients(carbs: 10) // typed by hand first
        form = form + ledger.add(id: "toast", name: "Toast", serving: toast)
        form = form + ledger.add(id: "apple", name: "Apple", serving: apple)
        form = form + (ledger.increment(id: "apple") ?? .zero)
        #expect(form == MealPresetLedger.Nutrients(carbs: 10) + ledger.total)
        form = form + (ledger.remove(id: "apple") ?? .zero)
        #expect(form == MealPresetLedger.Nutrients(carbs: 25, fat: 2, protein: 3))
    }
}
