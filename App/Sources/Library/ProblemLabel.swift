import SwiftUI

/// A problem, under the field it belongs to. Red marks it; the words stay in
/// the label color, because red text on a light form is below 4.5:1
/// (docs/DESIGN.md, Accessibility).
struct ProblemLabel: View {
    let message: String

    var body: some View {
        Label {
            Text(message)
        } icon: {
            Image(systemName: "exclamationmark.circle")
                .foregroundStyle(.red)
        }
        .font(.callout)
        .fixedSize(horizontal: false, vertical: true)
    }
}
