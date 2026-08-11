import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var settingsStore: SettingsStore
    @EnvironmentObject private var progressStore: ProgressStore
    @Environment(\.dismiss) private var dismiss
    @State private var isResetConfirmationPresented = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Gameplay") {
                    Toggle("Haptic feedback", isOn: $settingsStore.hapticsEnabled)
                    Toggle("Reduce motion", isOn: $settingsStore.reduceMotion)
                }

                Section("Progress") {
                    Button("Reset all progress", role: .destructive) {
                        isResetConfirmationPresented = true
                    }
                }

                Section("About") {
                    LabeledContent("Version", value: "0.1.0")
                    Text("A cozy story puzzle game designed for offline play.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Settings")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
            .confirmationDialog(
                "Reset all puzzle progress?",
                isPresented: $isResetConfirmationPresented,
                titleVisibility: .visible
            ) {
                Button("Reset Progress", role: .destructive) {
                    progressStore.resetAll()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Completed puzzles and stars will be removed from this device.")
            }
        }
    }
}
