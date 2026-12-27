import PocketLedgerCore
import SwiftUI

/// Filled accent button for the one main action in a view.
struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Typography.bodyEmphasis)
            .foregroundColor(Palette.onAccent)
            .padding(.horizontal, 14)
            .frame(minHeight: 30)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Palette.accent)
                    .opacity(configuration.isPressed ? 0.85 : 1)
            )
            .opacity(isEnabled ? 1 : 0.45)
            .contentShape(Rectangle())
    }
}

/// Quiet bordered button for secondary actions.
struct SecondaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Typography.bodyEmphasis)
            .foregroundColor(Palette.ink)
            .padding(.horizontal, 12)
            .frame(minHeight: 30)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(configuration.isPressed ? Palette.surfaceSunken : Palette.surface)
            )
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Palette.hairline))
            .opacity(isEnabled ? 1 : 0.45)
            .contentShape(Rectangle())
    }
}

/// One of the four big "record something" buttons on the overview.
struct QuickActionButton: View {
    let kind: EntryKind
    let title: String
    let hint: String
    let action: () -> Void
    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                KindBadge(kind: kind, size: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(Typography.bodyEmphasis)
                        .foregroundColor(Palette.ink)
                    Text(hint)
                        .font(Typography.caption)
                        .foregroundColor(Palette.inkSecondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(isHovering ? Palette.surfaceHover : Palette.surface)
            )
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Palette.hairline))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .accessibilityLabel(title)
        .accessibilityHint(hint)
    }
}

/// The round icon that identifies an entry's kind alongside its colour.
struct KindBadge: View {
    let kind: EntryKind
    var size: CGFloat = 30
    var isMuted = false

    var body: some View {
        Image(systemName: kind.symbol)
            .font(.system(size: size * 0.42, weight: .semibold))
            .foregroundColor(isMuted ? Palette.inkTertiary : kind.tint)
            .frame(width: size, height: size)
            .background(Circle().fill(isMuted ? Palette.surfaceSunken : kind.softTint))
            .accessibilityHidden(true)
    }
}

/// A category's icon in a small rounded tile.
struct CategoryIcon: View {
    let symbol: String
    var tint: Color = Palette.inkSecondary
    var size: CGFloat = 26

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.5, weight: .medium))
            .foregroundColor(tint)
            .frame(width: size, height: size)
            .background(RoundedRectangle(cornerRadius: size * 0.28, style: .continuous).fill(Palette.surfaceSunken))
            .accessibilityHidden(true)
    }
}

/// Small rounded label, e.g. "Overdue by 2 days" or "Crossed out".
struct Tag: View {
    let text: String
    var symbol: String?
    var foreground: Color = Palette.inkSecondary
    var background: Color = Palette.surfaceSunken

    var body: some View {
        HStack(spacing: 4) {
            if let symbol = symbol {
                Image(systemName: symbol).font(.system(size: 9, weight: .bold))
            }
            Text(text).font(.system(size: 11, weight: .medium))
        }
        .foregroundColor(foreground)
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(Capsule().fill(background))
    }
}

/// A signed amount whose direction is readable without colour: money in is
/// blue with a plus sign, money out stays in ink with a minus sign.
struct ImpactText: View {
    let amount: Int64
    let display: Display
    var isMuted = false
    var font: Font = Typography.bodyEmphasis

    var body: some View {
        Text(display.amount(amount, sign: .always))
            .font(font)
            .monospacedDigit()
            .strikethrough(isMuted)
            .foregroundColor(isMuted ? Palette.inkTertiary : (amount > 0 ? Palette.moneyInText : Palette.ink))
    }
}

/// A slim progress bar on a track one step lighter than its fill.
struct ProgressBar: View {
    let progress: Double
    var fill: Color = Palette.accent
    var track: Color = Palette.accentSoft

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(track)
                Capsule().fill(fill).frame(width: max(progress > 0 ? 6 : 0, proxy.size.width * CGFloat(progress)))
            }
        }
        .frame(height: 6)
        .accessibilityElement()
        .accessibilityValue("\(Int((progress * 100).rounded())) percent")
    }
}
