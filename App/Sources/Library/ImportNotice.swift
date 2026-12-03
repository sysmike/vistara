import SwiftUI

/// What an import did, above the list until closed.
struct ImportNotice: View {
    let report: ImportReport
    let dismiss: () -> Void

    var body: some View {
        let isClean = report.failures.isEmpty && report.droppedPasswords.isEmpty
        Notice(
            symbol: isClean ? "checkmark.circle.fill" : "exclamationmark.triangle.fill",
            tint: isClean ? .green : .orange,
            dismiss: dismiss
        ) {
            ForEach(report.sentences, id: \.self) { Text($0) }
        }
    }
}
