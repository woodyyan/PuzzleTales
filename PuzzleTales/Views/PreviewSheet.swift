import SwiftUI

struct PreviewSheet: View {
    @Environment(\.dismiss) private var dismiss

    let image: UIImage?
    let caption: String

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()

                VStack(spacing: 18) {
                    if let image {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFit()
                            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    } else {
                        ContentUnavailableView(
                            "Preview Unavailable",
                            systemImage: "photo",
                            description: Text("The puzzle image could not be loaded.")
                        )
                    }

                    Text(caption)
                        .font(.body)
                        .foregroundStyle(.white.opacity(0.86))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 24)
                }
                .padding(20)
                .reservedRegionSafeArea()
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close") { dismiss() }
                }
            }
        }
    }
}
