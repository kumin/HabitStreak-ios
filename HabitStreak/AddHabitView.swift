import SwiftUI
import HabitKit

struct AddHabitView: View {
    let store: HabitStore
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var emoji = "✅"
    /// True while the create request is on its way; stops a second tap from adding the habit twice.
    @State private var saving = false
    /// The server's reason when it says no (for example a name that's too long).
    @State private var errorText: String?

    private let emojis = ["✅", "💧", "🏃", "📚", "🧘", "🥗", "😴", "🦷", "💪", "✍️", "🎸", "🌱", "🚶", "💊", "🧹", "📵"]

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("e.g. Drink 8 glasses of water", text: $name)
                        .onSubmit(save)
                } header: {
                    Text("Habit")
                } footer: {
                    if let errorText {
                        Text(errorText)
                            .foregroundStyle(.red)
                    }
                }

                Section("Icon") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 8), spacing: 12) {
                        ForEach(emojis, id: \.self) { option in
                            Text(option)
                                .font(.title2)
                                .frame(width: 36, height: 36)
                                .background(
                                    Circle().fill(option == emoji ? Color.accentColor.opacity(0.25) : .clear)
                                )
                                .onTapGesture { emoji = option }
                                .accessibilityAddTraits(option == emoji ? [.isButton, .isSelected] : .isButton)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
            .navigationTitle("New habit")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if saving {
                        ProgressView()
                    } else {
                        Button("Add", action: save)
                            .disabled(!HabitStore.isValidName(name))
                    }
                }
            }
            .interactiveDismissDisabled(saving)
        }
    }

    private func save() {
        guard HabitStore.isValidName(name), !saving else { return }
        saving = true
        errorText = nil
        Task {
            defer { saving = false }
            do {
                try await store.add(name: name, emoji: emoji)
                dismiss()
            } catch {
                errorText = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            }
        }
    }
}
