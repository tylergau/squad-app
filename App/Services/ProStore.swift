import Foundation
import StoreKit
import SquadKit

/// iSquad Pro, a one-time unlock bought with StoreKit 2. Pro lets you be in more than one squad.
/// The rules live in `SquadKit/Pro.swift`.
///
/// Running from Xcode uses `StoreKit/iSquad.storekit`, so buying can be tried without App Store Connect.
/// Debug builds (what the `isquad` installer makes) also offer "Unlock for testing" while the
/// App Store product isn't set up yet. Screenshot runs are free unless `-proUnlocked YES` is passed,
/// and never ask the App Store.
@MainActor
final class ProStore: ObservableObject {
    @Published private(set) var isPro: Bool
    @Published private(set) var product: Product?
    /// True once loading the product has finished without finding it.
    @Published private(set) var productUnavailable = false
    @Published private(set) var isWorking = false
    /// A short note to show after buying or restoring.
    @Published var notice: String?

    private let defaults: UserDefaults
    /// Set for screenshot runs; when set, the App Store isn't asked.
    private let fixed: Bool?
    private var updates: Task<Void, Never>?

    private static let cacheKey = "proUnlockedCache"
    private static let testKey = "proTestUnlock"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let args = ProcessInfo.processInfo.arguments
        if defaults.object(forKey: "proUnlocked") != nil {
            fixed = defaults.bool(forKey: "proUnlocked")
        } else if args.contains("-onboarded") || args.contains("-startScreen") {
            fixed = false
        } else {
            fixed = nil
        }
        isPro = fixed ?? (defaults.bool(forKey: Self.cacheKey) || defaults.bool(forKey: Self.testKey))
        guard fixed == nil else { return }

        // Ask to Buy approvals, refunds, and purchases made on another device arrive here.
        updates = Task { [weak self] in
            for await result in Transaction.updates {
                if case .verified(let transaction) = result { await transaction.finish() }
                await self?.refresh()
            }
        }
        Task {
            await refresh()
            await loadProduct()
        }
    }

    deinit { updates?.cancel() }

    /// Price shown on the buy button, like "$2.99", in the buyer's own currency.
    var price: String? { product?.displayPrice }

    func loadProduct() async {
        guard fixed == nil else { return }
        do {
            product = try await Product.products(for: [Pro.productID]).first
        } catch {
            product = nil
        }
        productUnavailable = product == nil
    }

    /// Checks what this Apple ID (or their Family Sharing group) owns.
    func refresh() async {
        guard fixed == nil else { return }
        var owned = false
        for await result in Transaction.currentEntitlements {
            if case .verified(let transaction) = result,
               transaction.productID == Pro.productID,
               transaction.revocationDate == nil {
                owned = true
            }
        }
        set(owned || defaults.bool(forKey: Self.testKey))
    }

    func purchase() async {
        guard let product else { return }
        notice = nil
        isWorking = true
        defer { isWorking = false }
        do {
            switch try await product.purchase() {
            case .success(.verified(let transaction)):
                await transaction.finish()
                set(true)
            case .success(.unverified):
                notice = "The App Store couldn't confirm that purchase. Try Restore Purchases."
            case .pending:
                notice = "Waiting for approval. Pro unlocks as soon as it's approved."
            case .userCancelled:
                break
            @unknown default:
                break
            }
        } catch {
            notice = "Couldn't finish the purchase. \(error.localizedDescription)"
        }
    }

    func restore() async {
        notice = nil
        isWorking = true
        defer { isWorking = false }
        do {
            try await AppStore.sync()
        } catch StoreKitError.userCancelled {
            return
        } catch {
            notice = "Couldn't reach the App Store. \(error.localizedDescription)"
            return
        }
        await refresh()
        if product == nil { await loadProduct() }
        notice = isPro ? "iSquad Pro is unlocked. Welcome back!" : "No iSquad Pro purchase found for this Apple ID."
    }

    #if DEBUG
    /// Debug builds only: turn Pro on or off without the App Store.
    func setTestUnlock(_ on: Bool) {
        defaults.set(on, forKey: Self.testKey)
        if on {
            set(true)
        } else {
            Task { await refresh() }
        }
    }

    var isTestUnlocked: Bool { defaults.bool(forKey: Self.testKey) }

    /// Debug builds only: back to a free user. Clears the test unlock and the cached Pro state.
    /// A real (sandbox or StoreKit-file) purchase still counts until it's refunded.
    func resetForTesting() {
        defaults.removeObject(forKey: Self.testKey)
        defaults.removeObject(forKey: Self.cacheKey)
        isPro = false
        notice = nil
        Task { await refresh() }
    }
    #endif

    private func set(_ value: Bool) {
        if isPro != value { isPro = value }
        if fixed == nil { defaults.set(value, forKey: Self.cacheKey) }
    }
}
