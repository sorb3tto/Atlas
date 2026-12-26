import SwiftUI

struct GradeSimulator: View {
    let stats: VoteStats
    @State private var grade = 7.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Section {
            DisclosureGroup {
                Stepper(value: $grade, in: 1...10, step: 0.05) {
                    LabeledContent("Prossimo voto", value: grade.formatted())
                }
                Slider(value: $grade, in: 1...10, step: 0.05)
                    .accessibilityLabel("Prossimo voto")
                    .accessibilityValue(grade.formatted())
                if let mean = stats.arithmeticMean {
                    LabeledContent("Media aritmetica", value: mean.formatted(.number.precision(.fractionLength(2))))
                }
                let estimate = stats.projectedMean(adding: grade)
                LabeledContent("Media simulata") {
                    Text(estimate, format: .number.precision(.fractionLength(2)))
                        .font(.title3.bold().monospacedDigit())
                        .foregroundStyle(AtlasTheme.accent)
                        .contentTransition(.numericText(value: estimate))
                        .animation(reduceMotion ? nil : .snappy, value: estimate)
                }
                Text("La simulazione dà lo stesso peso ai voti validi del periodo e al prossimo voto. Può differire dalla media di Argo. Nessun voto viene salvato.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } label: {
                Label("Simula un voto", systemImage: "plus.forwardslash.minus")
            }
        }
    }
}
