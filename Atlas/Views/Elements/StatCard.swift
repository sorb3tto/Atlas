import SwiftUI

struct StatCard: View {
    let title: String
    let value: String
    let icon: String
    let tint: Color
    let stacked: Bool

    var body: some View {
        let layout = stacked
            ? AnyLayout(HStackLayout(spacing: 12))
            : AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
        layout {
            Image(systemName: icon)
                .font(.title3.weight(.medium))
                .foregroundStyle(tint)
                .accessibilityHidden(true)
            if stacked {
                Text(title)
                Spacer(minLength: 4)
            }
            Text(value)
                .font(stacked ? .headline : .title.bold())
                .monospacedDigit()
                .contentTransition(.numericText())
            if !stacked {
                Text(title)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(value)
    }
}
