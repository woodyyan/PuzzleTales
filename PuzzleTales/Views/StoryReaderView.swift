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
                        StoryReaderPage(
                            page: page,
                            storyTitle: story.title,
                            imageStore: imageStore,
                            isSavingPhoto: isSavingPhoto,
                            didSave: savedPageID == page.id
                        ) { savePage(page) }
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
