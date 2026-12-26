import Foundation

/// Finds meal presets by name as the user types. Every word typed must appear somewhere in the name, so
/// "chick rice" finds "Rice with chicken"; names that start with what was typed come first. Case and accents
/// do not matter. A few dozen names are filtered per keystroke in microseconds, so no index is kept.
enum MealPresetSearch {
    static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The items that match `query`, best first. An empty query returns `items` in their given order.
    static func matches<T>(in items: [T], query: String, name: (T) -> String) -> [T] {
        let folded = fold(query)
        let tokens = folded.split(whereSeparator: \.isWhitespace).map(String.init)
        guard let firstToken = tokens.first else { return items }

        return items
            .compactMap { item -> (rank: Int, name: String, item: T)? in
                let candidate = fold(name(item))
                guard tokens.allSatisfy({ candidate.contains($0) }) else { return nil }
                let rank: Int = if candidate.hasPrefix(folded) {
                    0
                } else if candidate.split(whereSeparator: \.isWhitespace).contains(where: { $0.hasPrefix(firstToken) }) {
                    1
                } else {
                    2
                }
                return (rank, candidate, item)
            }
            .sorted { ($0.rank, $0.name) < ($1.rank, $1.name) }
            .map(\.item)
    }
}

/// The presets added to the meal being entered and how many servings of each. Every change returns the
/// carbs, fat and protein to add to the form, so amounts typed by hand are left alone.
struct MealPresetLedger: Equatable {
    struct Nutrients: Equatable {
        var carbs: Decimal = 0
        var fat: Decimal = 0
        var protein: Decimal = 0

        static let zero = Nutrients()

        static func * (lhs: Nutrients, rhs: Int) -> Nutrients {
            Nutrients(carbs: lhs.carbs * Decimal(rhs), fat: lhs.fat * Decimal(rhs), protein: lhs.protein * Decimal(rhs))
        }

        static prefix func - (value: Nutrients) -> Nutrients {
            Nutrients(carbs: -value.carbs, fat: -value.fat, protein: -value.protein)
        }

        static func + (lhs: Nutrients, rhs: Nutrients) -> Nutrients {
            Nutrients(carbs: lhs.carbs + rhs.carbs, fat: lhs.fat + rhs.fat, protein: lhs.protein + rhs.protein)
        }

        static func - (lhs: Nutrients, rhs: Nutrients) -> Nutrients {
            lhs + -rhs
        }

        /// Nothing below zero: a form edited by hand can hold less than the servings on the list.
        var clampedToZero: Nutrients {
            Nutrients(carbs: max(0, carbs), fat: max(0, fat), protein: max(0, protein))
        }

        var isEmpty: Bool { carbs <= 0 && fat <= 0 && protein <= 0 }
    }

    struct Item: Identifiable, Equatable {
        let id: String
        let name: String
        let serving: Nutrients
        var count: Int
    }

    /// More than this is no longer a count of servings but a typo.
    static let maxServings = 10

    private(set) var items: [Item] = []

    func count(of id: String) -> Int? {
        items.first { $0.id == id }?.count
    }

    var total: Nutrients {
        items.reduce(.zero) { $0 + $1.serving * $1.count }
    }

    /// Adds one serving; a preset already on the list gets one more. Returns what to add to the form,
    /// nothing if the preset is already at `maxServings`.
    mutating func add(id: String, name: String, serving: Nutrients) -> Nutrients {
        if items.contains(where: { $0.id == id }) {
            return increment(id: id) ?? .zero
        }
        items.append(Item(id: id, name: name, serving: serving, count: 1))
        return serving
    }

    /// Lists a preset at one serving whose amounts are already in the form, as after saving the form as a
    /// preset: nothing to add. A preset already on the list is left as it is.
    mutating func adopt(id: String, name: String, serving: Nutrients) {
        guard !items.contains(where: { $0.id == id }) else { return }
        items.append(Item(id: id, name: name, serving: serving, count: 1))
    }

    /// Nil at `maxServings`.
    mutating func increment(id: String) -> Nutrients? {
        guard let index = items.firstIndex(where: { $0.id == id }), items[index].count < Self.maxServings else { return nil }
        items[index].count += 1
        return items[index].serving
    }

    /// Nil at one serving: removing is explicit.
    mutating func decrement(id: String) -> Nutrients? {
        guard let index = items.firstIndex(where: { $0.id == id }), items[index].count > 1 else { return nil }
        items[index].count -= 1
        return -items[index].serving
    }

    /// Returns what to take out of the form: all servings of the preset.
    mutating func remove(id: String) -> Nutrients? {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return nil }
        let item = items.remove(at: index)
        return -(item.serving * item.count)
    }
}
