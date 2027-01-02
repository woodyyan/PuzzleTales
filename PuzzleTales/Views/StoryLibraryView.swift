import SwiftUI

struct StoryLibraryView: View {
    @StateObject private var viewModel: LibraryViewModel
    @EnvironmentObject private var progressStore: ProgressStore
    @EnvironmentObject private var settingsStore: SettingsStore
    @EnvironmentObject private var entitlements: EntitlementStore
    @State private var paywallLockedTitle: String?
    @State private var isPaywallPresented = false
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var colorScheme

    private var palette: CinemaPalette { CinemaPalette(colorScheme: colorScheme) }

    private var heroStory: Story? { viewModel.heroStory }

    /// Keep the strip separate from the Hero and ignore stale completed
    /// cards in the session-frozen sections.
    private var continueStory: Story? {
        guard settingsStore.librarySortMode == .default,
              let section = viewModel.sections.first(where: { $0.kind == .ongoing }) else { return nil }
        return section.storyIDs.compactMap { viewModel.story(withID: $0) }.first {
            $0.id != heroStory?.id
                && viewModel.sectionKind(for: $0) == .ongoing
                && entitlements.isUnlocked(storyID: $0.id)
        }
    }
    @State private var isSettingsPresented = false

    let imageStore: StoryImageStore

    init(imageStore: StoryImageStore, progressStore: ProgressStore) {
        self.imageStore = imageStore
        _viewModel = StateObject(wrappedValue: LibraryViewModel(progressStore: progressStore))
    }

    var body: some View {
        GeometryReader { proxy in
            let layout = LibraryLayout.make(
                availableWidth: proxy.size.width,
                height: proxy.size.height,
                viewMode: settingsStore.libraryViewMode
            )

            NavigationStack {
                Group {
                    if let loadError = viewModel.loadError {
                        ContentUnavailableView(
                            "Stories Unavailable",
                            systemImage: "exclamationmark.triangle",
                            description: Text(loadError)
                        )
                    } else {
                        ScrollView {
                            VStack(alignment: .leading, spacing: 22) {
                                BrandHeader(palette: palette)
                                if let heroStory {
                                    HeroCard(
                                        story: heroStory,
                                        progressKind: viewModel.sectionKind(for: heroStory),
                                        completedCount: progressStore.completedCount(in: heroStory),
                                        isLatest: heroStory.id == viewModel.stories.last?.id,
                                        isLocked: !entitlements.isUnlocked(storyID: heroStory.id),
                                        imageStore: imageStore,
                                        palette: palette
                                    )
                                }
                                if let continueStory {
                                    ContinueExploringCard(
                                        story: continueStory,
                                        completedCount: progressStore.completedCount(in: continueStory),
                                        imageStore: imageStore,
                                        palette: palette
                                    )
                                }
                                // One lazy container only. Nesting a LazyVGrid inside
                                // a LazyVStack makes the scroll content height change
                                // while scrolling and bounces the user back.
                                LibraryGrid(
                                    sections: viewModel.sections,
                                    layout: layout,
                                    viewModel: viewModel,
                                    imageStore: imageStore,
                                    palette: palette,
                                    onLockedTap: { title in
                                        paywallLockedTitle = title
                                        isPaywallPresented = true
                                    }
                                )
                            }
                            .padding(.horizontal, layout.horizontalPadding)
                            .padding(.vertical, 12)
                        }
                        .scrollContentBackground(.hidden)
                    }
                }
                .background(palette.background.ignoresSafeArea())
                .navigationTitle("")
                .navigationBarTitleDisplayMode(.inline)
                // Value-based navigation keeps the open story stable when
                // finishing a puzzle changes the Hero or Continue card.
                .navigationDestination(for: Story.self) { story in
                    StoryDetailView(story: story, imageStore: imageStore)
                }
                .toolbarBackground(palette.background, for: .navigationBar)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Menu {
                            Section("Sorting") {
                                Picker("Sorting", selection: $settingsStore.librarySortMode) {
                                    ForEach(LibrarySortMode.allCases) { mode in
                                        Text(mode.title).tag(mode)
                                    }
                                }
                            }
                            Section("Display") {
                                Picker("Display", selection: $settingsStore.libraryViewMode) {
                                    ForEach(LibraryViewMode.allCases.filter { $0 != .single || layout.allowsSingleColumn }) { mode in
                                        Text(mode.title).tag(mode)
                                    }
                                }
                                if !layout.allowsSingleColumn {
                                    Text("Wide screens need at least two columns.")
                                }
                            }
                        } label: {
                            Image(systemName: "arrow.up.arrow.down")
                        }
                        .accessibilityLabel("Sort & Display")
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            isSettingsPresented = true
                        } label: {
                            Image(systemName: "gearshape")
                        }
                        .accessibilityLabel("Settings")
                    }
                }
                .sheet(isPresented: $isSettingsPresented) {
                    SettingsView(imageStore: imageStore)
                        .presentationDetents([.large])
                }
                .sheet(isPresented: $isPaywallPresented) {
                    PaywallView(lockedTitle: paywallLockedTitle)
                }
            }
            .task {
                viewModel.prioritizesFreeStories = !entitlements.hasCompleteEdition
                    && !entitlements.isGrandfathered
                viewModel.apply(sort: settingsStore.librarySortMode)
                viewModel.load()
                SoundService.shared.prepareBackgroundMusic()
            }
            .onChange(of: settingsStore.librarySortMode) { _, mode in
                viewModel.apply(sort: mode)
            }
            .onChange(of: entitlements.hasCompleteEdition) { _, hasComplete in
                viewModel.prioritizesFreeStories = !hasComplete
                    && !entitlements.isGrandfathered
            }
            // Only a cold start or a return from background may reshuffle cards.
            // Display mode changes only recompute `LibraryLayout` in body.
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { viewModel.recompute() }
            }
        }
    }
}

