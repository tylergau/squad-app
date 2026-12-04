# iSquad Pro

iSquad works the same way as One Less Decision: the app is free, and **iSquad Pro** is a one-time purchase (no subscription).

| | Free | Pro |
|---|---|---|
| Squads you can be in | 1 | As many as you like |
| Anyone free?, Find a date, Pick a place, sub-groups, nudges, calendar pre-fill, iMessage | Yes | Yes |
| Create a squad or join one with a code, while already in a squad | No (shows the Pro sheet) | Yes |
| Opening an invite for a squad you're already in | Yes | Yes |
| Squads someone was in before Pro existed | Kept, but they can't add another | Yes |
| Leaving a squad | Yes (then they can create or join a different one) | Yes |

Only the person creating or joining needs Pro. Someone with Pro can invite free friends; each friend just can't be in a second squad without Pro themselves.

## How it's built

- StoreKit 2, no third-party SDK. Product ID **`com.tylergau.squad.pro`**, a **non-consumable**, $2.99 in the test file (same as One Less Decision).
- `SquadKit/Pro.swift` holds the rules (`Pro.freeSquadLimit = 1`), covered by `ProTests`.
- `App/Services/ProStore.swift` loads the product, buys it, listens for transaction updates (Ask to Buy, refunds, purchases on another device), and checks `Transaction.currentEntitlements`. Restore Purchases calls `AppStore.sync()`.
- `App/Views/ProViews.swift` has the Pro sheet, the PRO badge, and the note shown in Create and Join.
- Gated in: Create a squad, Join with a code (including invite links), and the welcome wizard when it's run again. Settings has an **iSquad Pro** section with the price and Restore Purchases.
- If Pro unlocks while the Pro sheet is open from Create or Join, the squad is created or joined right away.
- Family Sharing is on in the local test file. Choose in App Store Connect whether to allow it.
- Screenshots: runs with `-onboarded` or `-startScreen` are free and never ask the App Store; add `-proUnlocked YES` to show Pro. `-startScreen pro` opens the Pro sheet.

## Trying it before App Store Connect is ready

- **From Xcode on the Mac:** the Squad scheme uses `StoreKit/iSquad.storekit`, a $2.99 test product. Press Cmd-R and buy; nothing is charged. Debug › StoreKit › Manage Transactions lets you refund or delete the purchase to try again.
- **On your phone with `isquad`:** that install doesn't use the StoreKit file, and the real product doesn't exist yet, so the Pro sheet says purchases aren't available. Debug builds (what `isquad` and Xcode make) show **Unlock for testing** and **Reset Pro** at the bottom of the Pro sheet, and **Unlock Pro** and **Reset Pro** in My settings › iSquad Pro. Reset Pro goes back to a free user. A purchase made with the StoreKit test file or a sandbox account still counts until you refund or delete it (Xcode: Debug › StoreKit › Manage Transactions). TestFlight and App Store builds never show these buttons.

## App Store Connect setup (needs the paid Apple Developer account)

1. **Agreements, Tax, and Banking** (appstoreconnect.apple.com › Business): accept the **Paid Apps** agreement and add your bank account and tax forms. Until this shows "Active", the product won't load in the app, even in TestFlight.
2. **Register the app ID** at developer.apple.com › Certificates, Identifiers & Profiles › Identifiers › +: App IDs › App, bundle ID `com.tylergau.squad`. In-App Purchase is on by default. (Skip if it's already listed.)
3. **Create the app** in App Store Connect › Apps › + › New App: iOS, name "iSquad", bundle ID `com.tylergau.squad`, SKU anything (e.g. `isquad`).
4. **Create the purchase:** open iSquad › Monetization › **In-App Purchases** › +:
   - Type: **Non-Consumable**
   - Reference Name: `iSquad Pro`
   - Product ID: `com.tylergau.squad.pro` (must match exactly; it can never be changed or reused)
   - Then on its page: **Availability** all countries; **Price Schedule** › pick a price ($2.99 to match One Less Decision, or anything you like; the app shows whatever you set, in local currency)
   - **App Store Localization** › English (U.S.): Display Name `iSquad Pro`, Description `Be in as many squads as you like.`
   - **Family Sharing:** turn on if you want one purchase to cover your family's Apple IDs
   - **Review Information:** a screenshot of the Pro sheet (the CI screenshot `15-pro.png` works) and a note like: "Free users can be in one squad. Create a squad, then tap the squad name › Create a squad to see the purchase."
   - Save. Status should read "Ready to Submit".
5. **Test with a sandbox account:** Users and Access › Sandbox › Test Accounts › + (use an email you don't use for a real Apple ID). On the iPhone: Settings › Developer › Sandbox Apple Account (or Settings › App Store › Sandbox Account) and sign in. Buying in a TestFlight build also uses the sandbox, so nobody is charged.
6. **First App Store submission:** a brand-new in-app purchase has to go to review with an app version. On the version page, under **In-App Purchases and Subscriptions**, click + and add iSquad Pro before Submit for Review. Later versions don't need this.

After that, the Pro sheet shows the real price, and **Unlock for testing** stays in debug builds only.
