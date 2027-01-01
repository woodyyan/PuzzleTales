import SwiftUI
import UIKit

struct SettingsView: View {
    @EnvironmentObject private var settingsStore: SettingsStore
    @EnvironmentObject private var progressStore: ProgressStore
    @EnvironmentObject private var entitlements: EntitlementStore
    @State private var isPaywallPresented = false

    var imageStore: StoryImageStore? = nil
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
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
                .listRowBackground(rowBackground)
                .listRowSeparatorTint(separatorColor)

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
                .listRowBackground(rowBackground)
                .listRowSeparatorTint(separatorColor)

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
                .listRowBackground(rowBackground)
                .listRowSeparatorTint(separatorColor)

                Section("Progress") {
                    Button("Reset all progress", role: .destructive) {
                        isResetConfirmationPresented = true
                    }
                }
                .listRowBackground(rowBackground)
                .listRowSeparatorTint(separatorColor)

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
                .listRowBackground(rowBackground)
                .listRowSeparatorTint(separatorColor)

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
                .listRowBackground(rowBackground)
                .listRowSeparatorTint(separatorColor)
            }
            .scrollContentBackground(.hidden)
            .background(pageBackground.ignoresSafeArea())
            .toolbarBackground(pageBackground, for: .navigationBar)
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

    // Cinema lobby palette, matching the home screen: warm ivory in
    // light (no pure-white rows), near-black warm cinema in dark.
    private var pageBackground: Color {
        colorScheme == .dark
            ? Color(red: 0.055, green: 0.05, blue: 0.043)
            : Color(red: 0.961, green: 0.937, blue: 0.890)
    }

    private var rowBackground: Color {
        colorScheme == .dark
            ? Color(red: 0.13, green: 0.115, blue: 0.10)
            : Color(red: 0.992, green: 0.980, blue: 0.953)
    }

    private var separatorColor: Color {
        colorScheme == .dark
            ? Color.white.opacity(0.10)
            : Color(red: 0.85, green: 0.62, blue: 0.16).opacity(0.22)
    }

    /// Official site, in the language the app is currently displayed in.
    private var officialWebsiteURL: URL {
        let path: String
        switch Bundle.main.preferredLocalizations.first {
        case "zh-Hans": path = "zh/"
        case "zh-Hant": path = "zh-tw/"
        case "ja": path = "ja/"
        case "ko": path = "ko/"
        case "de": path = "" // No German site yet; fall back to the English site.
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