import PocketLedgerCore
import SwiftUI

// Charts are drawn with plain SwiftUI shapes because Swift Charts needs macOS 13.
// They follow one set of rules: thin marks with rounded data-ends on a square
// baseline, solid hairline gridlines, a legend whenever there are two series,
// labels in ink (never in the series colour), and a hover readout.

// MARK: - Category ranking

/// Ranked list with a slim bar per category. One series, so one colour.
struct CategoryBars: View {
    let totals: [CategoryTotal]
    let display: Display
    let tint: Color

    var body: some View {
        let largest = totals.map(\.amount).max() ?? 1
        VStack(spacing: 12) {
            ForEach(totals) { total in
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 10) {
                        CategoryIcon(symbol: total.category?.icon ?? "questionmark", size: 24)
                        Text(total.name)
                            .font(Typography.bodyEmphasis)
                            .foregroundColor(Palette.ink)
                        Text(total.count == 1 ? "1 entry" : "\(total.count) entries")
                            .font(Typography.caption)
                            .foregroundColor(Palette.inkTertiary)
                        Spacer()
                        Text(percent(total.share))
                            .font(Typography.label)
                            .monospacedDigit()
                            .foregroundColor(Palette.inkSecondary)
                            .frame(width: 44, alignment: .trailing)
                        Text(display.amount(total.amount))
                            .font(Typography.bodyEmphasis)
                            .monospacedDigit()
                            .foregroundColor(Palette.ink)
                            .frame(minWidth: 96, alignment: .trailing)
                    }
                    GeometryReader { proxy in
                        HorizontalBar()
                            .fill(tint)
                            .frame(width: max(4, proxy.size.width * CGFloat(Double(total.amount) / Double(largest))))
                    }
                    .frame(height: 8)
                    .padding(.leading, 34)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(total.name): \(display.amount(total.amount)), \(percent(total.share)) of the total")
            }
        }
    }

    private func percent(_ share: Double) -> String {
        let value = share * 100
        return value > 0 && value < 1 ? "<1%" : "\(Int(value.rounded()))%"
    }
}

/// Square at the baseline (left), rounded at the data end (right).
struct HorizontalBar: Shape {
    func path(in rect: CGRect) -> Path {
        let radius = min(4, rect.height / 2, rect.width / 2)
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX - radius, y: rect.minY))
        path.addArc(center: CGPoint(x: rect.maxX - radius, y: rect.minY + radius), radius: radius,
                    startAngle: .degrees(-90), endAngle: .degrees(0), clockwise: false)
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - radius))
        path.addArc(center: CGPoint(x: rect.maxX - radius, y: rect.maxY - radius), radius: radius,
                    startAngle: .degrees(0), endAngle: .degrees(90), clockwise: false)
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

/// Square at the baseline (bottom), rounded at the data end (top).
struct ColumnBar: Shape {
    func path(in rect: CGRect) -> Path {
        let radius = min(4, rect.width / 2, rect.height)
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + radius))
        path.addArc(center: CGPoint(x: rect.minX + radius, y: rect.minY + radius), radius: radius,
                    startAngle: .degrees(180), endAngle: .degrees(270), clockwise: false)
        path.addLine(to: CGPoint(x: rect.maxX - radius, y: rect.minY))
        path.addArc(center: CGPoint(x: rect.maxX - radius, y: rect.minY + radius), radius: radius,
                    startAngle: .degrees(270), endAngle: .degrees(0), clockwise: false)
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

// MARK: - Axis helpers

enum AxisScale {
    /// A rounded maximum and evenly spaced ticks (1/2/5 steps) covering `value`.
    static func ticks(upTo value: Int64, count: Int = 4) -> [Int64] {
        guard value > 0 else { return [0] }
        let rough = Double(value) / Double(count)
        let magnitude = pow(10, floor(log10(rough)))
        let step = [1.0, 2.0, 2.5, 5.0, 10.0].map { $0 * magnitude }.first { $0 >= rough } ?? rough
        let stepMinor = Int64(step.rounded(.up))
        let top = ((value + stepMinor - 1) / stepMinor) * stepMinor
        return Swift.stride(from: Int64(0), through: top, by: Int(stepMinor)).map { $0 }
    }

