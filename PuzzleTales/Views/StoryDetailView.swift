import SwiftUI

struct StoryDetailView: View {
    @EnvironmentObject private var progressStore: ProgressStore
    @EnvironmentObject private var entitlements: EntitlementStore
    @State private var isPaywallPresented = false

    /// Locked stories open as a preview: cover, subtitle and the first
    /// page's artwork are visible, playing needs the full collection.
    private var isLocked: Bool {
        !entitlements.isUnlocked(storyID: story.id)
    }

    let story: Story
    let imageStore: StoryImageStore

    @State private var isReaderPresented = false
    @State private var readerExit: StoryReaderExit?
    @State private var readerPuzzleIndex: Int?
    @State private var isWishPresented = false

    var body: some View {
        let progress = progressStore.readingProgress(in: story)
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                StoryHeader(story: story, image: imageStore.image(named: story.coverImage))
                if isLocked {
                    unlockBanner
                } else {
                    readerEntry(progress: progress)
                }

                VStack(alignment: .leading, spacing: 12) {
                    Text("Story Path")
                        .font(.title3.weight(.semibold))

                    ForEach(Array(story.pages.enumerated()), id: \.element.id) { index, level in
                        let unlocked = progressStore.isUnlocked(levelIndex: index, in: story)
                        let stars = progressStore.stars(for: level.id)

                        if isLocked {
                            // Preview: only the first page's artwork shows,
                            // captions stay hidden, any tap opens the paywall.
                            Button {
                                isPaywallPresented = true
                            } label: {
                                StoryLevelRow(
                                    level: level,
                                    index: index,
                                    image: index == 0
                                        ? imageStore.image(named: level.imageName)
                                        : nil,
                                    stars: 0,
                                    isUnlocked: false,
                                    isPreview: index == 0
                                )
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("story-level.\(level.id)")
                        } else {
                            NavigationLink {
                                StoryPuzzleFlowView(
                                    story: story,
                                    startIndex: index,
                                    imageStore: imageStore
                                )
                            } label: {
                                StoryLevelRow(
                                    level: level,
                                    index: index,
                                    image: stars > 0 ? imageStore.image(named: level.imageName) : nil,
                                    stars: stars,
                                    isUnlocked: unlocked
                                )
                            }
                            .buttonStyle(.plain)
                            .disabled(!unlocked)
                            .accessibilityIdentifier("story-level.\(level.id)")
                        }
                    }

                    // Sequel wish lives at the end of the story path,
                    // and only once every page is finished.
                    if !isLocked && !story.pages.isEmpty
                        && progress.pages.count == story.pages.count {
                        wishEntry
                    }
                }
            }
            .padding(20)
        }
        .scrollContentBackground(.hidden)
        .appScreenBackground()
        .navigationTitle(story.title)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $isPaywallPresented) {
            PaywallView(lockedTitle: story.title)
        }
        .fullScreenCover(isPresented: $isReaderPresented, onDismiss: handleReaderExit) {
            StoryReaderView(story: story, imageStore: imageStore, progressStore: progressStore) {
                readerExit = $0
            }
        }
        .navigationDestination(isPresented: isReaderPuzzlePresented) {
            if let index = readerPuzzleIndex {
                StoryPuzzleFlowView(story: story, startIndex: index, imageStore: imageStore)
            }
        }
    }

    private var wishEntry: some View {
        Button {
            isWishPresented = true
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "sparkles")
                    .font(.title3)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Wish for a Sequel")
                        .font(.headline)
                    Text("The most-wished stories come first.")
                        .font(.subheadline)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .font(.subheadline.weight(.semibold))
                    .accessibilityHidden(true)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.appCard, in: RoundedRectangle(cornerRadius: 18))
            .contentShape(RoundedRectangle(cornerRadius: 18))
        }
        .buttonStyle(.plain)
        .foregroundStyle(Color.accentColor)
        .accessibilityIdentifier("story-detail.wish")
        .sheet(isPresented: $isWishPresented) {
            WishSheet(storyTitle: story.title)
        }
    }

    private var unlockBanner: some View {
        Button {
            isPaywallPresented = true
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "lock.fill")
                    .font(.title3)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Unlock this story")
                        .font(.headline)
                    Text("This story is part of the full collection.")
                        .font(.subheadline)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .font(.subheadline.weight(.semibold))
                    .accessibilityHidden(true)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 18))
            .contentShape(RoundedRectangle(cornerRadius: 18))
        }
        .buttonStyle(.plain)
        .foregroundStyle(Color.accentColor)
        .accessibilityIdentifier("story-detail.unlock")
    }

    private func readerEntry(progress: StoryReadingProgress) -> some View {
        Button {
            isReaderPresented = true
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "book")
                    .font(.title3)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Story Collection")
                        .font(.headline)
                    if progress.pages.isEmpty {
                        Text("Finish the first scene to start reading")
                            .font(.subheadline)
                    } else {
                        Text("\(progress.pages.count) of \(story.pages.count) scenes completed")
                            .font(.subheadline)
                    }
                }
                Spacer(minLength: 8)
                if !progress.pages.isEmpty {
                    Image(systemName: "chevron.right")
                        .font(.subheadline.weight(.semibold))
                        .accessibilityHidden(true)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(progress.pages.isEmpty ? Color.appCard : Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 18))
            .contentShape(RoundedRectangle(cornerRadius: 18))
        }
        .buttonStyle(.plain)
        .foregroundStyle(progress.pages.isEmpty ? Color.secondary : Color.accentColor)
        .disabled(progress.pages.isEmpty)
        .accessibilityIdentifier("story-detail.read")
    }

    private var isReaderPuzzlePresented: Binding<Bool> {
        Binding(
            get: { readerPuzzleIndex != nil },
            set: { if !$0 { readerPuzzleIndex = nil } }
        )
    }

    private func handleReaderExit() {
        defer { readerExit = nil }
        if case .puzzle(let index)? = readerExit, progressStore.isUnlocked(levelIndex: index, in: story) {
            readerPuzzleIndex = index
        }
    }
}

