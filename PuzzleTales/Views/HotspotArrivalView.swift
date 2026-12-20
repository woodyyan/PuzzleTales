import SwiftUI
import UIKit

/// Shared warm light at the cut between two hotspot pages. The dive ends
/// flooded with this light; the arrival opens out of the very same colour,
/// so the page swap hides inside one continuous camera move.
enum HotspotJourney {
    static let light = Color(red: 1, green: 0.93, blue: 0.78)
}

/// Camera arrival after diving through a glowing hotspot.
///
/// The screen starts as solid warm light. An iris opens from the centre of
/// the next picture while that picture pulls back from a close-up to its
/// resting board frame — the mirror image of the dive — then hands over to
/// the playable board underneath with a short cross-fade.
struct HotspotArrivalView: View {
    let image: UIImage
    /// Fitted artwork rect of the next board, in local coordinates.
    /// `.zero` until the board has laid out; the view holds the light until then.
    let boardRect: CGRect
    let reduceMotion: Bool
    let onFinished: () -> Void

    @State private var progress: CGFloat = 0
    @State private var fadeOut: CGFloat = 0
    @State private var journey: Task<Void, Never>?
    @State private var fallback: Task<Void, Never>?

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                HotspotJourney.light
                if boardRect.width > 0 {
                    ArrivalStage(
                        progress: progress,
                        image: image,
                        boardRect: boardRect,
                        canvas: proxy.size
                    )
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .opacity(1 - fadeOut)
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .onAppear { startIfReady() }
        .onChange(of: boardRect) { _, _ in startIfReady() }
        .onDisappear {
            journey?.cancel()
            fallback?.cancel()
        }
    }

    /// Starts the shot once the board rect is known. Deliberately not a
    /// `.task(id:)`: a late layout pass changes `boardRect` and would cancel
    /// the in-flight sleep, leaving the light on screen forever.
    private func startIfReady() {
        guard journey == nil else { return }
        if reduceMotion {
            journey = Task { @MainActor in onFinished() }
            return
        }
        guard boardRect.width > 0 else {
            // Safety net: if the board never reports a frame, never trap the
            // player under the light.
            if fallback == nil {
                fallback = Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 450_000_000)
                    guard !Task.isCancelled, journey == nil else { return }
                    onFinished()
                }
            }
            return
        }
        fallback?.cancel()
        fallback = nil
        journey = Task { @MainActor in
            // Let the board settle underneath before opening the iris.
            try? await Task.sleep(nanoseconds: 70_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.linear(duration: 1.05)) { progress = 1 }
            try? await Task.sleep(nanoseconds: 1_060_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.34)) { fadeOut = 1 }
            try? await Task.sleep(nanoseconds: 340_000_000)
            guard !Task.isCancelled else { return }
            onFinished()
        }
    }
}

/// Animatable stage: iris radius and picture scale both derive from a single
/// interpolated progress so they stay in step frame by frame.
private struct ArrivalStage: View, Animatable {
    var progress: CGFloat
    let image: UIImage
    let boardRect: CGRect
    let canvas: CGSize

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        let t = min(max(progress, 0), 1)
        // Zoom-out: fast first, gentle landing.
        let zoomOut = 1 - pow(1 - t, 3.0)
        let scale = 1 + 1.7 * (1 - zoomOut)
        // Iris: opens a touch faster than the zoom so the map is revealed
        // early and then settles.
        let iris = 1 - pow(1 - t, 2.3)
        let centre = CGPoint(x: boardRect.midX, y: boardRect.midY)
        let maxRadius = farthestCorner(from: centre, in: canvas) * 1.05
        let minRadius = min(canvas.width, canvas.height) * 0.045
        let radius = minRadius + (maxRadius - minRadius) * iris
        let diameter = radius * 2

        return ZStack {
            // Masked group shares the canvas coordinate space so the iris is
            // always centred on the board, whatever the board's offset is.
            ZStack {
                Image(uiImage: image)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: boardRect.width, height: boardRect.height)
                    .scaleEffect(scale)
                    .blur(radius: (1 - zoomOut) * 2.2)
                    .position(centre)
            }
            .frame(width: canvas.width, height: canvas.height)
            .mask(
                Circle()
                    .frame(width: diameter, height: diameter)
                    .position(centre)
            )
            // Soft glowing rim on the iris edge while it opens.
            Circle()
                .stroke(Color.white.opacity(0.85), lineWidth: 3)
                .frame(width: diameter, height: diameter)
                .blur(radius: 5)
                .opacity(Double(pow(1 - t, 1.4)))
                .position(centre)
        }
        .frame(width: canvas.width, height: canvas.height)
    }

    private func farthestCorner(from point: CGPoint, in size: CGSize) -> CGFloat {
        let dx = max(point.x, size.width - point.x)
        let dy = max(point.y, size.height - point.y)
        return sqrt(dx * dx + dy * dy)
    }
}