    /// Ticks spanning a range that may include negatives.
    static func ticks(from low: Int64, to high: Int64) -> [Int64] {
        let span = max(high - low, 1)
        let step = (ticks(upTo: span).dropFirst().first ?? span)
        let start = Int64((Double(low) / Double(step)).rounded(.down)) * step
        var result: [Int64] = []
        var tick = start
        while tick < high + step {
            result.append(tick)
            tick += step
        }
        return result
    }
}

/// Small floating readout shown on hover.
struct ChartTooltip: View {
    let title: String
    let rows: [(color: Color, label: String, value: String)]

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(Typography.label)
                .foregroundColor(Palette.ink)
            ForEach(rows.indices, id: \.self) { index in
                HStack(spacing: 6) {
                    RoundedRectangle(cornerRadius: 2).fill(rows[index].color).frame(width: 8, height: 8)
                    Text(rows[index].label).foregroundColor(Palette.inkSecondary)
                    Spacer(minLength: 12)
                    Text(rows[index].value).monospacedDigit().foregroundColor(Palette.ink)
                }
                .font(Typography.caption)
            }
        }
        .padding(10)
        .frame(minWidth: 160)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Palette.surface))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Palette.hairline))
        .shadow(color: Color.black.opacity(0.08), radius: 8, y: 2)
        .allowsHitTesting(false)
    }
}

struct LegendKey: View {
    let color: Color
    let label: String

    var body: some View {
        HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 10, height: 10)
            Text(label).font(Typography.caption).foregroundColor(Palette.inkSecondary)
        }
    }
}

// MARK: - Money in and out

/// Paired columns per day, week or month: received beside spent.
struct InOutChart: View {
    let buckets: [TrendBucket]
    let display: Display
    @State private var hovered: Int?

    private let axisWidth: CGFloat = 44
    private let labelHeight: CGFloat = 18

