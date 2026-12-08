import SwiftUI

/// A reader exit that needs navigation after the full-screen cover has closed.
enum StoryReaderExit {
    case puzzle(Int)
    case story
}

struct StoryReaderView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject private var progressStore: ProgressStore
    @State private var selectedPageID: String?

    let story: Story
    let imageStore: StoryImageStore
    let onExit: (StoryReaderExit) -> Void

    init(
        story: Story,
        imageStore: StoryImageStore,
        progressStore: ProgressStore,
        initialPageID: String? = nil,
        onExit: @escaping (StoryReaderExit) -> Void
    ) {
        self.story = story
        self.imageStore = imageStore
        self.progressStore = progressStore
        self.onExit = onExit
        _selectedPageID = State(initialValue: initialPageID)
    }

    var body: some View {
        let progress = progressStore.readingProgress(in: story)
        VStack(spacing: 0) {
            header
            if let firstPage = progress.pages.first {
                let index = progress.pages.firstIndex { $0.id == selectedPageID } ?? 0
                let selection = Binding<String>(
                    get: { selectedPageID.flatMap { id in progress.pages.first { $0.id == id }?.id } ?? firstPage.id },
                    set: { selectedPageID = $0 }
                )
                TabView(selection: selection) {
                    ForEach(progress.pages) { page in
                        StoryReaderPage(page: page, imageStore: imageStore)
                            .tag(page.id)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .accessibilityIdentifier("story-reader.pages")

                footer(progress: progress, index: index, firstPageID: firstPage.id)
            } else {
                ContentUnavailableView("Finish the first puzzle to start reading", systemImage: "book.closed")
            }
        }
        .reservedRegionSafeArea()
        .background(Color.black.ignoresSafeArea())
        .preferredColorScheme(.dark)
    }

    private var header: some View {
        HStack(spacing: 8) {
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.subheadline.weight(.semibold))
                    .frame(width: 44, height: 44)
                    .background(.white.opacity(0.12), in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close")
            .accessibilityIdentifier("story-reader.close")

            Text(story.title)
                .font(.subheadline.weight(.semibold))
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .frame(maxWidth: .infinity)
                .accessibilityAddTraits(.isHeader)

            Color.clear.frame(width: 44, height: 1).accessibilityHidden(true)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 4)
        .foregroundStyle(.white)
    }

    private func footer(progress: StoryReadingProgress, index: Int, firstPageID: String) -> some View {
        let total = progress.pages.count
        return VStack(spacing: 8) {
            Text(verbatim: "\(index + 1) / \(total)")
                .font(.footnote.monospacedDigit())
                .foregroundStyle(.secondary)
                .accessibilityLabel("Reading page \(index + 1) of \(total)")
                .accessibilityIdentifier("story-reader.page-number")
                .accessibilityAdjustableAction { direction in
                    switch direction {
                    case .increment where index + 1 < total:
                        select(progress.pages[index + 1].id)
                    case .decrement where index > 0:
                        select(progress.pages[index - 1].id)
                    default:
                        break
                    }
                }

            if index == total - 1 {
                if let nextIndex = progress.nextPuzzleIndex {
                    Button("Continue to Puzzle \(nextIndex + 1)") { exit(.puzzle(nextIndex)) }
                        .buttonStyle(.borderedProminent)
                        .accessibilityIdentifier("story-reader.continue")
                } else {
                    Text("The End")
                        .font(.subheadline.weight(.semibold))
                        .accessibilityIdentifier("story-reader.end")
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 12) { endActions(firstPageID: firstPageID) }
                        VStack(spacing: 4) { endActions(firstPageID: firstPageID) }
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
        .padding(.bottom, 8)
    }

    @ViewBuilder private func endActions(firstPageID: String) -> some View {
        Button("Read from the Start") { select(firstPageID) }
            .accessibilityIdentifier("story-reader.restart")
        Button("Return to Story") { exit(.story) }
            .accessibilityIdentifier("story-reader.return")
    }

    private func exit(_ destination: StoryReaderExit) {
        onExit(destination)
        dismiss()
    }

    private func select(_ id: String) {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) {
            selectedPageID = id
        }
    }
}

private struct StoryReaderPage: View {
    let page: PuzzleLevel
    let imageStore: StoryImageStore

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(spacing: 12) {
                    artwork
                        .frame(maxWidth: .infinity)
                        .frame(height: max(60, proxy.size.height * 0.8))

                    Text(page.caption)
                        .font(.system(.body, design: .serif))
                        .foregroundStyle(.white.opacity(0.9))
                        .multilineTextAlignment(.center)
                        .lineSpacing(4)
                        .frame(maxWidth: 520)
                        .accessibilityIdentifier("story-reader.caption.\(page.id)")
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.hidden)
        }
    }

    @ViewBuilder private var artwork: some View {
        if let image = imageStore.image(named: page.imageName) {
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .accessibilityHidden(true)
        } else {
            Label("Puzzle image is unavailable.", systemImage: "photo")
                .foregroundStyle(.secondary)
        }
    }
}
