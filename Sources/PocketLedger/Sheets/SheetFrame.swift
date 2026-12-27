import SwiftUI

/// Common layout for every sheet: title, body, and a footer of buttons.
struct SheetFrame<Content: View, Footer: View>: View {
    let title: String
    var subtitle: String?
    var width: CGFloat = 480
    @ViewBuilder var content: Content
    @ViewBuilder var footer: Footer

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(Typography.sheetTitle)
                    .foregroundColor(Palette.ink)
                if let subtitle = subtitle {
                    Text(subtitle)
                        .font(Typography.body)
                        .foregroundColor(Palette.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 22)
            .padding(.bottom, 16)

            VStack(alignment: .leading, spacing: 18) {
                content
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 20)

            HStack(spacing: 8) {
                footer
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity)
            .background(Palette.surfaceSunken.opacity(0.6))
            .overlay(alignment: .top) { Hairline() }
        }
        .frame(width: width)
        .background(Palette.surface)
    }
}

/// An inline problem message used inside forms.
struct FormError: View {
    let message: String?

    var body: some View {
        if let message = message {
            Label(message, systemImage: "exclamationmark.circle")
                .font(Typography.label)
                .foregroundColor(Palette.attention)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
