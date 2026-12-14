import Foundation
import WaniKaniCore

struct DashboardForecastHour: Equatable, Identifiable, Sendable {
    let availableAt: Date
    let incomingCount: Int
    let apprenticeIncomingCount: Int
    let cumulativeCount: Int

    var id: Date { availableAt }
}

protocol DashboardForecastWorkloadBucket {
    var incomingCount: Int { get }
}

extension DashboardForecastHour: DashboardForecastWorkloadBucket {}
extension DailyReviewForecast: DashboardForecastWorkloadBucket {}

struct DashboardForecastDayDetail: Equatable, Identifiable, Sendable {
    let day: Date
    let incomingCount: Int
    let apprenticeIncomingCount: Int
    let cumulativeCount: Int
    let hours: [DashboardForecastHour]

    var id: Date { day }
}

struct DashboardForecastBarScale: Equatable, Sendable {
    let maximumIncomingCount: Int

    init<Bucket: DashboardForecastWorkloadBucket>(buckets: [Bucket]) {
        maximumIncomingCount = max(1, buckets.map(\.incomingCount).max() ?? 0)
    }

    func fraction<Bucket: DashboardForecastWorkloadBucket>(for bucket: Bucket) -> Double {
        Double(bucket.incomingCount) / Double(maximumIncomingCount)
    }
}

enum DashboardForecastTheme: String, CaseIterable, Codable, Hashable, Sendable {
    case bloodAndMatcha
    case pastelProphecy
    case crabCandy
    case vintageCult

    var displayName: String {
        switch self {
        case .bloodAndMatcha: "Blood and Matcha"
        case .pastelProphecy: "Pastel Prophecy"
        case .crabCandy: "Crab Candy"
        case .vintageCult: "Vintage Cult"
        }
    }
}
