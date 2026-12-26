import CoreData
import SwiftUI

/// Meal presets on the Treatments form, between the chart and the carbs: search, tap to add, count servings.
/// The carbs, fat and protein of the servings are written into the form as they change, so the forecast and
/// the bolus follow. A name that matches no preset can be saved as one with what the form holds, so presets
/// are made while entering a meal. Deleting presets stays in the Presets sheet, out of the way of a thumb.
///
/// Kept in its own file with its own state and focus: the Treatments screen is the most-edited file in the
/// module upstream, and this card touches it with one section only.
struct MealPresetCardView: View {
    @Bindable var state: Treatments.StateModel
    /// The form's list: when the search takes focus the card scrolls to the top, so the dropdown is above the keyboard.
    var scrollProxy: ScrollViewProxy?

    @Environment(\.managedObjectContext) private var moc
    @FetchRequest(
        entity: MealPresetStored.entity(),
        sortDescriptors: [NSSortDescriptor(key: "dish", ascending: true)]
    ) private var presets: FetchedResults<MealPresetStored>

    @State private var query = ""
    @FocusState private var isSearching: Bool
    @State private var ledger = MealPresetLedger()
    /// Shown in the search field for a moment after a preset was saved from the form.
    @State private var savedName: String?

    @ScaledMetric(relativeTo: .body) private var rowHeight: CGFloat = 44
    /// The dropdown shows this many rows and scrolls for the rest.
    private static let visibleRows = 5
    private static let scrollAnchorID = "mealPresetCard"

    private var trimmedQuery: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var matches: [MealPresetStored] {
        MealPresetSearch.matches(in: Array(presets), query: query) { $0.dish ?? "" }
    }

    /// What the form holds, as a preset would store it.
    private var formNutrients: MealPresetLedger.Nutrients {
        MealPresetLedger.Nutrients(
            carbs: state.carbs,
            fat: state.useFPUconversion ? state.fat : 0,
            protein: state.useFPUconversion ? state.protein : 0
        )
    }

    /// What was typed by hand: the form less the servings on the list. That is what a new preset stores.
    private var handTypedNutrients: MealPresetLedger.Nutrients {
        (formNutrients - ledger.total).clampedToZero
    }

