import SwiftUI

/// Story-first completion stage.
///
/// One-shot three-act reveal, played once per completion. The picture starts
/// at the exact size and position it was solved at and only ever shrinks into
/// the stage card: enlarging it moved the player's visual anchor away from
/// the piece they just placed and read as a jump, so the reward is carried
/// by stillness and light instead.
///   ① 0.35s  stillness — the finished picture simply rests where it was solved
///   ② 0.62s  warm light pulses from the last merge and travels along the seams
///   ③ 0.90s  a gold frame draws itself around the painting, the picture takes
///            one barely-there breath (1.5%), one soft band of light crosses it,
///            then it settles — shrinking, never enlarging — into the card
///            layout at the top of the screen
///   ④ 1.00s  the story beat rises under the picture on the cream background
/// Then it freezes. No panel interrupts the view; the action bar fades in at the
/// bottom and can be toggled by tapping the picture.
struct CompletionOverlay: View {
    let image: UIImage?
    let caption: String
    /// Optional story-progression hotspot; nil keeps the classic flow.
    let hotspot: PageHotspot?
    let columns: Int
    let rows: Int
    /// Board-space centre of the final merge, for the seam light.
    let lastPoint: CGPoint?
    /// Live frame of the puzzle board in global coordinates.
    let boardFrame: CGRect
    let pageNumber: Int
    let pageCount: Int
    let stars: Int
    let time: String
    let moves: Int
    let bestCombo: Int
    let isNewComboRecord: Bool
    let hasNextLevel: Bool
    let canReadCompleteStory: Bool
    let showsRunStats: Bool
    let isSavingPhoto: Bool
    let isReviewMode: Bool
    let reduceMotion: Bool
    let animationToken: Int
    let isChromeVisible: Bool
    let onReadStory: () -> Void
    let onOpenDetails: () -> Void
    let onNextLevel: () -> Void
    let onReplay: () -> Void
    let onSave: () -> Void
    let onClose: () -> Void
    let onSettled: () -> Void
    /// Big-picture cells replace the story flow's primary action with a
    /// single "back to the big picture" action (and drop the Story Map slot).
    var primaryTitleOverride: LocalizedStringKey? = nil
    /// Story title for the branded share card and the sequel wish.
    var storyTitle: String = ""

    /// Settle progress: 0 = solved board frame, 1 = stage card. The card is
    /// never larger than the board, so this only shrinks and lifts.
    @State private var expand: CGFloat = 0
    /// One gentle breath, 0 → 1 → 0, peaking at +1.5% scale.
    @State private var breath: CGFloat = 0
    /// Gold frame stroke drawing itself around the painting, 0 → 1.
    @State private var frameProgress: CGFloat = 0
    @State private var wave: CGFloat = 0
    @State private var sweepProgress: CGFloat = 0
    @State private var showsBackdrop = false
    @State private var showsCaption = false
    @State private var isSettled = false
    /// Invalidates an in-flight reveal when the player skips it by tapping.
    @State private var generation = 0
    /// Hotspot travel transition: 0 = settled, 1 = dived into the hotspot.
    @State private var dive: CGFloat = 0
    @State private var diveFlash: CGFloat = 0
    @State private var isDiving = false
    @State private var shareURL: URL?
    @State private var isWishPresented = false

