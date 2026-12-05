import SwiftUI

struct StoryDetailView: View {
    @EnvironmentObject private var progressStore: ProgressStore

    let story: Story
    let imageStore: StoryImageStore

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                StoryHeader(story: story, image: imageStore.image(named: story.coverImage))

                VStack(alignment: .leading, spacing: 12) {
                    Text("Story Path")
                        .font(.title3.weight(.semibold))

                    ForEach(Array(story.pages.enumerated()), id: \.element.id) { index, level in
                        let unlocked = progressStore.isUnlocked(levelIndex: index, in: story)

                        NavigationLink {
                            StoryPuzzleFlowView(
                                story: story,
                                startIndex: index,
                                imageStore: imageStore
                            )
                        } label: {
                            StoryLevelRow(
                                level: level,
                                index: index,
                                image: imageStore.image(named: level.imageName),
                                stars: progressStore.stars(for: level.id),
                                isUnlocked: unlocked
                            )
                        }
                        .buttonStyle(.plain)
                        .disabled(!unlocked)
                    }
                }
            }
            .padding(20)
        }
        .scrollContentBackground(.hidden)
        .appScreenBackground()
        .navigationTitle(story.title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct StoryHeader: View {
    let story: Story
    let image: UIImage?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(maxWidth: .infinity)
                    .frame(height: 220)
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .contentShape(Rectangle())
                    .allowsHitTesting(false)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(story.title)
                    .font(.largeTitle.weight(.bold))
                Text(story.subtitle)
                    .font(.body)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

private struct StoryLevelRow: View {
    let level: PuzzleLevel
    let index: Int
    let image: UIImage?
    let stars: Int
    let isUnlocked: Bool

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(isUnlocked ? Color.accentColor : Color.secondary.opacity(0.18))
                    .frame(width: 44, height: 44)
                Text(verbatim: "\(index + 1)")
                    .font(.headline)
                    .foregroundStyle(isUnlocked ? .white : .secondary)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(level.caption)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.primary)
                    .lineLimit(2)

                HStack(spacing: 4) {
                    ForEach(0..<3, id: \.self) { starIndex in
                        Image(systemName: starIndex < stars ? "star.fill" : "star")
                            .font(.caption)
                            .foregroundStyle(starIndex < stars ? .yellow : .secondary)
                    }
                }
            }

            Spacer(minLength: 8)

            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 56, height: 76)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .contentShape(Rectangle())
                    .grayscale(isUnlocked ? 0 : 0.8)
                    .opacity(isUnlocked ? 1 : 0.45)
            }

            Image(systemName: isUnlocked ? "chevron.right" : "lock.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
        }
        .padding(12)
        .background(Color.appCard)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .opacity(isUnlocked ? 1 : 0.72)
    }
}