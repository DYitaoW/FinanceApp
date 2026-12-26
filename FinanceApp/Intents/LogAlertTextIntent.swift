import AppIntents
import Foundation

/// AppEnum exposing capture source types inside Shortcuts automations.
enum AlertSourceAppEnum: String, AppEnum {
    case notification
    case sms
    case email

    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Alert Source")
    static let caseDisplayRepresentations: [AlertSourceAppEnum: DisplayRepresentation] = [
        .notification: "Notification",
        .sms: "SMS Message",
        .email: "Email"
    ]

    var toCaptureSourceType: CaptureSourceType {
        switch self {
        case .notification: .notification
        case .sms: .sms
        case .email: .email
        }
    }
}

/// Reusable App Intent wired to Shortcuts `Notification`, `Message`, and `Email` automations.
/// Only `body` is required so setup takes a single variable tap; all other fields are optional.
struct LogAlertTextIntent: AppIntent {
    static let title: LocalizedStringResource = "Log Spending Alert"
    static let description = IntentDescription("Parses a bank notification, SMS, or email locally.")
    static let openAppWhenRun: Bool = false

    @Parameter(title: "Body")
    var body: String

    @Parameter(title: "Source", default: .notification)
    var sourceType: AlertSourceAppEnum

    @Parameter(title: "App or Sender")
    var sourceAppOrSender: String?

    @Parameter(title: "Title / Subject")
    var titleText: String?

    @Parameter(title: "Date")
    var receivedAt: Date?

    static var parameterSummary: some ParameterSummary {
        Summary("Log \(\.$body)") {
            \.$sourceType
            \.$sourceAppOrSender
            \.$titleText
            \.$receivedAt
        }
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let sender = sourceAppOrSender?.trimmingCharacters(in: .whitespacesAndNewlines)
        let payload = CapturePayload(
            sourceType: sourceType.toCaptureSourceType,
            sourceAppOrSender: (sender?.isEmpty == false) ? sender! : sourceType.toCaptureSourceType.displayName,
            title: titleText,
            rawBody: body,
            receivedAt: receivedAt ?? Date(),
            hasVerifiedDate: receivedAt != nil
        )

        let coordinator = IngestionCoordinator(modelContainer: PersistenceController.shared.container)
        let result = await coordinator.ingest(payload)
        return .result(dialog: IntentDialog(stringLiteral: result.message))
    }
}