private struct LibrarySectionHeader: View {
    let section: StorySection
    let layout: LibraryLayout
    let palette: CinemaPalette

    var body: some View {
        HStack(spacing: 14) {
            Text(section.kind.title)
                .font(.system(layout.isCompact ? .title3 : .title2, design: .serif).weight(.semibold))
                .foregroundStyle(palette.foreground)
            Rectangle()
                .fill(palette.gold.opacity(0.55))
                .frame(height: 1)
        }
        .padding(.vertical, layout.isCompact ? 6 : 8)
        .background(palette.background.opacity(0.96))
        .accessibilityAddTraits(.isHeader)
    }
}

private struct LibraryGrid: View {
    @EnvironmentObject private var progressStore: ProgressStore
    @EnvironmentObject private var entitlements: EntitlementStore

    let sections: [StorySection]
    let layout: LibraryLayout
    let viewModel: LibraryViewModel
    let imageStore: StoryImageStore
    let palette: CinemaPalette
    var onLockedTap: (String) -> Void = { _ in }

    /// One card in a section, story or big picture. Both sort by the
    /// same rules; only the gameplay (and the gold badge) differs.
    private enum Item: Identifiable {
        case story(Story)
        case bigPicture(BigPicture)

        var id: String {
            switch self {
            case .story(let story): return "story-\(story.id)"
            case .bigPicture(let picture): return "bigpicture-\(picture.id)"
            }
        }

        var title: String {
            switch self {
            case .story(let story): return story.title
            case .bigPicture(let picture): return picture.title
            }
        }
    }

    private func items(in section: StorySection) -> [Item] {
        let pictures = section.bigPictureIDs
            .compactMap { viewModel.bigPicture(withID: $0) }
            .map(Item.bigPicture)
        let stories = section.storyIDs
            .compactMap { viewModel.story(withID: $0) }
            .map(Item.story)
        if section.kind == .title {
            return (pictures + stories).sorted {
                $0.title.localizedStandardCompare($1.title) == .orderedAscending
            }
        }
        // Big pictures lead their section, told apart by their badge.
        return pictures + stories
    }