    var body: some View {
        GeometryReader { proxy in
            let geometry = StageGeometry(
                size: proxy.size,
                image: image,
                boardFrame: boardFrame,
                overlayOrigin: proxy.frame(in: .global).origin,
                expand: expand
            )
            // While diving, the caption and controls dissolve quickly so the
            // frame belongs to the camera move alone.
            let diveChrome = max(0, 1 - dive * 4)
            ZStack(alignment: .topLeading) {
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture(perform: handleBackgroundTap)

                Color.appBackground
                    .opacity(showsBackdrop ? 1 : 0)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)

                artwork(geometry)
                if !reduceMotion {
                    glowLayer(geometry)
                    rippleLayer(geometry)
                    sweepLayer(geometry)
                }
                if let hotspot, isSettled {
                    HotspotOverlay(hotspot: hotspot, image: image, rect: geometry.end, reduceMotion: reduceMotion) {
                        travelThroughHotspot(hotspot)
                    }
                    .opacity(diveChrome)
                    .allowsHitTesting(dive == 0)
                }
                captionBlock(geometry, containerHeight: proxy.size.height)
                    .opacity(diveChrome)
                chromeBlock(containerHeight: proxy.size.height)
                    .opacity(diveChrome)
                // Light spilling out of the glowing object as the camera
                // passes through: a warm bloom centred on the hotspot that
                // floods the frame right at the cut.
                if let hotspot, dive > 0 {
                    diveBloom(geometry, hotspot: hotspot)
                }
                HotspotJourney.light
                    .opacity(diveFlash)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
            }
        }
        .task(id: animationToken) { await runReveal() }
        .task(id: animationToken) {
            // Branded share card, rendered once per completion.
            if let image {
                shareURL = ShareCardRenderer.makeFile(
                    image: image,
                    title: storyTitle,
                    fileName: "puzzle-tales-share.jpg"
                )
            }
        }
        .sheet(isPresented: $isWishPresented) {
            WishSheet(storyTitle: storyTitle.isEmpty ? nil : storyTitle)
        }
    }

    // MARK: - Artwork

    private func artwork(_ geometry: StageGeometry) -> some View {
        let rect = geometry.current
        let radius = geometry.cornerRadius
        return Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: rect.width, height: rect.height)
            } else {
                Color.secondary.opacity(0.2)
                    .frame(width: rect.width, height: rect.height)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .overlay {
            // The frame grows around the painting instead of the painting
            // growing: same reward, no jump.
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .trim(from: 0, to: frameProgress)
                .stroke(
                    Color(red: 0.85, green: 0.66, blue: 0.32).opacity(0.85),
                    lineWidth: 2
                )
                .padding(1)
        }
        .scaleEffect(1 + 0.015 * breath)
        .shadow(
            color: .black.opacity(0.16),
            radius: 10 + 8 * expand,
            x: 0,
            y: 5 + 5 * expand
        )
        .offset(x: rect.minX, y: rect.minY)
        .modifier(DiveEffect(progress: dive, hotspot: hotspot, rect: rect, canvas: geometry.canvas))
        .allowsHitTesting(false)
    }

    /// Bloom at the hotspot during the dive: grows from the object's own
    /// size to beyond the screen corners while the camera pushes in.
    private func diveBloom(_ geometry: StageGeometry, hotspot: PageHotspot) -> some View {
        let center = CGPoint(
            x: geometry.end.minX + geometry.end.width * hotspot.x,
            y: geometry.end.minY + geometry.end.height * hotspot.y
        )
        let t = min(max(dive, 0), 1)
        let canvas = geometry.canvas
        let farthest = hypot(
            max(center.x, canvas.width - center.x),
            max(center.y, canvas.height - center.y)
        )
        let startDiameter = geometry.end.width * hotspot.radius * 2
        let diameter = startDiameter + (farthest * 2.5 - startDiameter) * pow(t, 2.1)
        return Circle()
            .fill(
                RadialGradient(
                    stops: [
                        .init(color: Color(red: 1, green: 0.97, blue: 0.86).opacity(0.95), location: 0),
                        .init(color: Color(red: 1, green: 0.89, blue: 0.58).opacity(0.62), location: 0.42),
                        .init(color: Color(red: 1, green: 0.82, blue: 0.45).opacity(0), location: 1)
                    ],
                    center: .center,
                    startRadius: 0,
                    endRadius: max(diameter / 2, 1)
                )
            )
            .frame(width: diameter, height: diameter)
            .position(center)
            .opacity(Double(pow(t, 1.4)))
            .blendMode(.plusLighter)
            .allowsHitTesting(false)
    }

    /// ① Warm contact glow at the last merge point.
    private func glowLayer(_ geometry: StageGeometry) -> some View {
        let point = geometry.contactPoint(lastPoint: lastPoint)
        return Circle()
            .fill(
                RadialGradient(
                    stops: [
                        .init(color: Color(red: 1, green: 0.95, blue: 0.78).opacity(1), location: 0),
                        .init(color: Color(red: 1, green: 0.86, blue: 0.52).opacity(0.7), location: 0.32),
                        .init(color: Color(red: 1, green: 0.8, blue: 0.42).opacity(0), location: 0.72)
                    ],
                    center: .center,
                    startRadius: 0,
                    endRadius: 78
                )
            )
            .frame(width: 156, height: 156)
            .scaleEffect(0.15 + wave * 2.9)
            .modifier(BellOpacity(progress: wave, peak: 1))
            .position(x: geometry.start.minX + point.x, y: geometry.start.minY + point.y)
            .allowsHitTesting(false)
    }

    /// ① Light travels outward along the grid seams as a single expanding ring.
    private func rippleLayer(_ geometry: StageGeometry) -> some View {
        let point = geometry.contactPoint(lastPoint: lastPoint)
        let size = geometry.start.size
        let ring = ExpandingRing(
            progress: wave,
            center: point,
            maxRadius: maxRadius(from: point, in: size),
            band: min(size.width, size.height) * 0.32
        )
        return SeamGridShape(columns: columns, rows: rows)
            .stroke(Color(red: 1, green: 0.88, blue: 0.58), lineWidth: 2.5)
            .frame(width: size.width, height: size.height)
            .mask(ring.fill(style: FillStyle(eoFill: true)))
            .modifier(BellOpacity(progress: wave, peak: 1))
            .offset(x: geometry.start.minX, y: geometry.start.minY)
            .allowsHitTesting(false)
    }

    /// ② One soft diagonal band of light crosses the painting.
    private func sweepLayer(_ geometry: StageGeometry) -> some View {
        let rect = geometry.current
        return SweepBand(progress: sweepProgress)
            .frame(width: rect.width, height: rect.height)
            .clipped()
            .offset(x: rect.minX, y: rect.minY)
            .blendMode(.screen)
            .allowsHitTesting(false)
    }

    private func maxRadius(from point: CGPoint, in size: CGSize) -> CGFloat {
        let dx = max(point.x, size.width - point.x)
        let dy = max(point.y, size.height - point.y)
        return sqrt(dx * dx + dy * dy) * 1.05
    }

    // MARK: - Caption (under the picture, on the cream background)

    private func captionBlock(_ geometry: StageGeometry, containerHeight: CGFloat) -> some View {
        // Fixed slot between the card and the action bar: a long caption shrinks
        // its type instead of pushing the page / stars capsule under the buttons.
        let top = geometry.end.maxY + 16
        let chromeReserve: CGFloat = 134
        let slotHeight = max(72, containerHeight - top - chromeReserve)
        return VStack(spacing: 10) {
            Button(action: onReadStory) {
                Text(verbatim: "\u{201C}\(caption)\u{201D}")
                    .font(.system(size: 20, weight: .semibold, design: .serif))
                    .foregroundStyle(Color.primary)
                    .multilineTextAlignment(.center)
                    .lineSpacing(4)
                    .lineLimit(3)
                    .minimumScaleFactor(0.7)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens the story")
            .accessibilityIdentifier("puzzle.completion.caption")
            .layoutPriority(0)

            Button(action: onOpenDetails) {
                HStack(spacing: 8) {
                    Text("PAGE \(pageNumber) OF \(pageCount)")
                    captionStars
                    Image(systemName: "chevron.up")
                        .font(.system(size: 10, weight: .bold))
                        .opacity(0.6)
                }
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 13)
                .padding(.vertical, 6)
                .background(Capsule().fill(Color.primary.opacity(0.055)))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("puzzle.completion.details")
            .layoutPriority(1)
        }
        .padding(.horizontal, 26)
        .frame(maxWidth: .infinity)
        .frame(height: slotHeight, alignment: .top)
        .padding(.top, top)
        .opacity(showsCaption ? 1 : 0)
        .offset(y: showsCaption ? 0 : 10)
        .allowsHitTesting(showsCaption && isSettled)
    }

    private var captionStars: some View {
        HStack(spacing: 2) {
            ForEach(0..<3, id: \.self) { index in
                Image(systemName: index < stars ? "star.fill" : "star")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(index < stars ? Color(red: 1, green: 0.73, blue: 0.2) : Color.primary.opacity(0.16))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(stars) of 3 stars")
    }

    // MARK: - Action bar

    private enum PrimaryKind { case next, fullStory, storyMap }

    private struct PrimarySpec {
        let title: LocalizedStringKey
        let icon: String
        let action: () -> Void
    }

    private var primaryKind: PrimaryKind {
        if hasNextLevel { return .next }
        if canReadCompleteStory { return .fullStory }
        return .storyMap
    }

    private var primarySpec: PrimarySpec {
        if let primaryTitleOverride {
            return PrimarySpec(title: primaryTitleOverride, icon: "photo.on.rectangle.angled", action: onClose)
        }
        switch primaryKind {
        case .next:
            return PrimarySpec(title: "Next Puzzle", icon: "arrow.right", action: onNextLevel)
        case .fullStory:
            return PrimarySpec(title: "Read the Full Story", icon: "book", action: onReadStory)
        case .storyMap:
            return PrimarySpec(title: "Story Map", icon: "map", action: onClose)
        }
    }

    private func chromeBlock(containerHeight: CGFloat) -> some View {
        VStack(spacing: 10) {
            // With a hotspot, the glowing object IS the way forward; the
            // Next button would compete with it, so it steps aside.
            if hotspot == nil || primaryKind != .next {
                primaryButton
            }
            if primaryKind == .fullStory && primaryTitleOverride == nil {
                Button {
                    isWishPresented = true
                } label: {
                    Label("Wish for a Sequel", systemImage: "sparkles")
                        .font(.system(size: 14, weight: .semibold))
                }
                .accessibilityIdentifier("puzzle.wish-sequel")
            }
            // Three equal slots, side by side: Story Map / Save / Replay.
            HStack(spacing: 8) {
                if primaryTitleOverride == nil {
                    secondaryButton("Story Map", icon: "map", identifier: "puzzle.story-map", height: hotspot == nil ? 44 : 56, action: onClose)
                }
                secondaryButton(
                    isSavingPhoto ? "Saving…" : "Save to Photos",
                    icon: "arrow.down.to.line",
                    identifier: "puzzle.save-photo",
                    height: hotspot == nil ? 44 : 56,
                    action: onSave
                )
                .disabled(isSavingPhoto)
                secondaryButton("Replay", icon: "arrow.counterclockwise", identifier: "puzzle.replay", height: hotspot == nil ? 44 : 56, action: onReplay)
                if let shareURL {
                    ShareLink(item: shareURL) {
                        HStack(spacing: 5) {
                            Image(systemName: "square.and.arrow.up")
                                .font(.system(size: 14, weight: .semibold))
                            Text("Share")
                                .font(.system(size: 13.5, weight: .semibold))
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                        .foregroundStyle(Color.primary.opacity(0.9))
                        .frame(maxWidth: .infinity)
                        .frame(height: hotspot == nil ? 44 : 56)
                        .background(
                            RoundedRectangle(cornerRadius: 15, style: .continuous)
                                .fill(Color.primary.opacity(0.07))
                        )
                    }
                    .accessibilityIdentifier("puzzle.share")
                }
            }
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 20)
        .frame(maxWidth: .infinity)
        .frame(maxHeight: .infinity, alignment: .bottom)
        .opacity(isChromeVisible ? 1 : 0)
        .offset(y: isChromeVisible ? 0 : 8)
        .allowsHitTesting(isChromeVisible)
        .animation(.easeOut(duration: 0.45), value: isChromeVisible)
    }

    private var primaryButton: some View {
        let spec = primarySpec
        return Button(action: spec.action) {
            HStack(spacing: 8) {
                Text(spec.title)
                if primaryKind == .next {
                    Text(verbatim: "\(pageNumber + 1) / \(pageCount)")
                        .font(.system(size: 13, weight: .semibold))
                        .opacity(0.85)
                }
                Image(systemName: spec.icon)
                    .font(.system(size: 16, weight: .semibold))
            }
            .font(.system(size: 17, weight: .bold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .frame(height: 52)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Color.accentColor)
            )
            .shadow(color: Color.accentColor.opacity(0.32), radius: 10, x: 0, y: 5)
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityIdentifier(primaryIdentifier)
    }

    private var primaryIdentifier: String {
        switch primaryKind {
        case .next: return "puzzle.next-level"
        case .fullStory: return "puzzle.read-full-story"
        case .storyMap: return "puzzle.story-map"
        }
    }

    private func secondaryButton(
        _ title: LocalizedStringKey,
        icon: String,
        identifier: String,
        height: CGFloat = 44,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .semibold))
                Text(title)
                    .font(.system(size: 13.5, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(Color.primary.opacity(0.9))
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .background(
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .fill(Color.primary.opacity(0.07))
            )
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityIdentifier(identifier)
    }

    // MARK: - Timeline

    @MainActor
    private func runReveal() async {
        generation += 1
        let token = generation

        if isReviewMode {
            // Reopened finished level: no motion at all, straight to the still picture.
            settleImmediately(token: token)
            return
        }

        if reduceMotion {
            // Cross-fade only.
            withAnimation(.easeInOut(duration: 0.3)) {
                expand = 1
                frameProgress = 1
                showsBackdrop = true
                showsCaption = true
            }
            try? await Task.sleep(nanoseconds: 320_000_000)
            guard token == generation, !Task.isCancelled else { return }
            finish(token: token)
            return
        }

        // ① 定格 0 – 0.35s: nothing moves. The pause is the reward — the
        // player confirms "it's finished" on the exact picture they solved.
        try? await Task.sleep(nanoseconds: 350_000_000)
        guard token == generation, !Task.isCancelled else { return }

        // ② 落笔 0.35 – 0.97s: light from the last merge along the seams,
        // backdrop fading at the same pace instead of snapping in.
        withAnimation(.easeOut(duration: 0.62)) { showsBackdrop = true }
        withAnimation(.easeOut(duration: 0.62)) { wave = 1 }
        try? await Task.sleep(nanoseconds: 620_000_000)
        guard token == generation, !Task.isCancelled else { return }

        // ③ 入画 0.97 – 1.87s: gold frame draws itself, one breath, light
        // sweep, then settle into the stage card (shrink + lift).
        withAnimation(.easeInOut(duration: 0.9)) { frameProgress = 1 }
        withAnimation(.easeInOut(duration: 0.45)) { breath = 1 }
        withAnimation(.easeInOut(duration: 1.0)) { sweepProgress = 1 }
        try? await Task.sleep(nanoseconds: 450_000_000)
        guard token == generation, !Task.isCancelled else { return }
        withAnimation(.easeInOut(duration: 0.55)) { breath = 0 }
        withAnimation(.easeInOut(duration: 0.85)) { expand = 1 }
        try? await Task.sleep(nanoseconds: 850_000_000)
        guard token == generation, !Task.isCancelled else { return }

        // ④ 落字 2.27 – 3.27s
        withAnimation(.easeOut(duration: 0.55)) { showsCaption = true }
        try? await Task.sleep(nanoseconds: 1_000_000_000)
        guard token == generation, !Task.isCancelled else { return }

        // ⑤ 定格
        finish(token: token)
    }

    /// Jump straight to the frozen picture (tap during the reveal skips it).
    private func settleImmediately(token: Int) {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            expand = 1
            breath = 0
            frameProgress = 1
            wave = 1
            sweepProgress = 1
            showsBackdrop = true
            showsCaption = true
        }
        finish(token: token)
    }

    private func finish(token: Int) {
        guard token == generation else { return }
        withAnimation(.easeOut(duration: 0.3)) { isSettled = true }
        onSettled()
    }

    private func handleBackgroundTap() {
        guard !isSettled else { return }
        // Skip the reveal; the picture freezes immediately.
        generation += 1
        settleImmediately(token: generation)
    }

    /// Dive into the glowing object, then advance. The picture scales up
    /// anchored at the hotspot while fading, so the next puzzle feels like
    /// it was inside the object all along.
    private func travelThroughHotspot(_ hotspot: PageHotspot) {
        guard !isDiving else { return }
        isDiving = true
        if reduceMotion {
            if hotspot.targetPage >= 0 { onNextLevel() } else { onReadStory() }
            return
        }
        // One continuous push-in: the camera drifts toward the glowing
        // object, aims it at the screen centre and accelerates through it.
        // Warm light floods the frame at the cut; the next page opens out of
        // the very same light (HotspotArrivalView), so the page swap is
        // hidden inside the flash and reads as a single shot.
        let duration: TimeInterval = 1.15
        withAnimation(.timingCurve(0.5, 0.0, 0.86, 0.56, duration: duration)) { dive = 1 }
        withAnimation(.easeIn(duration: 0.55).delay(duration - 0.55)) { diveFlash = 1 }
        DispatchQueue.main.asyncAfter(deadline: .now() + duration) {
            if hotspot.targetPage >= 0 {
                onNextLevel()
            } else {
                onReadStory()
                // The finale opens the reader over this same completion
                // page instead of swapping levels, so the dive state must
                // be cleared behind the cover. Otherwise dismissing the
                // reader returns to a flooded, untappable blank frame.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                    var transaction = Transaction()
                    transaction.disablesAnimations = true
                    withTransaction(transaction) {
                        dive = 0
                        diveFlash = 0
                        isDiving = false
                    }
                }
            }
        }
    }
}

// MARK: - Hotspot progression

/// Camera push-in toward the hotspot: scales the artwork around the object,
/// drifts the object toward the screen centre like an aimed dolly, and lets
/// the close-up soften slightly as it passes through.
private struct DiveEffect: ViewModifier, Animatable {
    var progress: CGFloat
    let hotspot: PageHotspot?
    let rect: CGRect
    let canvas: CGSize

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        if let hotspot {
            let t = min(max(progress, 0), 1)
            let anchor = UnitPoint(x: hotspot.x, y: hotspot.y)
            let focus = CGPoint(
                x: rect.minX + rect.width * hotspot.x,
                y: rect.minY + rect.height * hotspot.y
            )
            let centre = CGPoint(x: canvas.width / 2, y: canvas.height / 2)
            // Scale accelerates late so the object is recognisable for most
            // of the move and only floods the frame at the very end.
            let scale = 1 + 5.6 * pow(t, 2.35)
            let pull = t * t * (1.5 - 0.5 * t)
            content
                .scaleEffect(scale, anchor: anchor)
                .offset(
                    x: (centre.x - focus.x) * pull,
                    y: (centre.y - focus.y) * pull
                )
                .blur(radius: pow(t, 3) * 4)
                .opacity(1 - pow(t, 5) * 0.3)
        } else {
            content
        }
    }
}

/// Floating invitation on the settled artwork: the hotspot object lifts
/// off the painting as a feathered disc — a cropped copy of the artwork,
/// scaled up a touch, bobbing over its own soft shadow — so it reads as a
/// physical thing to tap rather than a ring drawn on the picture. Tap it
/// to travel to the next page. Pure overlay — depends only on the artwork,
/// its rect, the hotspot data and a callback, so it can be removed without
/// touching the puzzle engine or progress storage.
private struct HotspotOverlay: View {
    let hotspot: PageHotspot
    let image: UIImage?
    /// Settled artwork rect in overlay coordinates (StageGeometry.end).
    let rect: CGRect
    let reduceMotion: Bool
    let onTap: () -> Void

    @State private var pulse = false
    @State private var lifted = false
    @State private var missShake: CGFloat = 0

    var body: some View {
        let center = CGPoint(
            x: rect.minX + rect.width * hotspot.x,
            y: rect.minY + rect.height * hotspot.y
        )
        let diameter = rect.width * hotspot.radius * 2
        // Disc is smaller than the tap target: less background carried
        // along, so the seam on busy pages is far less visible.
        let disc = diameter * 0.85
        ZStack {
            // Ground shadow: shrinks and lightens as the object rises,
            // which is what sells the height.
            Ellipse()
                .fill(Color.black.opacity(pulse ? 0.16 : 0.28))
                .frame(width: disc * 0.74, height: disc * 0.2)
                .blur(radius: 7)
                .scaleEffect(pulse ? 0.88 : 1)
                .offset(y: disc * 0.52)
                .opacity(lifted ? 1 : 0)
            // Warm halo behind the floating object.
            Circle()
                .fill(RadialGradient(
                    colors: [Color(red: 1, green: 0.9, blue: 0.6).opacity(0.5), .clear],
                    center: .center, startRadius: 0, endRadius: disc * 0.72))
                .frame(width: disc * 1.5, height: disc * 1.5)
                .scaleEffect(lifted ? (pulse ? 1.09 : 1.05) : 1)
                .offset(y: lifted ? (pulse ? -9 : -5) : 0)
                .opacity(lifted ? 1 : 0)
            floatingObject(diameter: disc)
            // No separate invitation ring: it pulsed on its own centre
            // and read as misaligned with the bobbing disc. The gold rim
            // on the disc itself breathes instead.
            if let hint = hotspot.hint {
                Text(verbatim: hint)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color(red: 0.23, green: 0.16, blue: 0.07))
                    .padding(.horizontal, 13)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(Color.white.opacity(0.94)))
                    .overlay(
                        Capsule().stroke(Color(red: 0.85, green: 0.62, blue: 0.25).opacity(0.55), lineWidth: 1)
                    )
                    .shadow(color: .black.opacity(0.18), radius: 6, x: 0, y: 2)
                    .offset(y: disc / 2 + 24)
            }
        }
        .position(center)
        .offset(x: missShake)
        .contentShape(Circle().size(width: diameter, height: diameter).offset(x: center.x - diameter / 2, y: center.y - diameter / 2))
        .onTapGesture(perform: onTap)
        .accessibilityLabel(hotspot.hint ?? "Next page")
        .accessibilityIdentifier("puzzle.completion.hotspot")
        .onAppear {
            if reduceMotion {
                lifted = true
                return
            }
            // The object peels off the painting once, then bobs gently.
            withAnimation(.easeOut(duration: 0.7).delay(0.15)) {
                lifted = true
            }
            withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true)) {
                pulse = true
            }
        }
    }

    /// The hotspot region of the artwork, cropped to a feathered disc and
    /// lifted above the painting. The crop carries a ring of background
    /// with it; the feathered edge and the scale-up hide the seam, and the
    /// shadow underneath does the rest.
    @ViewBuilder
    private func floatingObject(diameter: CGFloat) -> some View {
        if let image {
            ZStack {
                Image(uiImage: image)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: rect.width, height: rect.height)
                    .offset(
                        x: (0.5 - hotspot.x) * rect.width,
                        y: (0.5 - hotspot.y) * rect.height
                    )
                // Specular sheen, top-left, like light catching a dome.
                Ellipse()
                    .fill(Color.white.opacity(0.35))
                    .frame(width: diameter * 0.52, height: diameter * 0.3)
                    .blur(radius: 10)
                    .offset(x: -diameter * 0.16, y: -diameter * 0.28)
                    .blendMode(.screen)
            }
            .frame(width: diameter, height: diameter)
            .clipShape(Circle())
            .mask {
                RadialGradient(
                    stops: [
                        .init(color: .white, location: 0.6),
                        .init(color: .white.opacity(0.5), location: 0.85),
                        .init(color: .clear, location: 1)
                    ],
                    center: .center,
                    startRadius: 0,
                    endRadius: diameter / 2
                )
            }
            .overlay {
                Circle()
                    .stroke(
                        LinearGradient(
                            colors: [
                                Color(red: 1, green: 0.88, blue: 0.5).opacity(pulse ? 0.95 : 0.55),
                                Color(red: 1, green: 0.8, blue: 0.35).opacity(pulse ? 0.8 : 0.4),
                                Color.white.opacity(0.1)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 2
                    )
                    .padding(1)
            }
            .scaleEffect(lifted ? (pulse ? 1.09 : 1.05) : 1)
            .offset(y: lifted ? (pulse ? -9 : -5) : 0)
            .shadow(color: .black.opacity(0.3), radius: pulse ? 16 : 10, x: 0, y: pulse ? 14 : 9)
        }
    }
}

