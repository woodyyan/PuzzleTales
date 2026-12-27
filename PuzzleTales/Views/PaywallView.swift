import StoreKit
import SwiftUI

/// One-time-purchase paywall: Complete Edition, Supporter Edition and
/// any season packs whose content has shipped. No subscription, no ads,
/// works offline once purchased. Presented when a locked story is
/// tapped, and from Settings.
struct PaywallView: View {
    @EnvironmentObject private var entitlements: EntitlementStore
    @Environment(\.dismiss) private var dismiss

    /// Title of the locked story that led here, if any.
    var lockedTitle: String? = nil

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    header
                    ForEach(EntitlementStore.offeredProductIDs, id: \.self) { productID in
                        productCard(productID: productID)
                    }
                    restoreRow
                    Text("One-time purchase. No subscription, no ads. Purchased stories stay yours and work offline.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .padding(20)
            }
            .scrollContentBackground(.hidden)
            .appScreenBackground()
            .navigationTitle("Unlock Stories")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
            .alert(
                "Purchase Failed",
                isPresented: Binding(
                    get: { entitlements.purchaseError != nil },
                    set: { if !$0 { entitlements.purchaseError = nil } }
                )
            ) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(entitlements.purchaseError ?? "")
            }
        }
        .task {
            if entitlements.products.isEmpty {
                await entitlements.loadProducts()
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: "books.vertical.fill")
                .font(.largeTitle)
                .foregroundStyle(Color.accentColor)
                .accessibilityHidden(true)
            if let lockedTitle {
                Text("\(lockedTitle) is part of the full collection.")
                    .font(.title3.weight(.semibold))
            } else {
                Text("Enjoy the full collection.")
                    .font(.title3.weight(.semibold))
            }
            Text("Six stories are free forever. Unlock the rest whenever you like — at your own pace, with no timers.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private func productCard(productID: String) -> some View {
        let product = entitlements.product(for: productID)
        let owned = entitlements.isOwned(productID)
            || (productID == EntitlementStore.completeProductID
                && entitlements.hasSupporterEdition)
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(productTitle(productID))
                    .font(.headline)
                Spacer()
                if owned {
                    Label("Unlocked", systemImage: "checkmark.circle.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.green)
                } else if let product {
                    Text(product.displayPrice)
                        .font(.headline)
                        .foregroundStyle(Color.accentColor)
                }
            }
            Text(productDescription(productID))
                .font(.subheadline)
                .foregroundStyle(.secondary)
            if !owned {
                Button {
                    if let product {
                        Task { await entitlements.purchase(product) }
                    }
                } label: {
                    Group {
                        if entitlements.isPurchasing {
                            ProgressView()
                        } else {
                            Text(product == nil ? "Loading…" : "Unlock")
                                .font(.headline)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                }
                .buttonStyle(.borderedProminent)
                .disabled(product == nil || entitlements.isPurchasing)
                .accessibilityIdentifier("paywall.buy.\(productID)")
            }
        }
        .padding(16)
        .background(Color.appCard, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(Color.primary.opacity(0.08), lineWidth: 1)
        }
    }

    private var restoreRow: some View {
        Button {
            Task { await entitlements.restorePurchases() }
        } label: {
            Label("Restore Purchases", systemImage: "arrow.clockwise")
                .font(.subheadline.weight(.semibold))
        }
        .accessibilityIdentifier("paywall.restore")
    }

    private func productTitle(_ productID: String) -> LocalizedStringKey {
        switch productID {
        case EntitlementStore.completeProductID:
            return "Complete Edition"
        case EntitlementStore.supporterProductID:
            return "Supporter Edition"
        default:
            return "Story Season"
        }
    }

    private func productDescription(_ productID: String) -> LocalizedStringKey {
        switch productID {
        case EntitlementStore.completeProductID:
            return "Every story released so far, including both big pictures. Future story seasons can be added one at a time."
        case EntitlementStore.supporterProductID:
            return "Everything in the Complete Edition, plus the next story season, an exclusive wallpaper pack, and your name in the credits. Thank you for supporting an indie developer."
        default:
            return "Three new stories to explore at your own pace."
        }
    }
}