    var body: some View {
        LazyVGrid(
            columns: Array(
                repeating: GridItem(.flexible(), spacing: layout.spacing),
                count: layout.columnCount
            ),
            spacing: layout.rowSpacing,
            pinnedViews: layout.isCompact ? [.sectionHeaders] : []
        ) {
            ForEach(sections) { section in
                Section {
                    ForEach(items(in: section)) { item in
                        switch item {
                        case .bigPicture(let picture):
                            if entitlements.isUnlocked(bigPictureID: picture.id) {
                                NavigationLink {
                                    BigPictureOverviewView(picture: picture, imageStore: imageStore)
                                } label: {
                                    BigPictureCard(
                                        picture: picture,
                                        imageStore: imageStore,
                                        layout: layout,
                                        badge: badge(for: section),
                                        isFree: showsFreeBadge(bigPictureID: picture.id)
                                    )
                                }
                                .buttonStyle(.plain)
                            } else {
                                Button {
                                    onLockedTap(picture.title)
                                } label: {
                                    BigPictureCard(
                                        picture: picture,
                                        imageStore: imageStore,
                                        layout: layout,
                                        badge: badge(for: section),
                                        isLocked: true
                                    )
                                }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("library.locked.\(picture.id)")
                            }
                        case .story(let story):
                            if entitlements.isUnlocked(storyID: story.id) {
                                NavigationLink {
                                    StoryDetailView(story: story, imageStore: imageStore)
                                } label: {
                                    StoryCard(
                                        story: story,
                                        image: imageStore.image(named: story.coverImage),
                                        completedCount: progressStore.completedCount(in: story),
                                        layout: layout,
                                        badge: badge(for: section),
                                        isFree: showsFreeBadge(storyID: story.id)
                                    )
                                }
                                .buttonStyle(.plain)
                            } else {
                                // Locked stories open a preview detail page;
                                // the paywall lives inside it.
                                NavigationLink {
                                    StoryDetailView(story: story, imageStore: imageStore)
                                } label: {
                                    StoryCard(
                                        story: story,
                                        image: imageStore.image(named: story.coverImage),
                                        completedCount: progressStore.completedCount(in: story),
                                        layout: layout,
                                        badge: badge(for: section),
                                        isLocked: true
                                    )
                                }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("library.locked.\(story.id)")
                            }
                        }
                    }
                } header: {
                    LibrarySectionHeader(section: section, layout: layout, palette: palette)
                }
            }
        }
    }

    /// The Free badge only matters to players who still see locks.
    private func showsFreeBadge(storyID: String) -> Bool {
        !entitlements.hasCompleteEdition && !entitlements.isGrandfathered
            && EntitlementStore.freeStoryIDs.contains(storyID)
    }

    private func showsFreeBadge(bigPictureID: String) -> Bool {
        !entitlements.hasCompleteEdition && !entitlements.isGrandfathered
            && EntitlementStore.freeBigPictureIDs.contains(bigPictureID)
    }

    private func badge(for section: StorySection) -> StoryCardBadge? {
        // Ongoing cards sit under the Continue Exploring header already;
        // only completed cards keep a badge (the collected gold frame).
        section.kind == .completed ? .completed : nil
    }
}

private enum StoryCardBadge {
    case ongoing
    case completed

    var title: LocalizedStringKey {
        switch self {
        case .ongoing: return "Continue Exploring"
        case .completed: return "Collected"
        }
    }
}

private struct StoryCard: View {
    let story: Story
    let image: UIImage?
    let completedCount: Int
    let layout: LibraryLayout
    let badge: StoryCardBadge?
    var isLocked: Bool = false
    var isFree: Bool = false

