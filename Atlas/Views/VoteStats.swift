import Foundation

struct VoteStats {
    let count: Int
    let minVote: Double
    let maxVote: Double
    let average: Double?
    private let total: Double

    init(votes: [Voto], publishedAverage: Double? = nil) {
        var sum = 0.0
        var count = 0
        var low = Double.infinity
        var high = -Double.infinity
        for vote in votes where vote.faMenoMedia != "S" {
            sum += vote.numericGrade
            count += 1
            low = min(low, vote.numericGrade)
            high = max(high, vote.numericGrade)
        }
        self.count = count
        total = sum
        minVote = count > 0 ? low : 0
        maxVote = count > 0 ? high : 0
        if let publishedAverage, publishedAverage > 0 {
            average = publishedAverage
        } else {
            average = count > 0 ? sum / Double(count) : nil
        }
    }

    var averageText: String {
        average?.formatted(.number.precision(.fractionLength(2))) ?? "—"
    }

    var arithmeticMean: Double? {
        count > 0 ? total / Double(count) : nil
    }

    func projectedMean(adding grade: Double) -> Double {
        (total + grade) / Double(count + 1)
    }
}

extension Array where Element == Voto {
    var newestFirst: [Voto] {
        map { (vote: $0, date: AtlasDate.parseSchoolDate($0.datGiorno) ?? .distantPast) }
            .sorted { ($0.date, $0.vote.pk) > ($1.date, $1.vote.pk) }
            .map(\.vote)
    }
}

struct MonthlyChange {
    let previous: Int
    let current: Int
    let difference: Double

    init?(values: [String: Double], date: Date, calendar: Calendar = .current) {
        let month = calendar.component(.month, from: date)
        guard month != 9 else { return nil }
        let prior = month == 1 ? 12 : month - 1
        func average(_ index: Int) -> Double? {
            values[String(index)] ?? values[String(format: "%02d", index)]
        }
        guard let a = average(prior), let b = average(month), a > 0, b > 0 else { return nil }
        previous = prior
        current = month
        difference = ((b - a) * 100).rounded() / 100
    }
}
