import SwiftUI

struct SettingsView: View {
    @Environment(DecisionStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @AppStorage(PhotoImages.allowICloudKey) private var allowICloud = false
    @AppStorage("continuous") private var continuous = false
    @State private var confirmReset = false

    private var version: String {
        let v = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let b = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
        return "\(v) (\(b))"
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("Continuous mode", isOn: $continuous)
                } footer: {
                    Text("Keeps going into the next month.")
                }

                Section {
                    Toggle("Download from iCloud", isOn: $allowICloud)
                } footer: {
                    Text("For photos stored only in iCloud.")
                }

                Section {
                    Button("Reset all progress", role: .destructive) {
                        confirmReset = true
                    }
                }

                Section {
                    LabeledContent("Version", value: version)
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .confirmationDialog("Reset all progress?", isPresented: $confirmReset, titleVisibility: .visible) {
                Button("Reset", role: .destructive) { store.resetAll() }
            } message: {
                Text("Every month starts over. Your photos aren't changed.")
            }
        }
        .tint(Theme.accent)
    }
}
