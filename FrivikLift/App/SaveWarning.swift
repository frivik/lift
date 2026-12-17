import SwiftData
import SwiftUI

@MainActor @Observable
final class SaveStatus {
    static let shared = SaveStatus()
    var failure: String?
}

extension ModelContext {
    @MainActor @discardableResult
    func saveReportingErrors() -> Bool {
        do {
            try save()
            SaveStatus.shared.failure = nil
            return true
        } catch {
            SaveStatus.shared.failure = error.localizedDescription
            return false
        }
    }
}

private struct SaveWarning: ViewModifier {
    @Environment(\.modelContext) private var context

    func body(content: Content) -> some View {
        content.safeAreaInset(edge: .top) {
            if let message = SaveStatus.shared.failure {
                VStack(alignment: .leading) {
                    Label("Could not save changes", systemImage: "exclamationmark.triangle")
                        .bold()
                    Text(message).font(.caption)
                    Button("Retry") { context.saveReportingErrors() }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding().background(.regularMaterial)
            }
        }
    }
}

extension View {
    func saveWarning() -> some View { modifier(SaveWarning()) }
}
