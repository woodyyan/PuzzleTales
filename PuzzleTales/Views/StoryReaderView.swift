import SwiftUI
import UIKit

/// A reader exit that needs navigation after the full-screen cover has closed.
enum StoryReaderExit {
    case puzzle(Int)
    case story
}

struct StoryReaderView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject private var progressStore: ProgressStore
    @State private var selectedPageID: String?
    @State private var isSavingPhoto = false
    @State private var savedPageID: String?
    @State private var saveToastID = 0
    @State private var photoSaveError: PhotoSaveError?
    @State private var isShowingWish = false

    /// Tag for the closing-credits page after the final artwork page.
    private let endPageID = "__story_end__"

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
                // The closing page only exists once every page is collected;
                // until then the last collected page offers the next puzzle.
                let isComplete = progress.nextPuzzleIndex == nil
                let pageIDs = progress.pages.map(\.id) + (isComplete ? [endPageID] : [])
                let index = pageIDs.firstIndex { $0 == selectedPageID } ?? 0
                let selection = Binding<String>(
                    get: { selectedPageID.flatMap { id in pageIDs.first { $0 == id } } ?? firstPage.id },
                    set: { selectedPageID = $0 }
                )
                TabView(selection: selection) {
                    ForEach(progress.pages) { page in
                        StoryReaderPage(
                            page: page,
                            storyTitle: story.title,
                            sceneNumber: (story.pages.firstIndex { $0.id == page.id } ?? 0) + 1,
                            sceneTotal: story.pages.count,
                            imageStore: imageStore,
                            isSavingPhoto: isSavingPhoto,
                            didSave: savedPageID == page.id
                        ) { savePage(page) }
                            .tag(page.id)
                    }
                    if isComplete {
                        StoryEndPage(
                            story: story,
                            pages: progress.pages,
                            imageStore: imageStore,
                            onReturn: { exit(.story) },
                            onRestart: { select(firstPage.id) },
                            onWish: { isShowingWish = true },
                            onSelectPage: { select($0) }
                        )
                        .tag(endPageID)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .accessibilityIdentifier("story-reader.pages")

                footer(progress: progress, pageIDs: pageIDs, index: index)
            } else {
                ContentUnavailableView("Finish the first scene to start reading", systemImage: "book.closed")
            }
        }
        .reservedRegionSafeArea()
        .background(Color.black.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .sheet(isPresented: $isShowingWish) {
            WishSheet(storyTitle: story.title)
        }
        .alert("Couldn't Save Image", isPresented: isShowingSaveError) {
            if photoSaveError?.needsSettings == true {
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        openURL(url)
                    }
                }
            }
            Button("OK", role: .cancel) {}
        } message: {
            Text(photoSaveError?.errorDescription ?? "")
        }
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

    private func footer(progress: StoryReadingProgress, pageIDs: [String], index: Int) -> some View {
        let total = pageIDs.count
        // Artwork is numbered by scene, like a film; the closing-credits
        // screen after the final scene is not itself a scene.
        let sceneNumber = index < progress.pages.count
            ? (story.pages.firstIndex { $0.id == progress.pages[index].id } ?? index) + 1
            : nil
        return VStack(spacing: 8) {
            Group {
                if let sceneNumber {
                    Text("Scene \(sceneNumber) of \(story.pages.count)")
                } else {
                    Text("The End")
                }
            }
                .font(.footnote.monospacedDigit())
                .foregroundStyle(.secondary)
                .accessibilityLabel(sceneNumber.map { "Reading scene \($0) of \(story.pages.count)" } ?? "The End")
                .accessibilityIdentifier("story-reader.page-number")
                .accessibilityAdjustableAction { direction in
                    switch direction {
                    case .increment where index + 1 < total:
                        select(pageIDs[index + 1])
                    case .decrement where index > 0:
                        select(pageIDs[index - 1])
                    default:
                        break
                    }
                }

            // Only an unfinished story adds a footer action, on its last
            // collected page. A finished story gets the closing page instead,
            // so the final artwork page keeps its normal layout.
            if index == progress.pages.count - 1, let nextIndex = progress.nextPuzzleIndex {
                Button("Continue to Scene \(nextIndex + 1)") { exit(.puzzle(nextIndex)) }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("story-reader.continue")
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
        .padding(.bottom, 8)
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

    private var isShowingSaveError: Binding<Bool> {
        Binding(
            get: { photoSaveError != nil },
            set: { if !$0 { photoSaveError = nil } }
        )
    }

    /// Saves the full-resolution artwork of one collected page, not a screenshot.
    private func savePage(_ page: PuzzleLevel) {
        guard !isSavingPhoto else { return }
        guard let image = imageStore.image(named: page.imageName) else {
            photoSaveError = .missingImage
            return
        }

        isSavingPhoto = true
        savedPageID = nil
        saveToastID += 1
        let toastID = saveToastID

        Task { @MainActor in
            do {
                try await PhotoLibrarySaver.save(image)
                isSavingPhoto = false
                savedPageID = page.id
                try? await Task.sleep(nanoseconds: 2_000_000_000)
                if saveToastID == toastID { savedPageID = nil }
            } catch {
                isSavingPhoto = false
                photoSaveError = error as? PhotoSaveError
                    ?? PhotoSaveError.writeFailed(error.localizedDescription)
            }
        }
    }
}

private struct StoryReaderPage: View {
    let page: PuzzleLevel
    let storyTitle: String
    let sceneNumber: Int
    let sceneTotal: Int
    let imageStore: StoryImageStore
    @State private var shareURL: URL?
    let isSavingPhoto: Bool
    let didSave: Bool
    let onSave: () -> Void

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
            .overlay(alignment: .bottomTrailing) {
                HStack(spacing: 10) {
                    shareButton
                    saveButton
                }
                .padding(.trailing, 16)
                .padding(.bottom, 8)
            }
            .task(id: page.id) {
                // Branded share card for this page, rendered once.
                if shareURL == nil, let image = imageStore.image(named: page.imageName) {
                    shareURL = ShareCardRenderer.makeFile(
                        image: image,
                        title: storyTitle,
                        caption: page.caption,
                        sceneNumber: sceneNumber,
                        sceneTotal: sceneTotal,
                        fileName: "puzzle-tales-\(page.id).jpg"
                    )
                }
            }
        }
    }

    /// Same quiet circle style as save, beside it.
    @ViewBuilder private var shareButton: some View {
        if let shareURL {
            ShareLink(item: shareURL) {
                Image(systemName: "square.and.arrow.up")
                    .font(.system(size: 13, weight: .semibold))
                    .frame(width: 32, height: 32)
                    .background(.white.opacity(0.08), in: Circle())
                    .foregroundStyle(.white.opacity(0.38))
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Share")
            .accessibilityIdentifier("story-reader.share.\(page.id)")
        }
    }

    /// Deliberately quiet: the artwork should stay the focus of the page.
    private var saveButton: some View {
        Button(action: onSave) {
            HStack(spacing: 6) {
                if didSave {
                    Text("Saved to Photos")
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.65))
                        .transition(.opacity)
                }
                Image(systemName: didSave ? "checkmark" : "arrow.down.to.line")
                    .font(.system(size: 13, weight: .semibold))
                    .frame(width: 32, height: 32)
                    .background(.white.opacity(didSave ? 0.20 : 0.08), in: Circle())
                    .foregroundStyle(.white.opacity(didSave ? 0.9 : 0.38))
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isSavingPhoto)
        .accessibilityLabel(LocalizedStringKey(didSave ? "Saved to Photos" : "Save to Photos"))
        .accessibilityIdentifier("story-reader.save-photo.\(page.id)")
        .animation(.easeOut(duration: 0.2), value: didSave)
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

/// Closing-credits page after the final artwork page: the film ends,
/// the lights come up slowly, and the way out is part of the scene
/// instead of squeezing the last page.
private struct StoryEndPage: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shareURL: URL?
    @State private var appeared = false

    let story: Story
    let pages: [PuzzleLevel]
    let imageStore: StoryImageStore
    let onReturn: () -> Void
    let onRestart: () -> Void
    let onWish: () -> Void
    let onSelectPage: (String) -> Void

    private let gold = Color(red: 0.85, green: 0.68, blue: 0.38)

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                Spacer(minLength: 24)

                Image(systemName: "sparkles")
                    .font(.title3)
                    .foregroundStyle(gold.opacity(0.9))
                    .accessibilityHidden(true)

                Text("The End")
                    .font(.system(.largeTitle, design: .serif).weight(.semibold))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .accessibilityIdentifier("story-reader.end")
                    .accessibilityAddTraits(.isHeader)

                ornament

                Text(verbatim: story.title)
                    .font(.system(.title3, design: .serif))
                    .foregroundStyle(.white.opacity(0.92))
                    .multilineTextAlignment(.center)
                    .lineLimit(3)

                if !story.subtitle.isEmpty {
                    Text(verbatim: story.subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.6))
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                }

                filmStrip
                    .padding(.top, 6)

                // Credits, kept quiet like the last lines of a film.
                VStack(spacing: 6) {
                    Text("A Puzzle Tales Story")
                        .font(.caption.weight(.semibold))
                        .tracking(1.2)
                        .textCase(.uppercase)
                    Text("\(pages.count) scenes pieced together")
                        .font(.caption)
                    Text("Thanks for watching")
                        .font(.system(.footnote, design: .serif).italic())
                        .padding(.top, 4)
                }
                .foregroundStyle(.white.opacity(0.55))
                .multilineTextAlignment(.center)

                actions
                    .padding(.top, 10)

                Spacer(minLength: 24)
            }
            .padding(.horizontal, 28)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
            .opacity(appeared || reduceMotion ? 1 : 0)
            .offset(y: appeared || reduceMotion ? 0 : 10)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollIndicators(.hidden)
        .background {
            ZStack {
                Color.black
                RadialGradient(
                    colors: [gold.opacity(0.16), .clear],
                    center: .center,
                    startRadius: 20,
                    endRadius: 340
                )
                stars
            }
            .ignoresSafeArea()
            .accessibilityHidden(true)
        }
        .onAppear {
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.7)) {
                appeared = true
            }
        }
        .onDisappear { appeared = false }
        .task(id: story.id) {
            // Share card from the final scene, rendered once.
            if shareURL == nil, let last = pages.last,
               let image = imageStore.image(named: last.imageName) {
                shareURL = ShareCardRenderer.makeFile(
                    image: image,
                    title: story.title,
                    caption: last.caption,
                    sceneNumber: pages.count,
                    sceneTotal: pages.count,
                    fileName: "puzzle-tales-\(story.id)-end.jpg"
                )
            }
        }
    }

    private var ornament: some View {
        HStack(spacing: 10) {
            Rectangle().fill(gold.opacity(0.5)).frame(width: 44, height: 1)
            Image(systemName: "diamond.fill")
                .font(.system(size: 6))
                .foregroundStyle(gold)
            Rectangle().fill(gold.opacity(0.5)).frame(width: 44, height: 1)
        }
        .accessibilityHidden(true)
    }

    /// Every scene as a strip of film; tapping a frame replays that page.
    private var filmStrip: some View {
        ScrollView(.horizontal) {
            VStack(spacing: 5) {
                perforations
                LazyHStack(spacing: 6) {
                    ForEach(pages) { page in
                        Button { onSelectPage(page.id) } label: {
                            Group {
                                if let image = imageStore.image(named: page.imageName) {
                                    Image(uiImage: image)
                                        .resizable()
                                        .scaledToFill()
                                } else {
                                    Color.white.opacity(0.1)
                                }
                            }
                            .frame(width: 42, height: 62)
                            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Reading scene \((pages.firstIndex { $0.id == page.id } ?? 0) + 1) of \(pages.count)")
                    }
                }
                perforations
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .scrollIndicators(.hidden)
        .accessibilityIdentifier("story-reader.end-filmstrip")
    }

    private var perforations: some View {
        HStack(spacing: 10) {
            ForEach(0..<(pages.count * 3), id: \.self) { _ in
                Circle().fill(.white.opacity(0.22)).frame(width: 4, height: 4)
            }
        }
        .accessibilityHidden(true)
    }

    private var actions: some View {
        VStack(spacing: 12) {
            Button(action: onReturn) {
                Text("Return to Story")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
                    .background(gold, in: Capsule())
                    .foregroundStyle(.black.opacity(0.85))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("story-reader.return")

            HStack(spacing: 10) {
                secondaryButton("Read from the Start", systemImage: "arrow.counterclockwise", action: onRestart)
                    .accessibilityIdentifier("story-reader.restart")
                secondaryButton("Wish for a Sequel", systemImage: "wand.and.stars", action: onWish)
                    .accessibilityIdentifier("story-reader.wish")
            }

            if let shareURL {
                ShareLink(item: shareURL) {
                    Label("Share this story", systemImage: "square.and.arrow.up")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.white.opacity(0.75))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("story-reader.end-share")
            }
        }
        .frame(maxWidth: 420)
    }

    private func secondaryButton(
        _ title: LocalizedStringKey,
        systemImage: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.subheadline.weight(.medium))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 11)
                .padding(.horizontal, 8)
                .background(.white.opacity(0.09), in: Capsule())
                .overlay(Capsule().strokeBorder(.white.opacity(0.14)))
                .foregroundStyle(.white.opacity(0.9))
        }
        .buttonStyle(.plain)
    }

    /// A few still stars, placed deterministically so they never jump.
    private var stars: some View {
        GeometryReader { proxy in
            ForEach(0..<36, id: \.self) { i in
                let x = Double((i * 73 + 29) % 100) / 100
                let y = Double((i * 41 + 13) % 100) / 100
                Circle()
                    .fill(.white.opacity(0.10 + Double(i % 4) * 0.05))
                    .frame(width: i % 5 == 0 ? 2.5 : 1.5, height: i % 5 == 0 ? 2.5 : 1.5)
                    .position(x: proxy.size.width * x, y: proxy.size.height * y)
            }
        }
    }
}