// MARK: - Geometry

private struct StageGeometry {
    let canvas: CGSize
    let start: CGRect
    let end: CGRect
    let current: CGRect
    let cornerRadius: CGFloat

    init(size: CGSize, image: UIImage?, boardFrame: CGRect, overlayOrigin: CGPoint, expand: CGFloat) {
        canvas = size
        let fallbackAspect = PuzzleLevel.defaultImageAspect.height / PuzzleLevel.defaultImageAspect.width
        let aspect = image.map { $0.size.height / max($0.size.width, 1) } ?? fallbackAspect
        let expand = min(max(expand, 0), 1)

        let localBoard = CGRect(
            x: boardFrame.minX - overlayOrigin.x,
            y: boardFrame.minY - overlayOrigin.y,
            width: boardFrame.width,
            height: boardFrame.height
        )

        // Start: the board exactly as solved. boardFrame is the board area,
        // which can be larger than the board itself, so aspect-fit the image
        // inside it — that fitted rect is where the solved picture actually
        // sits. Starting from the raw area stretched the painting and made
        // it look enlarged the moment the overlay took over.
        let fittedStart: CGRect?
        if localBoard.width > 0, localBoard.height > 0 {
            let fittedWidth = min(localBoard.width, localBoard.height / max(aspect, 0.01))
            let fittedHeight = fittedWidth * aspect
            fittedStart = CGRect(
                x: localBoard.minX + (localBoard.width - fittedWidth) / 2,
                y: localBoard.minY + (localBoard.height - fittedHeight) / 2,
                width: fittedWidth,
                height: fittedHeight
            )
        } else {
            fittedStart = nil
        }

        // Final card: the original stage layout — even side margins, room
        // kept below for the caption and the action bar, aspect always the
        // image's own so the painting is never stretched. Width is capped at
        // the solved board's width: the settle only shrinks, never enlarges.
        let sideMargin: CGFloat = 24
        let topInset: CGFloat = 14
        let captionReserve: CGFloat = 132
        let chromeReserve: CGFloat = 118
        let availableHeight = max(0, size.height - topInset - captionReserve - chromeReserve - 12)
        let maxWidth = max(0, size.width - sideMargin * 2)
        var cardWidth = min(maxWidth, availableHeight / max(aspect, 0.01))
        if let fittedStart {
            cardWidth = min(cardWidth, fittedStart.width)
        }
        let cardHeight = cardWidth * aspect
        end = CGRect(
            x: (size.width - cardWidth) / 2,
            y: topInset + max(0, (availableHeight - cardHeight) / 2),
            width: cardWidth,
            height: cardHeight
        )
        start = fittedStart ?? end
        current = Self.lerp(start, end, expand)
        cornerRadius = 12 + 8 * expand
    }

