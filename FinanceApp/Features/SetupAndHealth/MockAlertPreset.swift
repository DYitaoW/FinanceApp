import Foundation

/// Curated realistic mock notification presets covering major issuers, unknown AI-testable stores,
/// payment types (purchase, refund, pending, declined, card payment, transfer), currencies, and negatives.
nonisolated struct MockAlertPreset: Identifiable, Sendable {
    let id: String
    let label: String
    let group: String
    let title: String
    let body: String

    static let all: [MockAlertPreset] = [
        // Purchases (Catalog & Keyword)
        MockAlertPreset(
            id: "chase_ramen",
            label: "Chase Ramen",
            group: "Purchase",
            title: "Chase",
            body: "You spent $42.18 at SQ *RAMEN SHOP on card ending in 4821."
        ),
        MockAlertPreset(
            id: "wf_steam",
            label: "WF Steam",
            group: "Purchase",
            title: "Wells Fargo",
            body: "Purchase of $19.99 at WL*STEAMGAMES.COM on card ending in 7721."
        ),
        MockAlertPreset(
            id: "citi_costco_gas",
            label: "Costco Gas",
            group: "Purchase",
            title: "Citi",
            body: "A charge of $48.32 was made at COSTCO GAS #412 on card ending in 9034."
        ),
        MockAlertPreset(
            id: "amex_costco",
            label: "Costco",
            group: "Purchase",
            title: "Amex",
            body: "Approved $164.80 at COSTCO WHOLESALE #412 on card ending in 1102."
        ),
        MockAlertPreset(
            id: "cap1_ubereats",
            label: "Uber Eats",
            group: "Purchase",
            title: "Capital One",
            body: "You spent $31.45 at UBER EATS HELP.UBER.COM on card ending in 5509."
        ),
        MockAlertPreset(
            id: "chase_netflix",
            label: "Netflix",
            group: "Purchase",
            title: "Chase",
            body: "Recurring charge of $15.99 at NETFLIX.COM on card ending in 4821."
        ),
        MockAlertPreset(
            id: "bofa_balance_trap",
            label: "Balance Trap",
            group: "Purchase",
            title: "Bank of America",
            body: "You spent $18.40 at TARGET #2210 on card ending 9034. Remaining balance: $2,410.12."
        ),
        // Unknown stores (great for testing Layer 4 Apple Intelligence!)
        MockAlertPreset(
            id: "ai_bluefin",
            label: "AI: Poke",
            group: "AI Test",
            title: "Chase",
            body: "You spent $18.75 at BLUEFIN POKE BOWL SAN FRANCISCO CA on card ending in 4821."
        ),
        MockAlertPreset(
            id: "ai_velvet",
            label: "AI: Ambiguous",
            group: "AI Test",
            title: "Amex",
            body: "A charge of $6.25 was approved at THE CORNER ROOST AUSTIN TX on card ending in 1102."
        ),
        MockAlertPreset(
            id: "ai_apex",
            label: "AI: High Cost",
            group: "AI Test",
            title: "Wells Fargo",
            body: "You spent $142.00 at HARBOR VIEW LLC SEATTLE WA on card ending in 7721."
        ),
        MockAlertPreset(
            id: "ai_vegas",
            label: "Vegas (No Gas)",
            group: "AI Test",
            title: "Capital One",
            body: "You spent $28.50 at LAS VEGAS SOUVENIRS NV on card ending in 5509."
        ),
        // Currencies (Frankfurter historical FX)
        MockAlertPreset(
            id: "fx_eur",
            label: "EUR 18,50",
            group: "Currency",
            title: "N26",
            body: "You paid 18,50 € at BISTRO LUMIERE PARIS on card ending in 3310."
        ),
        MockAlertPreset(
            id: "fx_gbp",
            label: "GBP £24.90",
            group: "Currency",
            title: "Monzo",
            body: "You spent £24.90 at PRET A MANGER LONDON on card ending in 6402."
        ),
        MockAlertPreset(
            id: "fx_jpy",
            label: "JPY ¥1,200",
            group: "Currency",
            title: "Chase",
            body: "You spent ¥1,200 at FAMILYMART TOKYO on card ending in 4821."
        ),
        MockAlertPreset(
            id: "fx_cad",
            label: "CAD $52.00",
            group: "Currency",
            title: "Amex",
            body: "Charge of CA$52.00 approved at TIM HORTONS TORONTO on card ending in 1102."
        ),
        // Payment types
        MockAlertPreset(
            id: "type_refund",
            label: "Refund",
            group: "Type",
            title: "Amex",
            body: "Your refund of $14.99 from TARGET #1042 was credited back to card ending in 1102."
        ),
        MockAlertPreset(
            id: "type_pending",
            label: "Pending",
            group: "Type",
            title: "Chase",
            body: "Pending authorization of $50.00 at TST* OSTERIA BISTRO on card ending in 4821."
        ),
        MockAlertPreset(
            id: "type_declined",
            label: "Declined",
            group: "Type",
            title: "Capital One",
            body: "Your purchase of $89.00 at BEST BUY was declined on card ending in 5509."
        ),
        MockAlertPreset(
            id: "type_payment",
            label: "Card Payment",
            group: "Type",
            title: "Chase",
            body: "Thank you for your payment of $1,200.00 to your credit card ending in 4821."
        ),
        MockAlertPreset(
            id: "type_transfer",
            label: "Transfer",
            group: "Type",
            title: "Wells Fargo",
            body: "Internal transfer of $300.00 transferred from Checking to Savings."
        ),
        // Negatives (should be filtered out or flagged)
        MockAlertPreset(
            id: "neg_otp",
            label: "OTP",
            group: "Ignore",
            title: "Chase",
            body: "Your verification code is 492811. Do not share this code."
        ),
        MockAlertPreset(
            id: "neg_promo",
            label: "Promo",
            group: "Ignore",
            title: "Amex",
            body: "Earn 5x points on dining this month! Activate your bonus."
        ),
        MockAlertPreset(
            id: "neg_hidden",
            label: "Hidden",
            group: "Ignore",
            title: "Chase",
            body: "You have a new notification"
        )
    ]

    static let groups: [String] = ["Purchase", "AI Test", "Currency", "Type", "Ignore"]
}
