import SwiftUI
import UIKit

/// Overview of one big picture: finished cells are lit, unfinished cells sit
/// under slowly drifting, breathing clouds whose feathered edges spill past
/// the grid lines so cross-cell elements peek out. The centre cell stays
/// locked until the other eight are done.
struct BigPictureOverviewView: View {
    @EnvironmentObject private var progressStore: ProgressStore
    @EnvironmentObject private var settingsStore: SettingsStore

    let picture: BigPicture
    let imageStore: StoryImageStore

    @State private var selectedCell: Int?
    @State private var pendingCell: Int?
    @State private var pendingWasCompleted = false
    @State private var revealCell: Int?
    @State private var captionCell: Int?
    @State private var showsLockedHint = false
    @State private var isGalleryPresented = false

    private var completed: Set<Int> { progressStore.completedCells(for: picture) }
    private var isComplete: Bool { completed.count >= BigPicture.cellCount }
    private var centerUnlocked: Bool {
        completed.contains(BigPicture.centerIndex)
            || completed.count >= BigPicture.cellCount - 1
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                header
                artwork
                if isComplete {
                    Button {
                        isGalleryPresented = true
                    } label: {
                        Label("Admire the Big Picture", systemImage: "photo.on.rectangle.angled")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                    }
                    .buttonStyle(.borderedProminent)
                } else {
                    Text("Tap a cloud to solve that piece. The centre unlocks last.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
            }
            .padding(16)
        }
        .appScreenBackground()
        .navigationTitle(picture.title)
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $selectedCell) { index in
            cellPuzzle(index: index)
        }
        .fullScreenCover(isPresented: $isGalleryPresented) {
            BigPictureGalleryView(picture: picture, imageStore: imageStore)
        }
        .overlay(alignment: .bottom) {
            if let captionCell, let cell = picture.cell(at: captionCell) {
                Text(cell.caption)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 9)
                    .background(Color.black.opacity(0.62), in: Capsule())
                    .padding(.bottom, 28)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            } else if showsLockedHint {
                Label("Finish the other eight pieces to unlock the centre.", systemImage: "lock.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 9)
                    .background(Color.black.opacity(0.62), in: Capsule())
                    .padding(.bottom, 28)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.35), value: captionCell)
        .animation(.easeInOut(duration: 0.35), value: showsLockedHint)
        .onAppear(perform: handleReturn)
        .accessibilityIdentifier("bigpicture.overview")
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 3) {
                Text(picture.title)
                    .font(.title3.weight(.bold))
                Text(picture.subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Text(verbatim: "\(completed.count)/\(BigPicture.cellCount)")
                .font(.headline.weight(.bold))
                .foregroundStyle(isComplete ? Color.green : Color.accentColor)
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .background(Color.primary.opacity(0.06), in: Capsule())
        }
    }

    private var artwork: some View {
        BigPictureArtworkView(
            picture: picture,
            imageStore: imageStore,
            completed: completed,
            centerUnlocked: centerUnlocked,
            revealCell: revealCell,
            reduceMotion: settingsStore.reduceMotion,
            isPaused: isGalleryPresented,
            onTapCell: tapCell
        )
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(Color.primary.opacity(0.1), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.16), radius: 18, y: 8)
    }

    private func tapCell(_ index: Int) {
        if index == BigPicture.centerIndex, !centerUnlocked {
            showsLockedHint = true
            Task {
                try? await Task.sleep(for: .seconds(2.2))
                showsLockedHint = false
            }
            return
        }
        pendingCell = index
        pendingWasCompleted = completed.contains(index)
        selectedCell = index
    }

    /// Returning from a cell puzzle: if it was just finished, play the
    /// cloud-dispersal reveal and show that cell's caption line.
    private func handleReturn() {
        guard let pendingCell else { return }
        self.pendingCell = nil
        let nowCompleted = completed.contains(pendingCell)
        if nowCompleted {
            progressStore.markCellCompleted(pendingCell, for: picture)
        }
        guard nowCompleted, !pendingWasCompleted else { return }
        revealCell = pendingCell
        captionCell = pendingCell
        let finishedAll = completed.count >= BigPicture.cellCount
        Task {
            try? await Task.sleep(for: .seconds(2.6))
            captionCell = nil
            revealCell = nil
            if finishedAll {
                try? await Task.sleep(for: .seconds(0.4))
                isGalleryPresented = true
            }
        }
    }

    @ViewBuilder
    private func cellPuzzle(index: Int) -> some View {
        let story = picture.asStory
        if let level = story.pages.first(where: { $0.id == picture.levelID(forCell: index) }) {
            PuzzleView(
                story: story,
                level: level,
                imageStore: imageStore,
                progressStore: progressStore,
                settingsStore: settingsStore,
                hasNextLevel: false,
                canReadCompleteStory: false,
                onNextLevel: {},
                onReadStory: {},
                completionPrimaryTitle: "Back to Big Picture"
            )
            .id(level.id)
            .puzzleBackSwipeDisabled()
        }
    }
}