    /// The final merge point in board-local coordinates.
    func contactPoint(lastPoint: CGPoint?) -> CGPoint {
        guard let lastPoint,
              lastPoint.x.isFinite, lastPoint.y.isFinite,
              start.width > 0, start.height > 0 else {
            return CGPoint(x: start.width / 2, y: start.height / 2)
        }
        return CGPoint(
            x: min(max(lastPoint.x, 0), start.width),
            y: min(max(lastPoint.y, 0), start.height)
        )
    }

    private static func lerp(_ a: CGRect, _ b: CGRect, _ t: CGFloat) -> CGRect {
        CGRect(
            x: a.minX + (b.minX - a.minX) * t,
            y: a.minY + (b.minY - a.minY) * t,
            width: a.width + (b.width - a.width) * t,
            height: a.height + (b.height - a.height) * t
        )
    }
}

// MARK: - Animatable helpers

/// Animates opacity as a bell curve over progress: hidden at both ends, visible
/// mid-way. Computed inside an Animatable modifier so it actually interpolates
/// (values derived from an animated state in the view body jump to the target).
private struct BellOpacity: Animatable, ViewModifier {
    var progress: CGFloat
    let peak: Double

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        let clamped = min(max(progress, 0), 1)
        content.opacity(peak * sin(Double(clamped) * .pi))
    }
}

