import SwiftUI
import UIKit

struct SettingsView: View {
    @EnvironmentObject private var settingsStore: SettingsStore
    @EnvironmentObject private var progressStore: ProgressStore
    @EnvironmentObject private var entitlements: EntitlementStore
    @State private var isPaywallPresented = false

    var imageStore: StoryImageStore? = nil
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var isResetConfirmationPresented = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("Background music", isOn: $settingsStore.musicEnabled)
                    Toggle("Sound effects", isOn: $settingsStore.soundEnabled)
                    Toggle("Haptic feedback", isOn: $settingsStore.hapticsEnabled)
                    Toggle("Reduce motion", isOn: $settingsStore.reduceMotion)
                } header: {
                    Text("Gameplay")
                } footer: {
                    Text("A soft melody loops while you solve a puzzle.")
                }

                Section {
                    Button {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            openURL(url)
                        }
                    } label: {
                        LabeledContent("Language") {
                            Text(currentLanguageName)
                        }
                    }
                    .foregroundStyle(.primary)
                } header: {
                    Text("Language")
                } footer: {
                    Text("Puzzle Tales follows your device language. To use a different language for this app only, change it in Settings.")
                }

                Section("Stories") {
                    if entitlements.hasSupporterEdition {
                        LabeledContent("Supporter Edition") {
                            Label("Unlocked", systemImage: "checkmark.circle.fill")
                                .foregroundStyle(.green)
                        }
                    } else if entitlements.hasCompleteEdition {
                        LabeledContent("Complete Edition") {
                            Label("Unlocked", systemImage: "checkmark.circle.fill")
                                .foregroundStyle(.green)
                        }
                    } else {
                        Button("Unlock Stories") {
                            isPaywallPresented = true
                        }
                    }
                    if entitlements.hasSupporterEdition, let imageStore {
                        NavigationLink {
                            SupporterView(imageStore: imageStore)
                        } label: {
                            Label("Supporter Wallpapers & Credits", systemImage: "heart.fill")
                        }
                    } else if !entitlements.hasSupporterEdition {
                        Button {
                            isPaywallPresented = true
                        } label: {
                            Label("Supporter Wallpapers & Credits", systemImage: "lock.fill")
                        }
                        .foregroundStyle(.primary)
                    }
                    Button("Restore Purchases") {
                        Task { await entitlements.restorePurchases() }
                    }
                }

                Section("Progress") {
                    Button("Reset all progress", role: .destructive) {
                        isResetConfirmationPresented = true
                    }
                }

                Section("About") {
                    LabeledContent("Version", value: appVersion)
                    Text("A cozy story puzzle game designed for offline play.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Link(destination: officialWebsiteURL) {
                        HStack(spacing: 12) {
                            Image(systemName: "globe")
                                .font(.title3)
                                .foregroundStyle(.white)
                                .frame(width: 40, height: 40)
                                .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 9))
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Official Website")
                                    .foregroundStyle(.primary)
                                Text("puzzle.woodyyan.com")
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "arrow.up.right")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .accessibilityIdentifier("settings.officialWebsite")
                }

                Section("More Apps") {
                    Link(destination: buttonIslandsURL) {
                        HStack(spacing: 12) {
                            Image(systemName: "bubble.left.and.bubble.right.fill")
                                .font(.title3)
                                .foregroundStyle(.white)
                                .frame(width: 40, height: 40)
                                .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 9))
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Button Islands: AI Group Chat")
                                    .foregroundStyle(.primary)
                                Text("Direct a cast of AI characters in a group-chat theater.")
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "arrow.up.right")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .appScreenBackground()
            .navigationTitle("Settings")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
            .sheet(isPresented: $isPaywallPresented) {
                PaywallView()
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

    /// Official site, in the language the app is currently displayed in.
    private var officialWebsiteURL: URL {
        let path: String
        switch Bundle.main.preferredLocalizations.first {
        case "zh-Hans": path = "zh/"
        case "zh-Hant": path = "zh-tw/"
        case "ja": path = "ja/"
        case "ko": path = "ko/"
        default: path = ""
        }
        return URL(string: "https://puzzle.woodyyan.com/\(path)")!
    }

    private var buttonIslandsURL: URL {
        URL(string: "https://apps.apple.com/app/id6749531309")!
    }

    private var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
    }

    /// The language the app is currently displayed in, named in that language.
    private var currentLanguageName: String {
        let code = Bundle.main.preferredLocalizations.first ?? "en"
        let locale = Locale(identifier: code)
        return locale.localizedString(forIdentifier: code)?.localizedCapitalized ?? code
    }
}