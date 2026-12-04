import SwiftUI
import SquadKit

/// The iSquad Pro sheet: what you get, the one-time price, and Restore Purchases.
/// `onUnlock` runs once Pro unlocks while the sheet is open (for example, to finish creating a squad).
struct ProPaywallView: View {
    @EnvironmentObject private var pro: ProStore
    @Environment(\.dismiss) private var dismiss
    var onUnlock: (() -> Void)?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    VStack(spacing: 12) {
                        Image(systemName: "person.3.fill")
                            .font(.system(size: 38))
                            .foregroundStyle(.white)
                            .frame(width: 88, height: 88)
                            .background(Theme.accent, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                        Text("iSquad Pro")
                            .font(.title2.bold())
                        Text("Pay once. No subscription.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.top, 12)

                    VStack(alignment: .leading, spacing: 16) {
                        Perk(icon: "person.2.badge.plus", title: "Be in as many squads as you like",
                             detail: "Friends, family, coworkers, the group that actually makes plans. Create or join them all.")
                        Perk(icon: "arrow.left.arrow.right", title: "Switch in one tap",
                             detail: "Every squad is in the switcher at the top of Home, with how many are waiting on you.")
                        Perk(icon: "calendar", title: "Planning stays free",
                             detail: "Anyone free?, Find a date and Pick a place all work in your free squad.")
                    }
                    .padding(18)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(.secondarySystemGroupedBackground),
                                in: RoundedRectangle(cornerRadius: 18, style: .continuous))

                    buyButtons
                }
                .padding()
            }
            .background(Color(.systemGroupedBackground))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(pro.isPro ? "Done" : "Not now") { dismiss() }
                }
            }
            .onChange(of: pro.isPro) { _, unlocked in
                guard unlocked else { return }
                onUnlock?()
                dismiss()
            }
        }
    }

    @ViewBuilder
    private var buyButtons: some View {
        VStack(spacing: 12) {
            if pro.isPro {
                Label("iSquad Pro is unlocked", systemImage: "checkmark.seal.fill")
                    .font(.headline)
                    .foregroundStyle(Theme.accent)
            } else {
                Button {
                    Task { await pro.purchase() }
                } label: {
                    if pro.isWorking {
                        ProgressView().tint(.white)
                    } else {
                        Text(pro.price.map { "Unlock Pro for \($0)" } ?? "Unlock Pro")
                    }
                }
                .buttonStyle(BigButtonStyle())
                .disabled(pro.product == nil || pro.isWorking)
                .opacity(pro.product == nil ? 0.5 : 1)

                Button("Restore Purchases") {
                    Task { await pro.restore() }
                }
                .font(.subheadline.weight(.semibold))
                .disabled(pro.isWorking)

                if pro.productUnavailable {
                    Text("Purchases aren't available right now. Check your connection and try again later.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
            }

            if let notice = pro.notice {
                Text(notice)
                    .font(.footnote)
                    .multilineTextAlignment(.center)
            }

            #if DEBUG
            testingControls
            #endif
        }
    }

    #if DEBUG
    /// Only in debug builds, so a phone install can try Pro before the App Store product exists.
    private var testingControls: some View {
        VStack(spacing: 6) {
            Divider().padding(.vertical, 8)
            Text("Testing build")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            if pro.isTestUnlocked {
                Button("Turn off test unlock") { pro.setTestUnlock(false) }
                    .font(.footnote)
            } else {
                Button("Unlock for testing") { pro.setTestUnlock(true) }
                    .font(.footnote)
            }
        }
    }
    #endif
}

private struct Perk: View {
    let icon: String
    let title: String
    let detail: String

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(Theme.accent)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// A small "PRO" tag for things that need the unlock.
struct ProBadge: View {
    var body: some View {
        Text("PRO")
            .font(.caption2.weight(.heavy))
            .foregroundStyle(.white)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Theme.accent, in: Capsule())
    }
}

/// Shown in Create and Join when adding a squad needs Pro.
struct ProSquadLimitNote: View {
    let squadCount: Int
    var onSeePro: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                ProBadge()
                Text("More squads with iSquad Pro").font(.headline)
            }
            Text(squadCount == 1
                 ? "Free includes one squad, and you're already in one. Pro lets you be in as many as you like. Pay once."
                 : "Free includes one squad. You keep the \(squadCount) you're in, and Pro lets you add more. Pay once.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Button("See iSquad Pro", action: onSeePro)
                .font(.subheadline.weight(.semibold))
        }
        .padding(.vertical, 4)
    }
}