// MARK: - Shapes

/// The grid seams of the board as a stroked path (internal boundaries only).
private struct SeamGridShape: Shape {
    let columns: Int
    let rows: Int

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let columns = max(columns, 1)
        let rows = max(rows, 1)
        if columns > 1 {
            for column in 1..<columns {
                let x = rect.minX + rect.width * CGFloat(column) / CGFloat(columns)
                path.move(to: CGPoint(x: x, y: rect.minY))
                path.addLine(to: CGPoint(x: x, y: rect.maxY))
            }
        }
        if rows > 1 {
            for row in 1..<rows {
                let y = rect.minY + rect.height * CGFloat(row) / CGFloat(rows)
                path.move(to: CGPoint(x: rect.minX, y: y))
                path.addLine(to: CGPoint(x: rect.maxX, y: y))
            }
        }
        return path
    }
}

/// Annulus that expands from the contact point; used as an even-odd mask.
private struct ExpandingRing: Shape {
    var progress: CGFloat
    let center: CGPoint
    let maxRadius: CGFloat
    let band: CGFloat

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let outer = max(1, maxRadius * progress)
        let inner = max(0, outer - band * (0.5 + 0.5 * progress))
        var path = Path()
        path.addEllipse(in: CGRect(x: center.x - outer, y: center.y - outer, width: outer * 2, height: outer * 2))
        if inner > 0.5 {
            path.addEllipse(in: CGRect(x: center.x - inner, y: center.y - inner, width: inner * 2, height: inner * 2))
        }
        return path
    }
}