    private var posterHeight: CGFloat { min(layout.columnWidth * 1.5, 460) }
    private var isCompleted: Bool { completedCount >= story.pages.count }
    private var hasHotspot: Bool { story.pages.contains { $0.hotspot != nil } }

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(maxWidth: .infinity)
                    .frame(height: posterHeight)
                    .clipped()
                    // scaledToFill overflows; keep touches inside the frame.
                    .contentShape(Rectangle())
            } else {
                Color.secondary.opacity(0.12)
                    .frame(height: posterHeight)
            }

            LinearGradient(
                colors: [.clear, .black.opacity(0.72)],
                startPoint: .center,
                endPoint: .bottom
            )
            .frame(height: posterHeight)
            .allowsHitTesting(false)

            if isLocked {
                Label("Locked", systemImage: "lock.fill")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Color.black.opacity(0.62), in: Capsule())
                    .padding(layout.isNarrow ? 8 : 10)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            } else if isFree && badge == nil {
                    Label("Free", systemImage: "gift.fill")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(Color.green.opacity(0.92), in: Capsule())
                        .padding(layout.isNarrow ? 8 : 10)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }

            if let badge, !isLocked {
                    Text(badge.title)
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(badge == .completed ? Color.black.opacity(0.6) : Color.accentColor, in: Capsule())
                        .padding(layout.isNarrow ? 8 : 10)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }

            VStack(alignment: .leading, spacing: 4) {
                Text(story.title)
                    .font(.system(layout.isNarrow ? .subheadline : .headline, design: .serif).weight(.semibold))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                if !layout.isNarrow {
                    Text(story.subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.86))
                        .lineLimit(layout.isCompact ? 1 : 2)
                }
                HStack(spacing: 4) {
                    if hasHotspot {
                        Text(verbatim: "✦")
                        Text("Explore")
                        Text(verbatim: "·")
                    }
                    Text("\(story.pages.count) scenes")
                    Spacer()
                    if completedCount > 0 {
                        Text(verbatim: "\(completedCount)/\(story.pages.count)")
                    }
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(CinemaPalette.gold)
            }
            .padding(layout.isNarrow ? 10 : 16)
            .padding(.bottom, 4)

            if completedCount > 0 {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Rectangle().fill(Color.white.opacity(0.35))
                        Rectangle().fill(CinemaPalette.gold)
                            .frame(width: geo.size.width * CGFloat(completedCount) / CGFloat(max(story.pages.count, 1)))
                    }
                }
                .frame(height: 3)
                .allowsHitTesting(false)
            }
        }
        .background(Color.appCard)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(isCompleted ? CinemaPalette.gold.opacity(0.9) : Color.primary.opacity(0.08),
                        lineWidth: isCompleted ? 1.5 : 1)
        }
        .accessibilityElement(children: .combine)
    }
}


/// A big picture in the story list: same card shape as a story, told
/// apart by the gold badge. The cover is a plain centre crop of the
/// full artwork (clock-tower square band), no cloud cover — clouds
/// live on the overview page only.
private struct BigPictureCard: View {
    @EnvironmentObject private var progressStore: ProgressStore

    let picture: BigPicture
    let imageStore: StoryImageStore
    let layout: LibraryLayout
    let badge: StoryCardBadge?
    var isLocked: Bool = false
    var isFree: Bool = false

    private var posterHeight: CGFloat { min(layout.columnWidth * 1.5, 460) }

    var body: some View {
        let completed = progressStore.completedCells(for: picture)
        let isComplete = completed.count >= BigPicture.cellCount
        ZStack(alignment: .bottomLeading) {
            // Full artwork scaled to fill the poster, centre-cropped.
            // No clouds here; clouds live on the overview page only.
            if let image = imageStore.image(named: picture.fullImage) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(maxWidth: .infinity)
                    .frame(height: posterHeight)
                    .clipped()
                    .contentShape(Rectangle())
            } else {
                Color.secondary.opacity(0.12)
                    .frame(height: posterHeight)
            }

            LinearGradient(
                colors: [.clear, .black.opacity(0.72)],
                startPoint: .center,
                endPoint: .bottom
            )
            .frame(height: posterHeight)
            .allowsHitTesting(false)

            Label("Big Picture", systemImage: "sparkles")
                .font(.caption2.weight(.bold))
                .foregroundStyle(.white)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(CinemaPalette.gold.opacity(0.92), in: Capsule())
                .padding(layout.isNarrow ? 8 : 10)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)

