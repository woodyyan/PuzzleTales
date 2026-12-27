import Combine
import Foundation
import StoreKit

/// Paywall entitlements for the 1.4 pricing model (decided 2026-12-27):
///
/// - Six stories are free forever (see `freeStoryIDs` /
///   `freeBigPictureIDs`); the free pool grows by one older story per
///   new season, so this list only ever gains entries.
/// - Complete Edition unlocks every story released up to the purchase
///   date (a rolling catalog). Later seasons are sold as season packs,
///   so early buyers buy new content instead of paying twice, and a
///   new player at season 7 still unlocks everything with one purchase.
/// - Supporter Edition is Complete plus the next season after purchase,
///   wallpapers and a credits mention.
/// - Players who already had progress before the paywall shipped keep
///   the whole pre-paywall catalog (`isGrandfathered`): stories that
///   were free are never locked retroactively.
///
/// All products are non-consumable. Entitlements are cached in
/// UserDefaults so the library stays correct offline; StoreKit is the
/// source of truth and refreshes the cache on launch and on every
/// transaction update.
@MainActor
final class EntitlementStore: ObservableObject {

    // MARK: - Catalog configuration

    static let completeProductID = "com.woodystudio.PuzzleTales.complete"
    static let supporterProductID = "com.woodystudio.PuzzleTales.supporter"

    static func seasonProductID(_ season: Int) -> String {
        String(format: "com.woodystudio.PuzzleTales.season%02d", season)
    }

    /// Free stories, chosen by Woody 2026-12-27: a series opener (sky),
    /// four hotspot stories covering the Japanese/Korean market fits
    /// (mill/whale), plus underglow and cat.
    static let freeStoryIDs: Set<String> = [
        "sky", "underglow", "whale", "cat", "mill",
    ]

    /// The seapost big picture is free so players meet the 3x3 mode;
    /// the town big picture belongs to the Complete catalog.
    static let freeBigPictureIDs: Set<String> = ["seapost"]

    /// Story ID -> season number for stories sold in season packs.
    /// Stories absent here are part of the base Complete catalog.
    /// Fill in when season 1 content lands, together with its
    /// release date below.
    static let storySeasons: [String: Int] = [:]

    /// Season number -> release date. Complete Edition covers seasons
    /// released on or before its purchase date.
    static let seasonReleaseDates: [Int: Date] = [:]

    /// Products offered in the paywall, in display order. Season packs
    /// appear once their content exists in `storySeasons`.
    static var offeredProductIDs: [String] {
        var ids = [completeProductID, supporterProductID]
        let seasons = Set(storySeasons.values).sorted()
        ids.append(contentsOf: seasons.map(seasonProductID))
        return ids
    }

    // MARK: - State

    @Published private(set) var ownedProductIDs: Set<String>
    @Published private(set) var products: [Product] = []
    @Published private(set) var isGrandfathered: Bool
    @Published private(set) var isPurchasing = false
    @Published var purchaseError: String?

    private var purchaseDates: [String: Date]
    private let defaults: UserDefaults?
    private var updatesTask: Task<Void, Never>?

    private enum Keys {
        static let owned = "puzzle-tales.entitlements.owned.v1"
        static let purchaseDates = "puzzle-tales.entitlements.purchaseDates.v1"
        static let grandfathered = "puzzle-tales.entitlements.grandfathered.v1"
        static let grandfatherEvaluated = "puzzle-tales.entitlements.grandfatherEvaluated.v1"
        // ProgressStore's keys, read once to detect pre-paywall players.
        static let progress = "puzzle-tales.progress.v1"
        static let bigPictureProgress = "puzzle-tales.bigpicture.v1"
    }

    /// - Parameters:
    ///   - defaults: pass nil for sessions that must not read or write
    ///     real entitlements (screenshot fixtures, tests).
    ///   - grandfatheredOverride: forces the grandfathered flag,
    ///     skipping first-launch detection.
    ///   - ownedProductIDs: seeds owned products (tests).
    init(
        defaults: UserDefaults? = .standard,
        grandfatheredOverride: Bool? = nil,
        ownedProductIDs: Set<String> = []
    ) {
        self.defaults = defaults
        if let grandfatheredOverride {
            self.isGrandfathered = grandfatheredOverride
        } else if let defaults, defaults.bool(forKey: Keys.grandfatherEvaluated) {
            self.isGrandfathered = defaults.bool(forKey: Keys.grandfathered)
        } else {
            // First launch with the paywall: anyone who already has
            // saved progress played while everything was free, so the
            // base catalog stays theirs. Evaluated exactly once, before
            // a new player can create progress of their own.
            let hadProgress = defaults?.data(forKey: Keys.progress) != nil
                || defaults?.data(forKey: Keys.bigPictureProgress) != nil
            self.isGrandfathered = hadProgress
            defaults?.set(hadProgress, forKey: Keys.grandfathered)
            defaults?.set(true, forKey: Keys.grandfatherEvaluated)
        }
        let cachedOwned = defaults?.stringArray(forKey: Keys.owned) ?? []
        self.ownedProductIDs = Set(cachedOwned).union(ownedProductIDs)
        if let raw = defaults?.dictionary(forKey: Keys.purchaseDates) as? [String: Double] {
            self.purchaseDates = raw.mapValues { Date(timeIntervalSince1970: $0) }
        } else {
            self.purchaseDates = [:]
        }
    }

