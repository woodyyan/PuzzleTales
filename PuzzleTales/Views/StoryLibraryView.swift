import SwiftUI

struct StoryLibraryView: View {
    @StateObject private var viewModel = LibraryViewModel()
    @EnvironmentObject private var progressStore: ProgressStore
    @State private var isSettingsPresented = false

    let imageStore: StoryImageStore

    var body: some View {
        NavigationStack {
            Group {
                if let loadError = viewModel.loadError {
                    ContentUnavailableView(
                        "Stories Unavailable",
                        systemImage: "exclamationmark.triangle",
                        description: Text(loadError)
                    )
                } else {
                    ScrollView {
                        LazyVGrid(
                            columns: [GridItem(.adaptive(minimum: 300), spacing: 18)],
                            spacing: 18
                        ) {
                            ForEach(viewModel.stories) { story in
                                NavigationLink {
                                    StoryDetailView(story: story, imageStore: imageStore)
                                } label: {
                                    StoryCard(
                                        story: story,
                                        image: imageStore.image(named: story.coverImage),
                                        completedCount: progressStore.completedCount(in: story)
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 20)
                        .padding(.vertical, 12)
                    }
                    .scrollContentBackground(.hidden)
                }
            }
            .appScreenBackground()
            .navigationTitle("Puzzle Tales")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        isSettingsPresented = true
                    } label: {
                        Image(systemName: "gearshape")
                    }
                    .accessibilityLabel("Settings")
                }
            }
            .sheet(isPresented: $isSettingsPresented) {
                SettingsView()
                    .presentationDetents([.medium])
            }
        }
        .task {
            viewModel.load()
            SoundService.shared.prepareBackgroundMusic()
        }
    }
}

private struct StoryCard: View {
    let story: Story
    let image: UIImage?
    let completedCount: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .bottomLeading) {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(maxWidth: .infinity)
                        .frame(height: 170)
                        .clipped()
                        // scaledToFill overflows; keep touches inside the frame.
                        .contentShape(Rectangle())
                } else {
                    Color.secondary.opacity(0.12)
                        .frame(height: 170)
                }

                LinearGradient(
                    colors: [.clear, .black.opacity(0.56)],
                    startPoint: .center,
                    endPoint: .bottom
                )
                .frame(height: 170)

                VStack(alignment: .leading, spacing: 4) {
                    Text(story.title)
                        .font(.headline)
                        .foregroundStyle(.white)
                    Text(story.subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.86))
                        .lineLimit(2)
                }
                .padding(16)
            }

            HStack {
                Label("\(story.pages.count) puzzles", systemImage: "puzzlepiece.extension")
                Spacer()
                Text(verbatim: "\(completedCount)/\(story.pages.count)")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.tint)
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .padding(16)
        }
        .background(Color.appCard)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Color.primary.opacity(0.08), lineWidth: 1)
        }
        .accessibilityElement(children: .combine)
    }
}