            if isLocked {
                Label("Locked", systemImage: "lock.fill")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Color.black.opacity(0.62), in: Capsule())
                    .padding(layout.isNarrow ? 8 : 10)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            } else if isFree && !isComplete {
                Label("Free", systemImage: "gift.fill")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Color.green.opacity(0.92), in: Capsule())
                    .padding(layout.isNarrow ? 8 : 10)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            } else if isComplete {
                Text("Collected")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Color.black.opacity(0.6), in: Capsule())
                    .padding(layout.isNarrow ? 8 : 10)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(picture.title)
                    .font(.system(layout.isNarrow ? .subheadline : .headline, design: .serif).weight(.semibold))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                if !layout.isNarrow {
                    Text(picture.subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.86))
                        .lineLimit(layout.isCompact ? 1 : 2)
                }
                HStack(spacing: 4) {
                    Text("\(BigPicture.cellCount) puzzles")
                    Spacer()
                    if !completed.isEmpty {
                        Text(verbatim: "\(completed.count)/\(BigPicture.cellCount)")
                    }
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(CinemaPalette.gold)
            }
            .padding(layout.isNarrow ? 10 : 16)
            .padding(.bottom, 4)

            if !completed.isEmpty {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Rectangle().fill(Color.white.opacity(0.35))
                        Rectangle().fill(CinemaPalette.gold)
                            .frame(width: geo.size.width * CGFloat(completed.count) / CGFloat(BigPicture.cellCount))
                    }
                }
                .frame(height: 3)
                .allowsHitTesting(false)
            }
        }
        .background(Color.appCard)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(isComplete ? CinemaPalette.gold.opacity(0.9) : Color.primary.opacity(0.08),
                        lineWidth: isComplete ? 1.5 : 1)
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Cinema home (phase 1 + Hero)

/// Home palette follows the system: warm ivory lobby in light,
/// near-black warm cinema in dark. Gold is shared by both.
private struct CinemaPalette {
    static let gold = Color(red: 0.85, green: 0.62, blue: 0.16)
    let background: Color
    let foreground: Color
    let secondary: Color
    var gold: Color { Self.gold }

    init(colorScheme: ColorScheme) {
        if colorScheme == .dark {
            background = Color(red: 0.055, green: 0.05, blue: 0.043)
            foreground = Color(red: 0.96, green: 0.93, blue: 0.87)
            secondary = Color.white.opacity(0.62)
        } else {
            background = Color(red: 0.961, green: 0.937, blue: 0.890)
            foreground = Color(red: 0.16, green: 0.13, blue: 0.10)
            secondary = Color.black.opacity(0.55)
        }
    }
}

private struct BrandHeader: View {
    let palette: CinemaPalette

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: "PUZZLE TALES")
                .font(.title2.weight(.bold))
                .tracking(4)
                .foregroundStyle(palette.foreground)
            Text("A movie you piece together")
                .font(.system(.subheadline, design: .serif))
                .foregroundStyle(palette.gold)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

private struct HeroCard: View {
    let story: Story
    let progressKind: StorySectionKind
    let completedCount: Int
    let isLatest: Bool
    let isLocked: Bool
    let imageStore: StoryImageStore
    let palette: CinemaPalette

    private var badgeTitle: LocalizedStringKey {
        switch progressKind {
        case .completed: return "Collected"
        case .ongoing: return "In Progress"
        default: return isLatest ? "New Story" : "Recommended Story"
        }
    }

    private var actionTitle: LocalizedStringKey {
        if isLocked { return "Preview Story" }
        switch progressKind {
        case .completed: return "Story Collection"
        case .ongoing: return "Continue Exploring"
        default: return "Start Exploring"
        }
    }

    private var actionIcon: String {
        if isLocked { return "lock.fill" }
        return progressKind == .completed ? "book.fill" : "play.fill"
    }