    deinit {
        updatesTask?.cancel()
    }

    // MARK: - Access checks

    var hasCompleteEdition: Bool {
        ownedProductIDs.contains(Self.completeProductID)
            || ownedProductIDs.contains(Self.supporterProductID)
    }

    var hasSupporterEdition: Bool {
        ownedProductIDs.contains(Self.supporterProductID)
    }

    func isUnlocked(storyID: String) -> Bool {
        if isGrandfathered || Self.freeStoryIDs.contains(storyID) {
            return true
        }
        guard let season = Self.storySeasons[storyID] else {
            return hasCompleteEdition
        }
        if ownedProductIDs.contains(Self.seasonProductID(season)) {
            return true
        }
        if completeCovers(season: season) {
            return true
        }
        // Supporter Edition includes the first season released after
        // its purchase.
        if hasSupporterEdition, season == supporterBonusSeason {
            return true
        }
        return false
    }

    func isUnlocked(bigPictureID: String) -> Bool {
        isGrandfathered
            || Self.freeBigPictureIDs.contains(bigPictureID)
            || hasCompleteEdition
    }

    /// Whether Complete/Supporter was bought after this season shipped,
    /// i.e. the season was part of the catalog at purchase time.
    private func completeCovers(season: Int) -> Bool {
        guard hasCompleteEdition,
              let releaseDate = Self.seasonReleaseDates[season]
        else { return false }
        let purchaseDate = [Self.completeProductID, Self.supporterProductID]
            .compactMap { purchaseDates[$0] }
            .min()
        guard let purchaseDate else {
            // Owned from cache without a recorded date (should not
            // happen once StoreKit has refreshed): be generous rather
            // than locking a paying player out.
            return true
        }
        return releaseDate <= purchaseDate
    }

    private var supporterBonusSeason: Int? {
        guard let purchaseDate = purchaseDates[Self.supporterProductID] else {
            return Self.seasonReleaseDates.keys.min()
        }
        return Self.seasonReleaseDates
            .filter { $0.value > purchaseDate }
            .keys.min()
    }

    func product(for productID: String) -> Product? {
        products.first { $0.id == productID }
    }

    func isOwned(_ productID: String) -> Bool {
        ownedProductIDs.contains(productID)
    }

    // MARK: - StoreKit

    /// Loads products, refreshes entitlements and starts listening for
    /// transaction updates (Ask to Buy approvals, refunds, purchases
    /// made on another device). Safe to call once at launch.
    func start() {
        guard updatesTask == nil else { return }
        updatesTask = Task { [weak self] in
            for await update in Transaction.updates {
                guard let self else { return }
                if case .verified(let transaction) = update {
                    await transaction.finish()
                }
                await self.refreshEntitlements()
            }
        }
        Task { [weak self] in
            await self?.loadProducts()
            await self?.refreshEntitlements()
        }
    }

    func loadProducts() async {
        do {
            let loaded = try await Product.products(for: Self.offeredProductIDs)
            products = Self.offeredProductIDs.compactMap { id in
                loaded.first { $0.id == id }
            }
        } catch {
            // Offline or products not yet created in App Store Connect:
            // the paywall shows fallback prices and disables buying.
            products = []
        }
    }

    func refreshEntitlements() async {
        var owned: Set<String> = []
        var dates: [String: Date] = [:]
        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result,
                  transaction.revocationDate == nil
            else { continue }
            owned.insert(transaction.productID)
            dates[transaction.productID] = transaction.purchaseDate
        }
        // Keep cache-only entries StoreKit could not confirm while
        // offline: currentEntitlements is local and authoritative, so
        // an empty result with a non-empty cache means a fresh install
        // that has not restored yet, not a refund. Refunds arrive via
        // Transaction.updates with a revocation date and are applied
        // there before this refresh runs.
        if !owned.isEmpty || ownedProductIDs.isEmpty {
            ownedProductIDs = owned
            purchaseDates.merge(dates) { _, new in new }
            persist()
        }
    }

    func purchase(_ product: Product) async {
        guard !isPurchasing else { return }
        isPurchasing = true
        purchaseError = nil
        defer { isPurchasing = false }
        do {
            let result = try await product.purchase()
            switch result {
            case .success(let verification):
                if case .verified(let transaction) = verification {
                    ownedProductIDs.insert(transaction.productID)
                    purchaseDates[transaction.productID] = transaction.purchaseDate
                    persist()
                    await transaction.finish()
                }
                await refreshEntitlements()
            case .userCancelled, .pending:
                break
            @unknown default:
                break
            }
        } catch {
            purchaseError = error.localizedDescription
        }
    }

    func restorePurchases() async {
        purchaseError = nil
        do {
            try await AppStore.sync()
            await refreshEntitlements()
        } catch {
            purchaseError = error.localizedDescription
        }
    }

    private func persist() {
        guard let defaults else { return }
        defaults.set(Array(ownedProductIDs), forKey: Keys.owned)
        defaults.set(
            purchaseDates.mapValues { $0.timeIntervalSince1970 },
            forKey: Keys.purchaseDates
        )
    }
}