// MARK: - Artwork with clouds

/// The full picture with animated cloud cover over unfinished cells.
/// Reused at card size on the library home screen (non-interactive there).
struct BigPictureArtworkView: View {
    let picture: BigPicture
    let imageStore: StoryImageStore
    let completed: Set<Int>
    var centerUnlocked: Bool = true
    var revealCell: Int? = nil
    var reduceMotion: Bool = false
    var isPaused: Bool = false
    var onTapCell: ((Int) -> Void)? = nil

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let height = proxy.size.height
            let cellWidth = width / CGFloat(BigPicture.columns)
            let cellHeight = height / CGFloat(BigPicture.rows)

            ZStack {
                if let image = imageStore.image(named: picture.fullImage) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: width, height: height)
                        .clipped()
                } else {
                    Color.secondary.opacity(0.15)
                }

                ForEach(0..<BigPicture.cellCount, id: \.self) { index in
                    let column = CGFloat(index % BigPicture.columns)
                    let row = CGFloat(index / BigPicture.columns)
                    let center = CGPoint(
                        x: (column + 0.5) * cellWidth,
                        y: (row + 0.5) * cellHeight
                    )

                    if completed.contains(index) {
                        // Warm gold seam around lit cells, echoing the
                        // hotspot floating-disc language.
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .stroke(
                                Color(red: 0.92, green: 0.72, blue: 0.28).opacity(0.55),
                                lineWidth: 1.5
                            )
                            .frame(width: cellWidth - 3, height: cellHeight - 3)
                            .position(center)
                            .allowsHitTesting(false)
                    } else {
                        CloudCoverView(
                            seed: index,
                            reduceMotion: reduceMotion,
                            isPaused: isPaused,
                            isRevealing: revealCell == index
                        )
                        // Spill past the grid lines so neighbouring lit
                        // artwork and cross-cell elements peek out.
                        .frame(width: cellWidth * 1.22, height: cellHeight * 1.16)
                        .position(center)
                        .allowsHitTesting(false)

                        if index == BigPicture.centerIndex, !centerUnlocked {
                            Image(systemName: "lock.fill")
                                .font(.system(size: max(16, cellWidth * 0.16), weight: .semibold))
                                .foregroundStyle(Color(red: 0.78, green: 0.55, blue: 0.12))
                                .shadow(color: .white.opacity(0.9), radius: 6, y: 1)
                                .shadow(color: Color(red: 0.85, green: 0.62, blue: 0.16).opacity(0.45), radius: 4, y: 2)
                                .position(center)
                                .allowsHitTesting(false)
                        }
                    }
                }

                if let onTapCell {
                    VStack(spacing: 0) {
                        ForEach(0..<BigPicture.rows, id: \.self) { row in
                            HStack(spacing: 0) {
                                ForEach(0..<BigPicture.columns, id: \.self) { column in
                                    let index = row * BigPicture.columns + column
                                    Color.clear
                                        .contentShape(Rectangle())
                                        .onTapGesture { onTapCell(index) }
                                        .accessibilityLabel(accessibilityLabel(for: index))
                                }
                            }
                        }
                    }
                }
            }
        }
        .aspectRatio(2415.0 / 3600.0, contentMode: .fit)
    }

    private func accessibilityLabel(for index: Int) -> Text {
        if completed.contains(index) {
            return Text("Completed")
        }
        if index == BigPicture.centerIndex, !centerUnlocked {
            return Text("Locked")
        }
        return Text("Puzzle")
    }
}

