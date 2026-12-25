import Foundation

/// App-wide build & runtime capability metadata.
/// Targets iOS 27.0+ (iPhone only).
nonisolated enum AppEnvironment {
    static let minimumIOSVersion = "27.0"
    static let appGroupPlaceholder = "group.com.placeholder.financeapp"
}
