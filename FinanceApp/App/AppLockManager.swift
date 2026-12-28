import Foundation
import LocalAuthentication
import Observation

/// Manages optional on-device Face ID / Passcode app lock.
@MainActor
@Observable
final class AppLockManager {
    var isLocked: Bool = false
    var isAuthenticating: Bool = false
    var lastError: String?

    var isPreview: Bool {
        ProcessInfo.processInfo.environment["XCODE_RUNNING_FOR_PREVIEWS"] == "1"
    }

    var biometryLabel: String {
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) else {
            return "Passcode"
        }
        switch context.biometryType {
        case .faceID: return "Face ID"
        case .touchID: return "Touch ID"
        case .opticID: return "Optic ID"
        default: return "Passcode"
        }
    }

    var biometryIconName: String {
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) else {
            return "lock.fill"
        }
        switch context.biometryType {
        case .faceID: return "faceid"
        case .touchID: return "touchid"
        case .opticID: return "opticid"
        default: return "lock.fill"
        }
    }

    func lockIfEnabled() {
        guard !isPreview else { return }
        if UserDefaults.standard.bool(forKey: AppPreferences.faceIDEnabledKey) {
            isLocked = true
        }
    }

    func unlock(reason: String = "Unlock Kandy to view your finances.") async {
        guard !isPreview, !isAuthenticating else { return }
        isAuthenticating = true
        lastError = nil
        defer { isAuthenticating = false }

        let context = LAContext()
        var error: NSError?
        let policy: LAPolicy = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error)
            ? .deviceOwnerAuthenticationWithBiometrics
            : .deviceOwnerAuthentication

        guard context.canEvaluatePolicy(policy, error: &error) else {
            // Fallback gracefully if neither biometrics nor passcode is available.
            isLocked = false
            lastError = error?.localizedDescription
            return
        }

        do {
            let success = try await context.evaluatePolicy(policy, localizedReason: reason)
            if success {
                isLocked = false
            }
        } catch {
            // Allow retry with device passcode if user tapped Cancel or Face ID failed.
            if policy == .deviceOwnerAuthenticationWithBiometrics {
                let fallbackContext = LAContext()
                var fallbackError: NSError?
                if fallbackContext.canEvaluatePolicy(.deviceOwnerAuthentication, error: &fallbackError) {
                    if let ok = try? await fallbackContext.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason), ok {
                        isLocked = false
                        return
                    }
                }
            }
            lastError = error.localizedDescription
        }
    }

    func verifyCanEnable() async -> Bool {
        guard !isPreview else { return true }
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            lastError = error?.localizedDescription ?? "Set up a device passcode first."
            return false
        }
        do {
            return try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Enable \(biometryLabel) lock for Kandy.")
        } catch {
            lastError = error.localizedDescription
            return false
        }
    }
}
