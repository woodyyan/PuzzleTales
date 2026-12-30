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
    static func makeFile(image: UIImage, title: String, fileName: String) -> URL? {
        let renderer = ImageRenderer(content: ShareCardView(image: image, title: title))
        renderer.scale = 2
        guard let rendered = renderer.uiImage,
              let data = rendered.jpegData(compressionQuality: 0.92) else { return nil }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(fileName)
        do {
            try data.write(to: url)
            return url
        } catch {
            return nil
        }
    }
}

private struct ShareCardView: View {
    let image: UIImage
    let title: String

    var body: some View {
        VStack(spacing: 14) {
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            Text(title)
                .font(.system(size: 22, weight: .semibold, design: .serif))
                .foregroundStyle(Color(red: 0.25, green: 0.2, blue: 0.16))
                .multilineTextAlignment(.center)
                .lineLimit(2)
            HStack(spacing: 12) {
                Image("LaunchLogo")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 46, height: 46)
                    .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: "Puzzle Tales")
                        .font(.system(size: 19, weight: .bold, design: .serif))
                        .foregroundStyle(Color(red: 0.25, green: 0.2, blue: 0.16))
                    Text("A movie you piece together")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Color(red: 0.55, green: 0.5, blue: 0.44))
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                if let qr = ShareCardRenderer.qrCodeImage {
                    Image(uiImage: qr)
                        .interpolation(.none)
                        .resizable()
                        .frame(width: 58, height: 58)
                        .padding(5)
                        .background(.white, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, 4)
        }
        .padding(22)
        .frame(width: 540)
        .background(Color(red: 0.98, green: 0.95, blue: 0.89))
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
