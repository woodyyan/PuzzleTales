import SwiftUI

struct StoryLibraryView: View {
    @StateObject private var viewModel: LibraryViewModel
    @EnvironmentObject private var progressStore: ProgressStore
    @EnvironmentObject private var settingsStore: SettingsStore
    @EnvironmentObject private var entitlements: EntitlementStore
    @State private var paywallLockedTitle: String?
    @State private var isPaywallPresented = false
    @Environment(\.scenePhase) private var scenePhase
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
                            VStack(spacing: 18) {
                                // One lazy container only. Nesting a LazyVGrid inside
                                // a LazyVStack makes the scroll content height change
                                // while scrolling and bounces the user back.
                                LibraryGrid(
                                    sections: viewModel.sections,
                                    layout: layout,
                                    viewModel: viewModel,
                                    imageStore: imageStore,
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
                .appScreenBackground()
                .navigationTitle("Puzzle Tales")
                .navigationBarTitleDisplayMode(layout.isCompact ? .inline : .large)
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

    var body: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(accent)
                .frame(width: 8, height: 8)
            Text(section.kind.title)
                .font(layout.isCompact ? .subheadline.weight(.bold) : .headline)
            Text(verbatim: "\(section.cardCount)")
                .font(.caption.weight(.bold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 1)
                .background(Color.primary.opacity(0.06), in: Capsule())
            Spacer()
        }
        .padding(.vertical, layout.isCompact ? 5 : 7)
        .background(Color.appBackground.opacity(0.94))
        .accessibilityAddTraits(.isHeader)
    }

    private var accent: Color {
        switch section.kind {
        case .ongoing: return Color.accentColor
        case .completed: return .green
        default: return .secondary
        }
    }
}

private struct LibraryGrid: View {
    @EnvironmentObject private var progressStore: ProgressStore
    @EnvironmentObject private var entitlements: EntitlementStore

    let sections: [StorySection]
    let layout: LibraryLayout
    let viewModel: LibraryViewModel
    let imageStore: StoryImageStore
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
                    LibrarySectionHeader(section: section, layout: layout)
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
        switch section.kind {
        case .ongoing: return .ongoing
        case .completed: return .completed
        default: return nil
        }
    }
}

private enum StoryCardBadge {
    case ongoing
    case completed

    var title: LocalizedStringKey {
        switch self {
        case .ongoing: return "Continue"
        case .completed: return "Completed"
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

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .bottomLeading) {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(maxWidth: .infinity)
                        .frame(height: layout.coverHeight)
                        .clipped()
                        // scaledToFill overflows; keep touches inside the frame.
                        .contentShape(Rectangle())
                } else {
                    Color.secondary.opacity(0.12)
                        .frame(height: layout.coverHeight)
                }

                LinearGradient(
                    colors: [.clear, .black.opacity(0.56)],
                    startPoint: .center,
                    endPoint: .bottom
                )
                .frame(height: layout.coverHeight)

                if isFree && badge == nil {
                    Label("Free", systemImage: "gift.fill")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(Color.green.opacity(0.92), in: Capsule())
                        .padding(layout.isNarrow ? 8 : 10)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }

                if isLocked {
                    Label("Locked", systemImage: "lock.fill")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(Color.black.opacity(0.62), in: Capsule())
                        .padding(layout.isNarrow ? 8 : 10)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }

                if story.pages.contains(where: { $0.hotspot != nil }) {
                    Label("Explore", systemImage: "sparkles")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(Color(red: 0.85, green: 0.62, blue: 0.16).opacity(0.92), in: Capsule())
                        .padding(layout.isNarrow ? 8 : 10)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                }

                if let badge {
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
                        .font(layout.isNarrow ? .subheadline.weight(.semibold) : .headline)
                        .foregroundStyle(.white)
                    if !layout.isNarrow {
                        Text(story.subtitle)
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.86))
                            .lineLimit(layout.isCompact ? 1 : 2)
                    }
                }
                .padding(layout.isNarrow ? 10 : 16)
            }

            HStack {
                if !layout.isNarrow {
                    Label("\(story.pages.count) puzzles", systemImage: "puzzlepiece.extension")
                }
                Spacer()
                Text(verbatim: "\(completedCount)/\(story.pages.count)")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(completedCount == story.pages.count ? Color.green : Color.accentColor)
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .padding(layout.isNarrow ? 10 : 16)
        }
        .background(Color.appCard)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Color.primary.opacity(0.08), lineWidth: 1)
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

    var body: some View {
        let completed = progressStore.completedCells(for: picture)
        let isComplete = completed.count >= BigPicture.cellCount
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .bottomLeading) {
                // Same treatment as story covers: the full artwork
                // scaled to fill the cover band, centre-cropped. The
                // centre band is the clock-tower square row, the most
                // representative slice of the town. No clouds here.
                if let image = imageStore.image(named: picture.fullImage) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(maxWidth: .infinity)
                        .frame(height: layout.coverHeight)
                        .clipped()
                        // scaledToFill overflows; keep touches inside the frame.
                        .contentShape(Rectangle())
                } else {
                    Color.secondary.opacity(0.12)
                        .frame(height: layout.coverHeight)
                }

                LinearGradient(
                    colors: [.clear, .black.opacity(0.56)],
                    startPoint: .center,
                    endPoint: .bottom
                )
                .frame(height: layout.coverHeight)
                .allowsHitTesting(false)

                Label("Big Picture", systemImage: "sparkles")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Color(red: 0.85, green: 0.62, blue: 0.16).opacity(0.92), in: Capsule())
                    .padding(layout.isNarrow ? 8 : 10)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)

                if isFree && !isComplete && badge != .ongoing {
                    Label("Free", systemImage: "gift.fill")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(Color.green.opacity(0.92), in: Capsule())
                        .padding(layout.isNarrow ? 8 : 10)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                } else if isLocked {
                    Label("Locked", systemImage: "lock.fill")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(Color.black.opacity(0.62), in: Capsule())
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
                } else if badge == .ongoing {
                    // Same Continue badge an ongoing story carries.
                    Text(StoryCardBadge.ongoing.title)
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(Color.accentColor, in: Capsule())
                        .padding(layout.isNarrow ? 8 : 10)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(picture.title)
                        .font(layout.isNarrow ? .subheadline.weight(.semibold) : .headline)
                        .foregroundStyle(.white)
                    if !layout.isNarrow {
                        Text(picture.subtitle)
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.86))
                            .lineLimit(layout.isCompact ? 1 : 2)
                    }
                }
                .padding(layout.isNarrow ? 10 : 16)
            }

            HStack {
                if !layout.isNarrow {
                    Label("\(BigPicture.cellCount) puzzles", systemImage: "puzzlepiece.extension")
                }
                Spacer()
                Text(verbatim: "\(completed.count)/\(BigPicture.cellCount)")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(isComplete ? Color.green : Color.accentColor)
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .padding(layout.isNarrow ? 10 : 16)
        }
        .background(Color.appCard)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Color.primary.opacity(0.08), lineWidth: 1)
        }
        .accessibilityElement(children: .combine)
    }
}
