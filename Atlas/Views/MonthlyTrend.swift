import Charts
import SwiftUI

struct MonthlyTrend: View {
    static let labels = ["Gen", "Feb", "Mar", "Apr", "Mag", "Giu", "Lug", "Ago", "Set", "Ott", "Nov", "Dic"]

    private struct Month: Identifiable {
        let id: Int
        let label: String
        let average: Double
    }

    private let months: [Month]
    @State private var selected: String?

    init(values: [String: Double]) {
        months = values.compactMap { key, average -> Month? in
            guard let month = Int(key), (1...12).contains(month), average > 0 else { return nil }
            return Month(id: (month + 3) % 12, label: Self.labels[month - 1], average: average)
        }.sorted { $0.id < $1.id }
    }

    var body: some View {
        if months.count > 1 {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Media per mese").foregroundStyle(.secondary)
                    Spacer()
                    if let month = months.first(where: { $0.label == selected }) ?? months.last {
                        Text("\(month.label) · \(month.average.formatted(.number.precision(.fractionLength(2))))")
                            .monospacedDigit()
                            .contentTransition(.numericText())
                    }
                }
                .font(.subheadline.weight(.medium))
                Chart(months) { month in
                    LineMark(x: .value("Mese", month.label), y: .value("Media", month.average))
                        .interpolationMethod(.monotone)
                        .lineStyle(StrokeStyle(lineWidth: 2.5))
                    PointMark(x: .value("Mese", month.label), y: .value("Media", month.average))
                        .symbolSize(selected == month.label ? 100 : 32)
                }
                .foregroundStyle(AtlasTheme.accent)
                .chartXSelection(value: $selected)
                .chartYScale(domain: .automatic(includesZero: false), range: .plotDimension(padding: 12))
                .chartYAxis { AxisMarks(values: .automatic(desiredCount: 3)) }
                .frame(height: 118)
                .sensoryFeedback(.selection, trigger: selected) { _, value in value != nil }
                .accessibilityLabel("Media mensile Argo")
            }
            .padding(.vertical, 8)
        }
    }
}
