import Foundation
import HealthKit

/// Reads daily totals from Apple Health. Health is locked while the phone is locked, so today's last value is kept as a fallback.
enum Health {
    static let store = HKHealthStore()
    private static let kinds: [String: (HKQuantityTypeIdentifier, HKUnit)] = [
        "steps": (.stepCount, .count()), "distance": (.distanceWalkingRunning, .meterUnit(with: .kilo)),
        "activeEnergy": (.activeEnergyBurned, .kilocalorie()), "exerciseMinutes": (.appleExerciseTime, .minute()), "flights": (.flightsClimbed, .count()),
    ]
    struct Problem: LocalizedError { let text: String; var errorDescription: String? { text } }

    static func allow() async throws {
        guard HKHealthStore.isHealthDataAvailable() else { throw Problem(text: "Apple Health isn't available on this device.") }
        let types = Set(kinds.values.compactMap { HKObjectType.quantityType(forIdentifier: $0.0) as HKObjectType? })
        try await store.requestAuthorization(toShare: [], read: types)
    }

    /// Totals for the last `days` days, oldest first. The last item is today.
    static func totals(_ kind: String, days: Int, inWidget: Bool) async throws -> [(Date, Double)] {
        guard let (id, unit) = kinds[kind], let type = HKQuantityType.quantityType(forIdentifier: id) else { throw Problem(text: "Unknown Health value \(kind)") }
        let cal = Calendar.current, today = cal.startOfDay(for: .now)
        let cache = Store.dir("Cache").appendingPathComponent("health-\(kind)-\(days).json")
        do {
            if !inWidget { try await allow() }
            var out: [(Date, Double)] = []
            for back in stride(from: max(1, min(days, 31)) - 1, through: 0, by: -1) {
                let start = cal.date(byAdding: .day, value: -back, to: today)!, end = cal.date(byAdding: .day, value: 1, to: start)!
                out.append((start, try await total(type, unit, start, end)))
            }
            try? JSONEncoder().encode(["day": [today.timeIntervalSince1970], "values": out.map(\.1)]).write(to: cache)
            return out
        } catch {
            if let d = try? Data(contentsOf: cache), let c = try? JSONDecoder().decode([String: [Double]].self, from: d), c["day"]?.first == today.timeIntervalSince1970, let v = c["values"] {
                return v.enumerated().map { (cal.date(byAdding: .day, value: $0.offset - v.count + 1, to: today)!, $0.element) }
            }
            if (error as? HKError)?.code == .errorDatabaseInaccessible { throw Problem(text: "Health is locked while your iPhone is locked.") }
            if (error as? HKError)?.code == .errorAuthorizationNotDetermined { throw Problem(text: "Open WidgetPad and run this script once to allow Health.") }
            throw error
        }
    }

    private static func total(_ type: HKQuantityType, _ unit: HKUnit, _ start: Date, _ end: Date) async throws -> Double {
        try await withCheckedThrowingContinuation { c in
            store.execute(HKStatisticsQuery(quantityType: type, quantitySamplePredicate: HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate), options: .cumulativeSum) { _, s, e in
                if let e, (e as? HKError)?.code != .errorNoData { c.resume(throwing: e) } else { c.resume(returning: s?.sumQuantity()?.doubleValue(for: unit) ?? 0) }
            })
        }
    }

    /// Umair's Scriptable widgets read steps from small files that a Shortcut used to write. Fill those in, so they work unchanged.
    static func fillStepFiles(for source: String, inWidget: Bool) async {
        guard source.contains("steps.json"), let n = try? await totals("steps", days: 1, inWidget: inWidget).last?.1 else { return }
        let d = Calendar.current.dateComponents([.year, .month, .day], from: .now)
        let text = "{\"day\":\"\(d.year!)-\(d.month!)-\(d.day!)\",\"steps\":\(Int(n))}"
        for folder in ["month-agenda", "weather-cal", "reference-one"] {
            try? text.write(to: Store.dir("Documents/" + folder).appendingPathComponent("steps.json"), atomically: true, encoding: .utf8)
        }
    }

    #if targetEnvironment(simulator)
    /// Test data: 4,321 steps today and 6,000 yesterday.
    static func seed() {
        Task {
            let t = HKQuantityType(.stepCount), day = Calendar.current.startOfDay(for: .now)
            do {
                try await store.requestAuthorization(toShare: [t], read: Set(kinds.values.map { HKQuantityType($0.0) }))
                try await store.save([(4321.0, day), (6000.0, day.addingTimeInterval(-86400))].map { HKQuantitySample(type: t, quantity: .init(unit: .count(), doubleValue: $0.0), start: $0.1.addingTimeInterval(60), end: $0.1.addingTimeInterval(120)) })
                Trace.add("seed: saved")
            } catch { Trace.add("seed: \(error)") }
        }
    }
    #endif
}