// MARK: - Light sweep

private struct SweepBand: View {
    let progress: CGFloat

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let height = proxy.size.height
            let band = width * 0.62
            LinearGradient(
                stops: [
                    .init(color: .white.opacity(0), location: 0),
                    .init(color: Color(red: 1, green: 0.95, blue: 0.82).opacity(0.3), location: 0.25),
                    .init(color: Color(red: 1, green: 0.99, blue: 0.93).opacity(0.8), location: 0.5),
                    .init(color: Color(red: 1, green: 0.95, blue: 0.82).opacity(0.3), location: 0.75),
                    .init(color: .white.opacity(0), location: 1)
                ],
                startPoint: .leading,
                endPoint: .trailing
            )
            .frame(width: band, height: height * 1.35)
            .rotationEffect(.degrees(8))
            .position(x: -band * 0.6 + (width + band * 1.2) * progress, y: height / 2)
            .modifier(BellOpacity(progress: progress, peak: 1))
        }
    }
}

// MARK: - Buttons

private struct PressableButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.75 : 1)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

// MARK: - Details drawer

/// Stars and run stats, opened from the page capsule under the caption.
struct CompletionDetailsSheet: View {
    let pageNumber: Int
    let pageCount: Int
    let stars: Int
    let time: String
    let moves: Int
    let bestCombo: Int
    let isNewComboRecord: Bool
    let showsRunStats: Bool
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                ForEach(0..<3, id: \.self) { index in
                    Image(systemName: index < stars ? "star.fill" : "star")
                        .font(.system(size: 32, weight: .semibold))
                        .foregroundStyle(index < stars ? Color(red: 1, green: 0.77, blue: 0.24) : Color.primary.opacity(0.14))
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(stars) of 3 stars")
            .padding(.top, 18)

            Text("PAGE \(pageNumber) OF \(pageCount)")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.secondary)