/// Layered white cloud puffs drifting and breathing on a slow timeline,
/// bright and fairytale-light to match the cloud-town artwork.
/// No shader: three soft gradient layers at different phases read as depth.
private struct CloudCoverView: View {
    let seed: Int
    let reduceMotion: Bool
    var isPaused: Bool = false
    let isRevealing: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20.0, paused: reduceMotion || isPaused)) { timeline in
            let time = reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate
            let phase = Double(seed) * 1.37
            let drift = sin(time * 0.22 + phase) * 16
            let driftY = cos(time * 0.15 + phase * 1.7) * 9
            let breath = 1 + sin(time * 0.6 + phase) * 0.08
            let glow = 0.82 + sin(time * 0.6 + phase + 0.9) * 0.18

            ZStack {
                cloudLayer(
                    colors: [
                        Color(red: 1.0, green: 0.99, blue: 0.97).opacity(0.97),
                        Color(red: 0.97, green: 0.97, blue: 1.0).opacity(0.95),
                        Color(red: 0.90, green: 0.93, blue: 0.99).opacity(0.92)
                    ],
                    puffCount: 7,
                    seed: seed,
                    scale: 1.0
                )
                .offset(x: drift, y: driftY)
                .scaleEffect(breath)

                cloudLayer(
                    colors: [
                        Color(red: 1.0, green: 0.96, blue: 0.90).opacity(0.65),
                        Color(red: 0.98, green: 0.93, blue: 0.97).opacity(0.45)
                    ],
                    puffCount: 5,
                    seed: seed + 11,
                    scale: 0.82
                )
                .offset(x: -drift * 1.4, y: driftY * 0.6 - 3)
                .scaleEffect(2 - breath)
                .opacity(glow)

                // Faint warm rim where dusk light catches the cloud tops.
                cloudLayer(
                    colors: [
                        Color(red: 0.98, green: 0.78, blue: 0.45).opacity(0.38),
                        Color(red: 0.98, green: 0.78, blue: 0.45).opacity(0.0)
                    ],
                    puffCount: 4,
                    seed: seed + 23,
                    scale: 0.66
                )
                .offset(x: drift * 0.5, y: -10 + driftY)
                .opacity(glow)
            }
            .opacity(isRevealing ? 0 : 1)
            .scaleEffect(isRevealing ? 1.35 : 1)
            .animation(.easeOut(duration: 1.1), value: isRevealing)
        }
    }

    private func cloudLayer(colors: [Color], puffCount: Int, seed: Int, scale: CGFloat) -> some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let height = proxy.size.height
            ZStack {
                // Solid core so the artwork underneath never shows through
                // the middle; feathering happens at the puff edges.
                RoundedRectangle(cornerRadius: min(width, height) * 0.32, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: colors,
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: width * 0.86 * scale, height: height * 0.88 * scale)
                    .blur(radius: min(width, height) * 0.055)

                ForEach(0..<puffCount, id: \.self) { puff in
                    let angle = Double(puff) / Double(puffCount) * Double.pi * 2
                        + Double(seed % 7) * 0.45
                    let radiusX = width * 0.34 * scale
                    let radiusY = height * 0.36 * scale
                    let puffSize = min(width, height) * (0.42 + 0.10 * Double((puff + seed) % 3) / 2) * scale
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: colors,
                                center: .center,
                                startRadius: 0,
                                endRadius: puffSize / 2
                            )
                        )
                        .frame(width: puffSize, height: puffSize * 0.78)
                        .blur(radius: min(width, height) * 0.045)
                        .offset(
                            x: cos(angle) * radiusX,
                            y: sin(angle) * radiusY
                        )
                }
            }
            .frame(width: width, height: height)
        }
    }
}

// MARK: - Gallery

/// Full-screen admiration mode: pinch to zoom, drag to pan, double-tap to
/// toggle, save to Photos or share.
struct BigPictureGalleryView: View {
    @Environment(\.dismiss) private var dismiss

    let picture: BigPicture
    let imageStore: StoryImageStore

