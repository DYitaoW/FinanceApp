import Foundation

/// Shared locale-aware currency formatting helper for UI display.
nonisolated func formatCurrency(_ amount: Decimal, code: String) -> String {
    amount.formatted(.currency(code: code))
}
