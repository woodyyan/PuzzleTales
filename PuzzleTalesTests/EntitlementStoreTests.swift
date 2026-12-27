import Testing
@testable import PuzzleTales

@MainActor
struct EntitlementStoreTests {

    @Test func freeStoriesAreUnlockedWithoutPurchase() {
        let store = EntitlementStore(defaults: nil, grandfatheredOverride: false)
        for id in EntitlementStore.freeStoryIDs {
            #expect(store.isUnlocked(storyID: id))
        }
        #expect(store.isUnlocked(bigPictureID: "seapost"))
        #expect(!store.isUnlocked(storyID: "balloon"))
        #expect(!store.isUnlocked(bigPictureID: "town"))
    }

    @Test func grandfatheredPlayersKeepWholeCatalog() {
        let store = EntitlementStore(defaults: nil, grandfatheredOverride: true)
        #expect(store.isUnlocked(storyID: "balloon"))
        #expect(store.isUnlocked(bigPictureID: "town"))
    }

    @Test func completeEditionUnlocksBaseCatalog() {
        let store = EntitlementStore(
            defaults: nil,
            grandfatheredOverride: false,
            ownedProductIDs: [EntitlementStore.completeProductID]
        )
        #expect(store.hasCompleteEdition)
        #expect(!store.hasSupporterEdition)
        #expect(store.isUnlocked(storyID: "balloon"))
        #expect(store.isUnlocked(bigPictureID: "town"))
    }

    @Test func supporterEditionIncludesComplete() {
        let store = EntitlementStore(
            defaults: nil,
            grandfatheredOverride: false,
            ownedProductIDs: [EntitlementStore.supporterProductID]
        )
        #expect(store.hasCompleteEdition)
        #expect(store.hasSupporterEdition)
        #expect(store.isUnlocked(storyID: "balloon"))
    }
}