private struct StoryHeader: View {
    let story: Story
    let image: UIImage?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(maxWidth: .infinity)
                    .frame(height: 220)
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .contentShape(Rectangle())
                    .allowsHitTesting(false)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(story.title)
                    .font(.largeTitle.weight(.bold))
                Text(story.subtitle)
                    .font(.body)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

private struct StoryLevelRow: View {
    let level: PuzzleLevel
    let index: Int
    let image: UIImage?
    let stars: Int
    let isUnlocked: Bool
    var isPreview: Bool = false

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(isUnlocked ? Color.accentColor : Color.secondary.opacity(0.18))
                    .frame(width: 44, height: 44)
                Text(verbatim: "\(index + 1)")
                    .font(.headline)
                    .foregroundStyle(isUnlocked ? .white : .secondary)
            }

            VStack(alignment: .leading, spacing: 4) {
                if stars > 0 {
                    Text(level.caption)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.primary)
                        .lineLimit(2)

                    HStack(spacing: 4) {
                        ForEach(0..<3, id: \.self) { starIndex in
                            Image(systemName: starIndex < stars ? "star.fill" : "star")
                                .font(.caption)
                                .foregroundStyle(starIndex < stars ? .yellow : .secondary)
                        }
                    }
                } else {
                    Text(LocalizedStringKey(
                        isPreview ? "Preview" : (isUnlocked ? "Ready to Play" : "Locked")
                    ))
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.secondary)
                }
            }

            Spacer(minLength: 8)

            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 56, height: 76)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .contentShape(Rectangle())
                    .grayscale(isUnlocked ? 0 : 0.8)
                    .opacity(isUnlocked ? 1 : 0.45)
            }

            Image(systemName: isUnlocked ? "chevron.right" : "lock.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
        }
        .padding(12)
        .background(Color.appCard)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .opacity(isUnlocked ? 1 : 0.72)
    }
}