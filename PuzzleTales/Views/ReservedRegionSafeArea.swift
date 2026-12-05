import SwiftUI

/// Keeps manually positioned content clear of iPhone Duo's active fold
/// divisions and camera occlusions.
///
/// ScrollView, List, NavigationStack, NavigationSplitView and TabView adapt to
/// reserved regions by themselves. Only layouts that place views with a
/// GeometryReader / `.position` need to opt in — Apple's "displacement" pattern.
struct ReservedRegionSafeArea: ViewModifier {
    func body(content: Content) -> some View {
        GeometryReader { proxy in
            content.padding(proxy.reservedRegionInsets)
        }
    }
}

extension View {
    func reservedRegionSafeArea() -> some View {
        modifier(ReservedRegionSafeArea())
    }
}

/// A reserved region's frame plus the layout margins the system asks for.
struct AvoidedRegion {
    let frame: CGRect
    let margins: EdgeInsets
}

enum ReservedRegionLayout {
    /// Insets that shrink `size` to the largest rectangle which does not
    /// intersect any avoided region. Each region displaces content to the side
    /// with the most remaining space, so the fold never cuts through a control.
    static func insets(size: CGSize, avoiding regions: [AvoidedRegion]) -> EdgeInsets {
        let full = CGRect(origin: .zero, size: size)
        var usable = full

        for region in regions {
            let m = region.margins
            let avoided = CGRect(
                x: region.frame.minX - m.leading,
                y: region.frame.minY - m.top,
                width: region.frame.width + m.leading + m.trailing,
                height: region.frame.height + m.top + m.bottom
            ).intersection(usable)
            guard !avoided.isNull, !avoided.isEmpty else { continue }

            let sides = [
                CGRect(x: usable.minX, y: usable.minY,
                       width: max(0, avoided.minX - usable.minX), height: usable.height),
                CGRect(x: avoided.maxX, y: usable.minY,
                       width: max(0, usable.maxX - avoided.maxX), height: usable.height),
                CGRect(x: usable.minX, y: usable.minY,
                       width: usable.width, height: max(0, avoided.minY - usable.minY)),
                CGRect(x: usable.minX, y: avoided.maxY,
                       width: usable.width, height: max(0, usable.maxY - avoided.maxY))
            ]
            usable = sides.max { $0.width * $0.height < $1.width * $1.height } ?? usable
        }

        return EdgeInsets(
            top: usable.minY,
            leading: usable.minX,
            bottom: full.maxY - usable.maxY,
            trailing: full.maxX - usable.maxX
        )
    }
}

private extension GeometryProxy {
    /// Active fold / camera regions in this proxy's coordinate space.
    /// Older systems have no reserved regions.
    var reservedRegionInsets: EdgeInsets {
        guard #available(iOS 27.1, *) else { return EdgeInsets() }
        let regions = (reservedRegions(kind: .division)
                       + reservedRegions(kind: .occlusion))
            .filter(\.isActive)
            .map { AvoidedRegion(frame: $0.frame, margins: $0.margins) }
        return ReservedRegionLayout.insets(size: size, avoiding: regions)
    }
}
