import SwiftUI
import CoreImage
import CoreImage.CIFilterBuiltins

/// Branded share card + sequel wish (1.5).
/// Sharing sends only the finished artwork as a small branded card —
/// never progress, stars or times.
enum ShareCardRenderer {
    static let storeURL = "https://apps.apple.com/app/puzzle-tales-cozy-jigsaw/id6842017955"

    /// Small QR to the App Store page, shown instead of the raw URL.
    static let qrCodeImage: UIImage? = {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(storeURL.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage else { return nil }
        let scaled = output.transformed(by: CGAffineTransform(scaleX: 12, y: 12))
        let context = CIContext()
        guard let cg = context.createCGImage(scaled, from: scaled.extent) else { return nil }
        return UIImage(cgImage: cg)
    }()

    @MainActor
    static func makeFile(
        image: UIImage,
        title: String,
        caption: String? = nil,
        sceneNumber: Int? = nil,
        sceneTotal: Int? = nil,
        fileName: String
    ) -> URL? {
        let renderer = ImageRenderer(content: ShareCardView(
            image: image,
            title: title,
            caption: caption,
            sceneNumber: sceneNumber,
            sceneTotal: sceneTotal
        ))
        // Render at 3x so the artwork stays crisp when the card is
        // opened full-screen — the picture is the point of sharing.
        renderer.scale = 3
        guard let rendered = renderer.uiImage,
              let data = rendered.jpegData(compressionQuality: 0.95) else { return nil }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(fileName)
        do {
            try data.write(to: url)
            return url
        } catch {
            return nil
        }
    }
}

/// A film still worth keeping: the artwork fills the card edge to
/// edge — people share it to see the picture big and clear — with
/// the story title, this scene's line and the brand row kept compact
/// underneath, like a caption strip on a collectible frame.
private struct ShareCardView: View {
    let image: UIImage
    let title: String
    let caption: String?
    let sceneNumber: Int?
    let sceneTotal: Int?

    private let gold = Color(red: 0.85, green: 0.68, blue: 0.38)
    private let cream = Color(red: 0.96, green: 0.92, blue: 0.84)

    var body: some View {
        VStack(spacing: 10) {
            filmStill

            VStack(spacing: 4) {
                Text(verbatim: title)
                    .font(.system(size: 21, weight: .semibold, design: .serif))
                    .foregroundStyle(cream)
                    .multilineTextAlignment(.center)
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)

                if let caption, !caption.isEmpty {
                    Text(verbatim: "\u{201C}\(caption)\u{201D}")
                        .font(.system(size: 14.5, design: .serif).italic())
                        .foregroundStyle(cream.opacity(0.82))
                        .multilineTextAlignment(.center)
                        .lineSpacing(2)
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                        .padding(.horizontal, 8)
                }

                if let sceneNumber, let sceneTotal, sceneTotal > 1 {
                    Text("Scene \(sceneNumber) of \(sceneTotal)")
                        .font(.system(size: 10, weight: .semibold))
                        .tracking(1.8)
                        .textCase(.uppercase)
                        .foregroundStyle(gold.opacity(0.85))
                }
            }

            Rectangle().fill(gold.opacity(0.3)).frame(height: 1)

            brandRow
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 14)
        .frame(width: 560)
        .background(Color(red: 0.04, green: 0.035, blue: 0.03))
        .overlay {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .strokeBorder(gold.opacity(0.55), lineWidth: 1.5)
                .padding(6)
        }
    }

    /// The artwork as a film frame: slim sprocket holes down both
    /// sides, thin gold frame, barely rounded corners. The holes are
    /// kept narrow so the picture itself gets nearly the full width.
    private var filmStill: some View {
        HStack(spacing: 6) {
            sprockets
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .strokeBorder(gold.opacity(0.7), lineWidth: 1.5)
                }
            sprockets
        }
    }

    private var sprockets: some View {
        VStack(spacing: 18) {
            ForEach(0..<22, id: \.self) { _ in
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(cream.opacity(0.16))
                    .frame(width: 7, height: 16)
            }
        }
        .accessibilityHidden(true)
    }

    /// Brand row: same logo, name, tagline and QR as before,
    /// compact so the artwork keeps the room.
    private var brandRow: some View {
        HStack(spacing: 10) {
            Image("LaunchLogo")
                .resizable()
                .scaledToFit()
                .frame(width: 36, height: 36)
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: "Puzzle Tales")
                    .font(.system(size: 16, weight: .bold, design: .serif))
                    .foregroundStyle(cream)
                Text("A movie you piece together")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(cream.opacity(0.55))
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            if let qr = ShareCardRenderer.qrCodeImage {
                Image(uiImage: qr)
                    .interpolation(.none)
                    .resizable()
                    .frame(width: 46, height: 46)
                    .padding(4)
                    .background(.white, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 2)
    }
}

/// "Wish for a sequel" sheet: pick sequel / new theme, then hand a
/// pre-filled mail to the system mail app. No backend, no account.
struct WishSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    /// Story the wish is about; nil for a general new-theme wish.
    let storyTitle: String?

    @State private var wantsSequel = true
    @State private var idea = ""

    var body: some View {
        NavigationStack {
            Form {
                if let storyTitle {
                    Section {
                        Picker("Wish", selection: $wantsSequel) {
                            Text("Sequel to this story").tag(true)
                            Text("A new story idea").tag(false)
                        }
                        .pickerStyle(.inline)
                        .labelsHidden()
                    } header: {
                        Text(verbatim: storyTitle)
                    }
                }
                if storyTitle == nil || !wantsSequel {
                    Section {
                        TextField("One line is enough", text: $idea, axis: .vertical)
                            .lineLimit(2...4)
                    } header: {
                        Text("Your idea")
                    }
                }
                Section {
                    Button {
                        send()
                    } label: {
                        Label("Send by Mail", systemImage: "envelope")
                            .frame(maxWidth: .infinity)
                    }
                    .disabled(storyTitle == nil || !wantsSequel ? idea.trimmingCharacters(in: .whitespaces).isEmpty : false)
                } footer: {
                    Text("Wishes aren't guaranteed — the most-wished stories come first.")
                }
            }
            .navigationTitle("Wish for a Sequel")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .accessibilityIdentifier("wish.sheet")
    }

    private func send() {
        let subject: String
        let body: String
        if wantsSequel, let storyTitle {
            subject = String(localized: "Sequel wish: \(storyTitle)")
            body = String(localized: "I'd love a sequel to “\(storyTitle)”!")
        } else {
            subject = String(localized: "Story idea for Puzzle Tales")
            body = idea.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        var components = URLComponents()
        components.scheme = "mailto"
        components.path = "easystudio@outlook.com"
        components.queryItems = [
            URLQueryItem(name: "subject", value: subject),
            URLQueryItem(name: "body", value: body)
        ]
        if let url = components.url {
            openURL(url)
            dismiss()
        }
    }
}
