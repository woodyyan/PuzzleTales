import SwiftUI

/// Supporter Edition perks: an exclusive wallpaper gallery and the
/// credits page. The supporter's name shows in the credits as soon as
/// they type it (stored on device); sending it by email adds it to the
/// public credits list in a future version.
struct SupporterView: View {
    @Environment(\.openURL) private var openURL
    @AppStorage("puzzle-tales.supporterName") private var supporterName = ""
    @State private var selectedWallpaper: Wallpaper?
    @State private var savedWallpaperID: String?

    let imageStore: StoryImageStore

    /// Names collected by email, published with each version.
    static let publicCredits: [String] = []

    struct Wallpaper: Identifiable {
        let id: String
        let imagePath: String
        let isExclusive: Bool
    }

    private var wallpapers: [Wallpaper] {
        var items: [Wallpaper] = [
            Wallpaper(id: "sky-exclusive", imagePath: "GameContent/Images/wallpapers/sky-exclusive.webp", isExclusive: true),
            Wallpaper(id: "seapost-exclusive", imagePath: "GameContent/Images/wallpapers/seapost-exclusive.webp", isExclusive: true),
            Wallpaper(id: "redpanda-exclusive", imagePath: "GameContent/Images/wallpapers/redpanda-exclusive.webp", isExclusive: true),
        ]
        for picture in BigPictureRepository.load() {
            items.append(Wallpaper(id: "bigpicture-\(picture.id)", imagePath: picture.fullImage, isExclusive: false))
        }
        let featured = ["sky", "cat", "mill", "whale", "underglow", "hood", "balloon", "summertrain"]
        if let stories = try? StoryRepository().loadStories() {
            for id in featured {
                if let story = stories.first(where: { $0.id == id }) {
                    items.append(Wallpaper(id: "story-\(id)", imagePath: story.coverImage, isExclusive: false))
                }
            }
        }
        return items
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                wallpaperSection
                creditsSection
            }
            .padding(20)
        }
        .scrollContentBackground(.hidden)
        .appScreenBackground()
        .navigationTitle("Supporter")
        .navigationBarTitleDisplayMode(.inline)
        .fullScreenCover(item: $selectedWallpaper) { wallpaper in
            wallpaperPreview(wallpaper)
        }
    }

    private var wallpaperSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Exclusive Wallpapers")
                .font(.title3.weight(.semibold))
            Text("Tap a picture to preview it, then save it to your photos.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            LazyVGrid(
                columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3),
                spacing: 10
            ) {
                ForEach(wallpapers) { wallpaper in
                    Button {
                        selectedWallpaper = wallpaper
                    } label: {
                        ZStack(alignment: .topLeading) {
                            if let image = imageStore.image(named: wallpaper.imagePath) {
                                Image(uiImage: image)
                                    .resizable()
                                    .scaledToFill()
                                    .frame(height: 170)
                                    .frame(maxWidth: .infinity)
                                    .clipped()
                            } else {
                                Color.secondary.opacity(0.12)
                                    .frame(height: 170)
                            }
                            if wallpaper.isExclusive {
                                Text("Exclusive")
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 3)
                                    .background(Color.accentColor.opacity(0.92), in: Capsule())
                                    .padding(6)
                            }
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("supporter.wallpaper.\(wallpaper.id)")
                }
            }
        }
    }

    private var creditsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Credits")
                .font(.title3.weight(.semibold))
            Text("Thank you for supporting an indie developer. Your name appears in the credits right away; send it by email and it will join the public list in a future version.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            TextField("Your name", text: $supporterName)
                .textFieldStyle(.roundedBorder)
                .autocorrectionDisabled()
                .accessibilityIdentifier("supporter.name")
            VStack(alignment: .leading, spacing: 6) {
                Text("Special Thanks")
                    .font(.headline)
                if !supporterName.trimmingCharacters(in: .whitespaces).isEmpty {
                    Text(verbatim: supporterName)
                }
                ForEach(Self.publicCredits, id: \.self) { name in
                    Text(verbatim: name)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.appCard, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            Button {
                sendCreditsEmail()
            } label: {
                Label("Email My Name for the Public Credits", systemImage: "envelope")
                    .font(.subheadline.weight(.semibold))
            }
            .disabled(supporterName.trimmingCharacters(in: .whitespaces).isEmpty)
            .accessibilityIdentifier("supporter.email")
        }
    }

    private func wallpaperPreview(_ wallpaper: Wallpaper) -> some View {
        ZStack(alignment: .bottom) {
            Color.black.ignoresSafeArea()
            if let image = imageStore.image(named: wallpaper.imagePath) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            HStack(spacing: 12) {
                Button {
                    selectedWallpaper = nil
                } label: {
                    Text("Close")
                        .font(.headline)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 10)
                }
                .buttonStyle(.bordered)
                Button {
                    save(wallpaper)
                } label: {
                    Label(
                        savedWallpaperID == wallpaper.id ? "Saved to Photos" : "Save to Photos",
                        systemImage: savedWallpaperID == wallpaper.id ? "checkmark" : "square.and.arrow.down"
                    )
                    .font(.headline)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("supporter.wallpaper.save")
            }
            .padding(.bottom, 24)
        }
    }

    private func save(_ wallpaper: Wallpaper) {
        guard let image = imageStore.image(named: wallpaper.imagePath) else { return }
        Task {
            if (try? await PhotoLibrarySaver.save(image)) != nil {
                savedWallpaperID = wallpaper.id
            }
        }
    }

    private func sendCreditsEmail() {
        let name = supporterName.trimmingCharacters(in: .whitespaces)
        var components = URLComponents()
        components.scheme = "mailto"
        components.path = "easystudio@outlook.com"
        components.queryItems = [
            URLQueryItem(name: "subject", value: "Puzzle Tales Supporter Credits"),
            URLQueryItem(
                name: "body",
                value: "Please add my name to the Puzzle Tales supporter credits: \(name)"
            ),
        ]
        if let url = components.url {
            openURL(url)
        }
    }
}
