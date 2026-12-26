import SwiftUI

struct StatCard: View {
    let title: String
    let detail: String
    let value: String
    let icon: String
    let tint: Color
    let stacked: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .body) private var iconSize: CGFloat = 32

    var body: some View {
        Group {
            if stacked {
                HStack(spacing: 12) {
                    symbol
                    caption
                    Spacer(minLength: 0)
                    number
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
                .padding(.vertical, 12)
            } else {
                VStack(spacing: 5) {
                    symbol
                    number
                    caption
                }
                .padding(.vertical, 12)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 44)
        .padding(.horizontal, stacked ? 14 : 2)
        .atlasCard()
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title), \(detail)")
        .accessibilityValue(value)
    }

    private var symbol: some View {
        Image(systemName: icon)
            .symbolRenderingMode(.hierarchical)
            .font(.body.weight(.semibold))
            .foregroundStyle(tint)
            .frame(width: iconSize, height: iconSize)
            .background(tint.opacity(0.13), in: Circle())
    }

    private var number: some View {
        Text(value)
            .font(stacked ? .title3.bold() : .title.bold())
            .fontDesign(.rounded)
            .monospacedDigit()
            .foregroundStyle(.primary)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .contentTransition(.numericText())
            .animation(reduceMotion ? nil : .snappy(duration: 0.3), value: value)
    }

    private var caption: some View {
        VStack(alignment: stacked ? .leading : .center, spacing: 2) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)
            Text(detail)
                .font(.caption)
                .lineLimit(stacked ? nil : 1)
                .minimumScaleFactor(0.78)
                .foregroundStyle(.secondary)
        }
        .multilineTextAlignment(stacked ? .leading : .center)
        .fixedSize(horizontal: false, vertical: true)
    }
}