    var body: some View {
        NavigationLink(value: story) {
            ZStack(alignment: .bottomLeading) {
                if let image = imageStore.image(named: story.coverImage) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(maxWidth: .infinity)
                        .frame(height: 400)
                        .clipped()
                        .contentShape(Rectangle())
                } else {
                    Color.secondary.opacity(0.12).frame(height: 400)
                }

                LinearGradient(
                    colors: [.clear, .black.opacity(0.78)],
                    startPoint: .center,
                    endPoint: .bottom
                )
                .frame(height: 400)
                .allowsHitTesting(false)

                Text(badgeTitle)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.black.opacity(0.85))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(palette.gold.opacity(0.95), in: Capsule())
                    .padding(14)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

                VStack(alignment: .leading, spacing: 6) {
                    Text(story.title)
                        .font(.system(.title, design: .serif).weight(.bold))
                        .foregroundStyle(.white)
                        // Prefer natural wrapping, then scale long localized titles
                        // within the available width instead of truncating at two lines.
                        .lineLimit(3)
                        .minimumScaleFactor(0.75)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .layoutPriority(1)
                    HStack(alignment: .bottom, spacing: 12) {
                        HStack(spacing: 4) {
                            if story.pages.contains(where: { $0.hotspot != nil }) {
                                Text(verbatim: "✦")
                                Text("Explore")
                                Text(verbatim: "·")
                            }
                            if progressKind == .ongoing || progressKind == .completed {
                                Text(verbatim: "\(completedCount)/\(story.pages.count)")
                            } else {
                                Text("\(story.pages.count) scenes")
                            }
                        }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.9))

                        Spacer()

                        Label(actionTitle, systemImage: actionIcon)
                            .font(.subheadline.weight(.bold))
                            .lineLimit(2)
                            .minimumScaleFactor(0.8)
                            .multilineTextAlignment(.center)
                            .foregroundStyle(.black.opacity(0.88))
                            .padding(.horizontal, 18)
                            .padding(.vertical, 11)
                            .background(Color.white.opacity(0.96), in: Capsule())
                    }
                }
                .padding(18)
            }
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(palette.gold.opacity(0.45), lineWidth: 1)
            }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("library.hero.\(story.id)")
    }
}

private struct ContinueExploringCard: View {
    let story: Story
    let completedCount: Int
    let imageStore: StoryImageStore
    let palette: CinemaPalette

    private var nextScene: Int { min(completedCount + 1, story.pages.count) }
    private var nextImageName: String {
        guard !story.pages.isEmpty else { return story.coverImage }
        return story.pages[min(completedCount, story.pages.count - 1)].imageName
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 14) {
                Text("Continue Exploring")
                    .font(.system(.title3, design: .serif).weight(.semibold))
                    .foregroundStyle(palette.foreground)
                Rectangle()
                    .fill(palette.gold.opacity(0.55))
                    .frame(height: 1)
            }

            NavigationLink(value: story) {
                ZStack(alignment: .bottomLeading) {
                    if let image = imageStore.image(named: nextImageName) {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                            .frame(maxWidth: .infinity)
                            .frame(height: 170)
                            .clipped()
                            .contentShape(Rectangle())
                    } else {
                        Color.secondary.opacity(0.12).frame(height: 170)
                    }

                    LinearGradient(
                        colors: [.clear, .black.opacity(0.72)],
                        startPoint: .center,
                        endPoint: .bottom
                    )
                    .frame(height: 170)
                    .allowsHitTesting(false)

                    HStack(alignment: .bottom, spacing: 12) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(story.title)
                                .font(.system(.headline, design: .serif).weight(.semibold))
                                .foregroundStyle(.white)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                            Text("Next · Scene \(nextScene)")
                                .font(.subheadline)
                                .foregroundStyle(.white.opacity(0.88))
                        }
                        Spacer()
                        Image(systemName: "play.fill")
                            .font(.headline)
                            .foregroundStyle(.black.opacity(0.88))
                            .frame(width: 48, height: 48)
                            .background(Color.white.opacity(0.96), in: Circle())
                    }
                    .padding(16)
                    .padding(.bottom, 4)

                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Rectangle().fill(Color.white.opacity(0.35))
                            Rectangle().fill(palette.gold)
                                .frame(width: geo.size.width * CGFloat(completedCount) / CGFloat(max(story.pages.count, 1)))
                        }
                    }
                    .frame(height: 3)
                    .allowsHitTesting(false)
                }
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("library.continue.\(story.id)")
        }
    }
}