    /// A new name and something typed by hand to save under it.
    private var canSaveQueryAsPreset: Bool {
        guard !trimmedQuery.isEmpty else { return false }
        let foldedQuery = MealPresetSearch.fold(trimmedQuery)
        guard !presets.contains(where: { MealPresetSearch.fold($0.dish ?? "") == foldedQuery }) else { return false }
        return !handTypedNutrients.isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            searchRow

            if isSearching {
                Divider()
                dropdown
            }

            ForEach(ledger.items) { item in
                Divider()
                servingRow(item)
            }
        }
        .animation(.easeInOut(duration: 0.15), value: isSearching)
        .animation(.easeInOut(duration: 0.15), value: ledger.items.map(\.id))
        .id(Self.scrollAnchorID)
        .onAppear { publishPresetsForMealLog() }
        .onChange(of: ledger) { publishPresetsForMealLog() }
        .onChange(of: isSearching) { _, focused in
            guard focused, let scrollProxy else { return }
            // after the keyboard has begun to come up, so the list has its new bottom inset
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                withAnimation(.easeInOut(duration: 0.25)) {
                    scrollProxy.scrollTo(Self.scrollAnchorID, anchor: .top)
                }
            }
        }
    }

    // MARK: - Search

    private var searchRow: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)

            TextField(searchPlaceholder, text: $query)
                .focused($isSearching)
                .textInputAutocapitalization(.sentences)
                .autocorrectionDisabled()
                .submitLabel(.done)
                .onSubmit { isSearching = false }
                .accessibilityLabel(Text("Search presets"))

            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Clear search"))
            } else if isSearching {
                Button("Done") { isSearching = false }
                    .buttonStyle(.borderless)
            }
        }
        .frame(minHeight: rowHeight)
        .contentShape(Rectangle())
        .onTapGesture { isSearching = true }
    }

    private var searchPlaceholder: String {
        if let savedName {
            return String(localized: "Saved “\(savedName)”", comment: "Placeholder after a meal preset was saved from the form")
        }
        return String(localized: "Search presets", comment: "Placeholder of the meal preset search on the Treatments form")
    }

    private var dropdown: some View {
        let results = matches
        let showsSaveRow = canSaveQueryAsPreset
        let showsHint = results.isEmpty && !showsSaveRow
        // the hint wraps to two lines; every other row is one
        let rows = results.count + (showsSaveRow ? 1 : 0) + (showsHint ? 2 : 0)
        let height = CGFloat(min(rows, Self.visibleRows)) * (rowHeight + 1)

        return ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if showsHint {
                    hintRow
                }
                ForEach(results, id: \.objectID) { preset in
                    resultRow(preset)
                    Divider()
                }
                if showsSaveRow {
                    saveRow
                }
            }
        }
        .frame(height: height)
        .scrollBounceBehavior(.basedOnSize)
    }

    private var hintRow: some View {
        Text(hintText)
            .font(.footnote)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, minHeight: 2 * (rowHeight + 1), alignment: .leading)
    }

    private var hintText: String {
        if presets.isEmpty, trimmedQuery.isEmpty {
            return String(
                localized: "No presets yet. Enter the carbs, then type a name here to save them as a preset.",
                comment: "Meal preset search on the Treatments form, when no preset exists"
            )
        }
        return String(
            localized: "No preset matches. Type the carbs to save “\(trimmedQuery)” as a new preset.",
            comment: "Meal preset search on the Treatments form, when nothing matches and the form is empty"
        )
    }

    private func resultRow(_ preset: MealPresetStored) -> some View {
        Button {
            add(preset)
        } label: {
            HStack {
                Text(preset.dish ?? "")
                    .lineLimit(1)
                Spacer()
                Text(summary(nutrients(of: preset)))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                if let count = ledger.count(of: ledgerID(of: preset)) {
                    Text(verbatim: "×\(count)")
                        .font(.footnote.monospacedDigit())
                        .foregroundStyle(.blue)
                }
            }
            .frame(height: rowHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint(Text("Adds one serving."))
    }

    private var saveRow: some View {
        Button {
            saveQueryAsPreset()
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "plus.circle.fill")
                    .foregroundStyle(.blue)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Save “\(trimmedQuery)” as a preset")
                        .lineLimit(1)
                    Text(summary(handTypedNutrients))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            .frame(height: rowHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Servings

    private func servingRow(_ item: MealPresetLedger.Item) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name)
                    .lineLimit(1)
                Text(summary(item.serving * item.count))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Spacer()

            Button {
                apply(ledger.decrement(id: item.id))
            } label: {
                Image(systemName: "minus.circle")
            }
            .disabled(item.count <= 1)
            .accessibilityLabel(Text("One serving less"))

            Text(verbatim: "\(item.count)")
                .monospacedDigit()
                .frame(minWidth: 22)
                .accessibilityLabel(Text("\(item.count) servings"))

            Button {
                apply(ledger.increment(id: item.id))
            } label: {
                Image(systemName: "plus.circle")
            }
            .disabled(item.count >= MealPresetLedger.maxServings)
            .accessibilityLabel(Text("One serving more"))

            Button {
                apply(ledger.remove(id: item.id))
            } label: {
                Image(systemName: "trash")
                    .foregroundStyle(.secondary)
            }
            .padding(.leading, 4)
            .accessibilityLabel(Text("Remove \(item.name)"))
        }
        .buttonStyle(.borderless)
        .tint(.blue)
        .frame(minHeight: rowHeight)
    }

    // MARK: - Actions

    private func add(_ preset: MealPresetStored) {
        let delta = ledger.add(id: ledgerID(of: preset), name: preset.dish ?? "", serving: nutrients(of: preset))
        apply(delta)
        query = ""
        isSearching = false
    }

    /// Writes a change of servings into the form; fat and protein only while they are entered at all.
    private func apply(_ delta: MealPresetLedger.Nutrients?) {
        guard let delta else { return }
        state.carbs = max(0, state.carbs + delta.carbs)
        if state.useFPUconversion {
            state.fat = max(0, state.fat + delta.fat)
            state.protein = max(0, state.protein + delta.protein)
        }
    }

    /// Saves what was typed by hand as a preset and lists it at one serving; the form already holds it.
    private func saveQueryAsPreset() {
        let name = trimmedQuery
        let serving = handTypedNutrients
        let preset = MealPresetStored(context: moc)
        preset.dish = name
        preset.carbs = serving.carbs as NSDecimalNumber
        preset.fat = serving.fat as NSDecimalNumber
        preset.protein = serving.protein as NSDecimalNumber

        do {
            try moc.save()
        } catch {
            moc.rollback()
            warning(.treatments, "Saving meal preset from the form failed", error: error)
            return
        }

        ledger.adopt(id: ledgerID(of: preset), name: name, serving: serving)
        query = ""
        isSearching = false
        savedName = name
        Task {
            try? await Task.sleep(for: .seconds(3))
            if savedName == name { savedName = nil }
        }
    }

    // MARK: - Helpers

    /// The names and counts go into the text handed to the meal log shortcut, if one is set.
    private func publishPresetsForMealLog() {
        MealLogShortcut.presetItems = ledger.items.map { MealLogShortcut.Item(name: $0.name, count: $0.count) }
    }

    private func ledgerID(of preset: MealPresetStored) -> String {
        preset.objectID.uriRepresentation().absoluteString
    }

    private func nutrients(of preset: MealPresetStored) -> MealPresetLedger.Nutrients {
        MealPresetLedger.Nutrients(
            carbs: (preset.carbs ?? 0) as Decimal,
            fat: (preset.fat ?? 0) as Decimal,
            protein: (preset.protein ?? 0) as Decimal
        )
    }

    /// "45 g", or with fat and protein "45 g · F 10 · P 12" while they are entered.
    private func summary(_ nutrients: MealPresetLedger.Nutrients) -> String {
        let grams = String(localized: "g", comment: "Units for carbs")
        var parts = ["\(format(nutrients.carbs)) \(grams)"]
        if state.useFPUconversion {
            parts.append(String(localized: "F \(format(nutrients.fat))", comment: "Fat, abbreviated, in a meal preset summary"))
            parts
                .append(String(
                    localized: "P \(format(nutrients.protein))",
                    comment: "Protein, abbreviated, in a meal preset summary"
                ))
        }
        return parts.joined(separator: " · ")
    }

    private func format(_ value: Decimal) -> String {
        value.formatted(.number.precision(.fractionLength(0 ... 1)))
    }
}