    var body: some View {
        let peak = buckets.map { max($0.spent, $0.received) }.max() ?? 0
        let ticks = AxisScale.ticks(upTo: peak)
        let top = ticks.last ?? 1

        GeometryReader { proxy in
            let plotWidth = proxy.size.width - axisWidth
            let plotHeight = proxy.size.height - labelHeight
            let slot = plotWidth / CGFloat(max(buckets.count, 1))
            let barWidth = min(24, max(2, (slot * 0.7 - 2) / 2))

            ZStack(alignment: .topLeading) {
                // Gridlines and y-axis labels
                ForEach(ticks, id: \.self) { tick in
                    let y = plotHeight - plotHeight * CGFloat(Double(tick) / Double(max(top, 1)))
                    Rectangle().fill(Palette.hairline)
                        .frame(width: plotWidth, height: 1)
                        .offset(x: axisWidth, y: y)
                    Text(display.money.compact(tick))
                        .font(Typography.caption)
                        .monospacedDigit()
                        .foregroundColor(Palette.inkTertiary)
                        .frame(width: axisWidth - 8, alignment: .trailing)
                        .offset(y: y - 7)
                }

                // Columns
                ForEach(buckets.indices, id: \.self) { index in
                    let bucket = buckets[index]
                    let x = axisWidth + slot * CGFloat(index) + slot / 2
                    HStack(alignment: .bottom, spacing: 2) {
                        column(bucket.received, top: top, height: plotHeight, width: barWidth, color: Palette.moneyIn)
                        column(bucket.spent, top: top, height: plotHeight, width: barWidth, color: Palette.moneyOut)
                    }
                    .frame(width: barWidth * 2 + 2, height: plotHeight, alignment: .bottom)
                    .opacity(hovered == nil || hovered == index ? 1 : 0.45)
                    .position(x: x, y: plotHeight / 2)

                    if showsLabel(at: index) {
                        Text(axisLabel(for: bucket))
                            .font(Typography.caption)
                            .foregroundColor(Palette.inkTertiary)
                            .fixedSize()
                            .position(x: x, y: plotHeight + labelHeight / 2 + 2)
                    }

                    // Hit target wider than the marks
                    Rectangle()
                        .fill(Color.clear)
                        .contentShape(Rectangle())
                        .frame(width: slot, height: plotHeight)
                        .position(x: x, y: plotHeight / 2)
                        .onHover { inside in
                            if inside { hovered = index } else if hovered == index { hovered = nil }
                        }
                }

                if let index = hovered, buckets.indices.contains(index) {
                    let bucket = buckets[index]
                    let x = axisWidth + slot * CGFloat(index) + slot / 2
                    ChartTooltip(title: longLabel(for: bucket), rows: [
                        (Palette.moneyIn, "Received", display.amount(bucket.received)),
                        (Palette.moneyOut, "Spent", display.amount(bucket.spent))
                    ])
                    .fixedSize()
                    .position(x: min(max(x, 100), proxy.size.width - 90), y: 36)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Money received and spent over the period")
    }

    private func column(_ value: Int64, top: Int64, height: CGFloat, width: CGFloat, color: Color) -> some View {
        let barHeight = value == 0 ? 0 : max(2, height * CGFloat(Double(value) / Double(max(top, 1))))
        return ColumnBar().fill(color).frame(width: width, height: barHeight)
    }

    private func showsLabel(at index: Int) -> Bool {
        guard let first = buckets.first else { return false }
        switch first.granularity {
        case .day:
            let every = buckets.count > 14 ? 5 : 1
            return index % every == 0 || index == buckets.count - 1 && buckets.count <= 14
        case .week:
            return buckets.count <= 9 || index % 2 == 0
        case .month:
            return true
        }
    }

    private func axisLabel(for bucket: TrendBucket) -> String {
        switch bucket.granularity {
        case .day:
            return buckets.count <= 7 ? weekday(bucket.range.start) : "\(bucket.range.start.day)"
        case .week: return display.date(bucket.range.start, includeYear: false)
        case .month: return String(display.monthName(bucket.range.start).prefix(3))
        }
    }

    private func longLabel(for bucket: TrendBucket) -> String {
        switch bucket.granularity {
        case .day: return display.dayHeading(bucket.range.start)
        case .week: return "\(display.date(bucket.range.start)) – \(display.date(bucket.range.end))"
        case .month: return display.monthName(bucket.range.start, includeYear: true)
        }
    }

    private func weekday(_ day: LocalDate) -> String {
        let formatter = DateFormatter()
        formatter.calendar = display.calendar
        formatter.setLocalizedDateFormatFromTemplate("EEE")
        return formatter.string(from: day.date(in: display.calendar))
    }
}

// MARK: - Balance over time

/// A single line of the end-of-day balance, with a light wash beneath it.
struct BalanceLineChart: View {
    let points: [(day: LocalDate, balance: Int64)]
    let display: Display
    @State private var hovered: Int?

    /// Maps balances and days to positions in the plot.
    private struct Plot {
        static let axisWidth: CGFloat = 44
        static let labelHeight: CGFloat = 18

        let size: CGSize
        let count: Int
        let floor: Int64
        let ceiling: Int64

        var width: CGFloat { size.width - Plot.axisWidth - 8 }
        var height: CGFloat { size.height - Plot.labelHeight }
        var stepX: CGFloat { width / CGFloat(max(count - 1, 1)) }

        func x(_ index: Int) -> CGFloat { Plot.axisWidth + stepX * CGFloat(index) }

        func y(_ value: Int64) -> CGFloat {
            let span = Double(max(ceiling - floor, 1))
            return height - height * CGFloat(Double(value - floor) / span)
        }
    }

    var body: some View {
        let values = points.map(\.balance)
        let ticks = AxisScale.ticks(from: min(values.min() ?? 0, 0), to: max(values.max() ?? 0, 1))

        GeometryReader { proxy in
            let plot = Plot(size: proxy.size, count: points.count, floor: ticks.first ?? 0, ceiling: ticks.last ?? 1)
            ZStack(alignment: .topLeading) {
                grid(ticks: ticks, plot: plot)
                line(plot: plot)
                edgeLabels(plot: plot)
                hoverTargets(plot: plot)
                hoverReadout(plot: plot)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilitySummary)
    }

    private func point(_ index: Int, _ plot: Plot) -> CGPoint {
        CGPoint(x: plot.x(index), y: plot.y(points[index].balance))
    }

    private func grid(ticks: [Int64], plot: Plot) -> some View {
        ForEach(ticks, id: \.self) { tick in
            let y = plot.y(tick)
            let isZero = tick == 0 && plot.floor < 0
            Rectangle()
                .fill(isZero ? Palette.inkTertiary.opacity(0.5) : Palette.hairline)
                .frame(width: plot.width, height: 1)
                .offset(x: Plot.axisWidth, y: y)
            Text(display.money.compact(tick))
                .font(Typography.caption)
                .monospacedDigit()
                .foregroundColor(Palette.inkTertiary)
                .frame(width: Plot.axisWidth - 8, alignment: .trailing)
                .offset(y: y - 7)
        }
    }

    @ViewBuilder
    private func line(plot: Plot) -> some View {
        if points.count > 1 {
            Path { path in
                path.move(to: CGPoint(x: plot.x(0), y: plot.height))
                for index in points.indices { path.addLine(to: point(index, plot)) }
                path.addLine(to: CGPoint(x: plot.x(points.count - 1), y: plot.height))
                path.closeSubpath()
            }
            .fill(Palette.accent.opacity(0.10))

            Path { path in
                path.move(to: point(0, plot))
                for index in points.indices.dropFirst() { path.addLine(to: point(index, plot)) }
            }
            .stroke(Palette.accent, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
        }
        if let last = points.indices.last {
            let end = point(last, plot)
            dot(at: end)
            Text(display.amount(points[last].balance))
                .font(Typography.label)
                .monospacedDigit()
                .foregroundColor(Palette.ink)
                .fixedSize()
                .position(x: min(end.x, plot.size.width - 50), y: max(end.y - 16, 8))
        }
    }

    @ViewBuilder
    private func edgeLabels(plot: Plot) -> some View {
        if let first = points.first, let last = points.last {
            Text(display.date(first.day))
                .font(Typography.caption)
                .foregroundColor(Palette.inkTertiary)
                .fixedSize()
                .offset(x: Plot.axisWidth, y: plot.height + 4)
            Text(display.date(last.day))
                .font(Typography.caption)
                .foregroundColor(Palette.inkTertiary)
                .fixedSize()
                .frame(width: plot.size.width - 8, alignment: .trailing)
                .offset(y: plot.height + 4)
        }
    }

    /// One invisible column per day, wider than the line, so hovering is easy.
    private func hoverTargets(plot: Plot) -> some View {
        HStack(spacing: 0) {
            ForEach(points.indices, id: \.self) { index in
                Rectangle()
                    .fill(Color.clear)
                    .contentShape(Rectangle())
                    .onHover { inside in
                        if inside { hovered = index } else if hovered == index { hovered = nil }
                    }
            }
        }
        .frame(width: plot.width + plot.stepX, height: plot.height)
        .offset(x: Plot.axisWidth - plot.stepX / 2)
    }

    @ViewBuilder
    private func hoverReadout(plot: Plot) -> some View {
        if let index = hovered, points.indices.contains(index) {
            let spot = point(index, plot)
            Rectangle()
                .fill(Palette.inkTertiary.opacity(0.6))
                .frame(width: 1, height: plot.height)
                .offset(x: spot.x)
                .allowsHitTesting(false)
            dot(at: spot)
            ChartTooltip(title: display.dayHeading(points[index].day), rows: [
                (Palette.accent, "Balance", display.amount(points[index].balance))
            ])
            .fixedSize()
            .position(x: min(max(spot.x, 90), plot.size.width - 90), y: 30)
        }
    }

    private func dot(at point: CGPoint) -> some View {
        Circle()
            .fill(Palette.accent)
            .frame(width: 9, height: 9)
            .overlay(Circle().stroke(Palette.surface, lineWidth: 2))
            .position(point)
            .allowsHitTesting(false)
    }

    private var accessibilitySummary: String {
        guard let first = points.first, let last = points.last else { return "No balance data" }
        return "Balance went from \(display.amount(first.balance)) on \(display.date(first.day)) "
            + "to \(display.amount(last.balance)) on \(display.date(last.day))"
    }
}
