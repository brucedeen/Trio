import SwiftUI

/// Settings › Bolus Calculator: the name of the shortcut a saved meal is handed to, empty for none.
/// Kept in UserDefaults, outside TrioSettings, so upstream's settings schema is untouched.
struct MealLogShortcutSettingSection: View {
    @AppStorage(MealLogShortcut.shortcutNameKey) private var shortcutName = ""
    @FocusState private var isEditing: Bool

    var body: some View {
        Section(
            header: Text("Meal Log Shortcut"),
            footer: Text(
                "After a meal is saved, Trio runs this shortcut with the meal as text, for example “Pizza slice ×2: 65 g carbs, 10 g fat”. Make a shortcut with that name whose action is your food tracker's Log Meal, and set its meal field to Shortcut Input (otherwise it asks for the meal). Leave empty to turn this off."
            )
        ) {
            HStack {
                Text("Shortcut")
                Spacer()
                TextField("None", text: $shortcutName)
                    .multilineTextAlignment(.trailing)
                    .textInputAutocapitalization(.words)
                    .autocorrectionDisabled()
                    .submitLabel(.done)
                    .focused($isEditing)
                    .onSubmit { isEditing = false }
            }

            Button {
                isEditing = false
                MealLogShortcut.send(
                    MealLogShortcut.text(
                        items: [MealLogShortcut.Item(name: "Test meal from Trio", count: 1)],
                        carbs: 1,
                        fat: 0,
                        protein: 0,
                        note: ""
                    )
                )
            } label: {
                Text("Send a Test Meal")
            }
            .disabled(shortcutName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .listRowBackground(Color.chart)
    }
}
