import SwiftUI

/// A notice above the list of connections: a symbol, what happened, the
/// buttons that help, and a close button when it can be put away. Not an
/// alert: nothing in it needs a decision (HIG Alerts).
struct Notice<Message: View, Actions: View>: View {
    var symbol = "exclamationmark.triangle.fill"
    var tint = Color.orange
    var dismiss: (() -> Void)?
    @ViewBuilder var message: Message
    @ViewBuilder var actions: Actions

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: symbol)
                .foregroundStyle(tint)
                .accessibilityHidden(true)
            // Wraps within the width the window gives it. Asked for its own
            // height, it was measured at no width and stretched the window;
            // a text that fixed its own height kept the window from drawing.
            VStack(alignment: .leading, spacing: 4) {
                message
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            actions
            if let dismiss {
                Button(action: dismiss) {
                    Image(systemName: "xmark")
                        .frame(width: 20, height: 20)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .help("Close")
                .accessibilityLabel("Close")
            }
        }
        .noticeBackground()
    }
}

extension Notice where Actions == EmptyView {
    init(
        symbol: String = "exclamationmark.triangle.fill", tint: Color = .orange, dismiss: (() -> Void)? = nil,
        @ViewBuilder message: () -> Message
    ) {
        self.init(symbol: symbol, tint: tint, dismiss: dismiss, message: message) { EmptyView() }
    }
}