    @State private var scale: CGFloat = 1
    @State private var lastScale: CGFloat = 1
    @State private var offset: CGSize = .zero
    @State private var lastOffset: CGSize = .zero
    @State private var isSaving = false
    @State private var didSave = false
    @State private var saveError: PhotoSaveError?
    @State private var shareURL: URL?

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if let image = imageStore.image(named: picture.fullImage) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .scaleEffect(scale)
                    .offset(offset)
                    .gesture(magnifyGesture)
                    .simultaneousGesture(dragGesture)
                    .onTapGesture(count: 2) {
                        withAnimation(.easeInOut(duration: 0.3)) {
                            if scale > 1 {
                                scale = 1
                                lastScale = 1
                                offset = .zero
                                lastOffset = .zero
                            } else {
                                scale = 2.2
                                lastScale = 2.2
                            }
                        }
                    }
            }

            VStack {
                HStack {
                    Spacer()
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.title2)
                            .foregroundStyle(.white.opacity(0.85))
                    }
                    .accessibilityLabel("Close")
                }
                Spacer()
                if didSave {
                    Label("Saved to Photos", systemImage: "checkmark.circle.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 9)
                        .background(Color.black.opacity(0.62), in: Capsule())
                        .transition(.opacity)
                }
                HStack(spacing: 12) {
                    Button {
                        save()
                    } label: {
                        Label(isSaving ? LocalizedStringKey("Saving…") : LocalizedStringKey("gallery.save-to-photos"), systemImage: "arrow.down.to.line")
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                    }
                    .buttonStyle(.borderedProminent)
                    .accessibilityLabel(isSaving ? Text("Saving…") : Text("Save to Photos"))
                    .disabled(isSaving)

                    if let shareURL {
                        ShareLink(item: shareURL) {
                            Label("Share", systemImage: "square.and.arrow.up")
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }
                .padding(.top, 12)
            }
            .padding(16)
        }
        .accessibilityIdentifier("bigpicture.gallery")
        .task { await prepareShareURL() }
        .alert("Couldn't Save Image", isPresented: saveErrorPresented) {
            Button("OK", role: .cancel) { saveError = nil }
        } message: {
            Text(saveError?.errorDescription ?? "")
        }
    }

    private var saveErrorPresented: Binding<Bool> {
        Binding(
            get: { saveError != nil },
            set: { if !$0 { saveError = nil } }
        )
    }

    /// Encode the share file once, off the main actor. This used to be a
    /// computed property referenced from body, so every zoom/drag frame
    /// re-encoded the full-size image and rewrote the temp file.
    private func prepareShareURL() async {
        guard shareURL == nil,
              let image = imageStore.image(named: picture.fullImage) else { return }
        // Branded card (artwork + title + store link), same as story pages.
        shareURL = ShareCardRenderer.makeFile(
            image: image,
            title: picture.title,
            caption: picture.subtitle,
            fileName: "bigpicture-\(picture.id).jpg"
        )
    }

    private var magnifyGesture: some Gesture {
        MagnifyGesture()
            .onChanged { value in
                scale = min(max(lastScale * value.magnification, 1), 4)
            }
            .onEnded { _ in
                lastScale = scale
                if scale <= 1 {
                    withAnimation(.easeOut(duration: 0.25)) {
                        offset = .zero
                        lastOffset = .zero
                    }
                }
            }
    }

    private var dragGesture: some Gesture {
        DragGesture()
            .onChanged { value in
                guard scale > 1 else { return }
                offset = CGSize(
                    width: lastOffset.width + value.translation.width,
                    height: lastOffset.height + value.translation.height
                )
            }
            .onEnded { _ in
                lastOffset = offset
            }
    }

    private func save() {
        guard let image = imageStore.image(named: picture.fullImage) else {
            saveError = .missingImage
            return
        }
        isSaving = true
        Task {
            do {
                try await PhotoLibrarySaver.save(image)
                didSave = true
                try? await Task.sleep(for: .seconds(2))
                didSave = false
            } catch let error as PhotoSaveError {
                saveError = error
            } catch {
                saveError = .writeFailed(error.localizedDescription)
            }
            isSaving = false
        }
    }
}
