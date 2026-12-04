import Foundation

/// iSquad Pro, a one-time unlock (same model as One Less Decision).
/// Free: one squad, with every feature. Pro: be in as many squads as you like.
public enum Pro {
    /// The non-consumable in-app purchase. Must match App Store Connect and `StoreKit/iSquad.storekit`.
    public static let productID = "com.tylergau.squad.pro"

    /// How many squads someone can be in without Pro.
    public static let freeSquadLimit = 1

    /// Whether someone already in `squadCount` squads can create or join one more.
    /// People who were in several squads before Pro existed keep them all; they just can't add another.
    public static func canAddSquad(currentCount squadCount: Int, isPro: Bool) -> Bool {
        isPro || squadCount < freeSquadLimit
    }

    /// Whether joining needs Pro. Opening a squad you're already in never does.
    public static func joinNeedsPro(alreadyMember: Bool, currentCount squadCount: Int, isPro: Bool) -> Bool {
        !alreadyMember && !canAddSquad(currentCount: squadCount, isPro: isPro)
    }
}