            HStack(spacing: 8) {
                if showsRunStats {
                    statTile(value: time, label: "Time")
                    statTile(value: "\(moves)", label: "Moves")
                }
                if bestCombo >= 2 {
                    statTile(
                        value: "×\(bestCombo)",
                        label: "Best combo",
                        badge: isNewComboRecord ? "New record" : nil
                    )
                }
            }
            .padding(.top, 6)

            Spacer(minLength: 0)

            Button(action: onClose) {
                Text("Close")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Color.primary.opacity(0.9))
                    .frame(maxWidth: .infinity)
                    .frame(height: 46)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(Color.primary.opacity(0.07))
                    )
            }
            .buttonStyle(PressableButtonStyle())
            .accessibilityIdentifier("puzzle.details.close")
        }
        .padding(.horizontal, 22)
        .padding(.bottom, 18)
        .accessibilityIdentifier("puzzle.details")
    }

    private func statTile(value: String, label: LocalizedStringKey, badge: LocalizedStringKey? = nil) -> some View {
        VStack(spacing: 4) {
            Text(verbatim: value)
                .font(.system(size: 22, weight: .bold, design: .rounded).monospacedDigit())
            HStack(spacing: 4) {
                Text(label)
                if let badge {
                    Text(badge)
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Color.accentColor)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color.accentColor.opacity(0.14)))
                }
            }
            .font(.system(size: 11.5, weight: .semibold))
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color(uiColor: .secondarySystemBackground))
        )
        .accessibilityElement(children: .combine)
    }
}
