//
//  Kit.swift
//  Tests
//
//  Created by Serhiy Mytrovtsiy on 04/07/2026.
//  Using Swift 6.0.
//  Running on macOS 26.5.
//
//  Copyright © 2026 Serhiy Mytrovtsiy. All rights reserved.
//

import XCTest
@testable import Kit

class KitTests: XCTestCase {
    func testIsNewestVersion_release() throws {
        XCTAssertFalse(isNewestVersion(currentVersion: "v2.11.0", latestVersion: "v2.11.0"))
        XCTAssertTrue(isNewestVersion(currentVersion: "v2.11.0", latestVersion: "v2.11.1"))
        XCTAssertFalse(isNewestVersion(currentVersion: "v2.11.1", latestVersion: "v2.11.0"))
        XCTAssertTrue(isNewestVersion(currentVersion: "v2.11.0", latestVersion: "v2.12.0"))
        XCTAssertFalse(isNewestVersion(currentVersion: "v2.12.0", latestVersion: "v2.11.5"))
        XCTAssertTrue(isNewestVersion(currentVersion: "v2.11.0", latestVersion: "v3.0.0"))
        XCTAssertFalse(isNewestVersion(currentVersion: "v3.0.0", latestVersion: "v2.99.99"))
    }
    
    func testIsNewestVersion_beta() throws {
        XCTAssertFalse(isNewestVersion(currentVersion: "v2.11.0-beta1", latestVersion: "v2.11.0-beta1"))
        XCTAssertFalse(isNewestVersion(currentVersion: "v2.11.0-beta2", latestVersion: "v2.11.0-beta1"))
        XCTAssertTrue(isNewestVersion(currentVersion: "v2.11.0-beta1", latestVersion: "v2.11.0-beta2"))
        XCTAssertTrue(isNewestVersion(currentVersion: "v2.11.0-beta1", latestVersion: "v2.11.0"))
        XCTAssertFalse(isNewestVersion(currentVersion: "v2.11.0-beta1", latestVersion: "v2.10.9"))
        XCTAssertFalse(isNewestVersion(currentVersion: "v2.11.0", latestVersion: "v2.11.1-beta1"))
        XCTAssertTrue(isNewestVersion(currentVersion: "v2.11.0-beta1", latestVersion: "v2.11.1-beta1"))
    }
    
    func testIsNewestVersion_malformed() throws {
        XCTAssertFalse(isNewestVersion(currentVersion: "v3", latestVersion: "v3.0.0"))
        XCTAssertTrue(isNewestVersion(currentVersion: "v3", latestVersion: "v3.0.1"))
        XCTAssertFalse(isNewestVersion(currentVersion: "v3.0", latestVersion: "v3.0.0"))
        XCTAssertFalse(isNewestVersion(currentVersion: "", latestVersion: ""))
    }
    
    func testUnitsGetReadableSpeed_byte() throws {
        XCTAssertEqual(Units(bytes: 0).getReadableSpeed(base: .byte), "0 KB/s")
        XCTAssertEqual(Units(bytes: 999).getReadableSpeed(base: .byte), "0 KB/s")
        XCTAssertEqual(Units(bytes: 1_000).getReadableSpeed(base: .byte), "1 KB/s")
        XCTAssertEqual(Units(bytes: 500_000).getReadableSpeed(base: .byte), "500 KB/s")
        XCTAssertEqual(Units(bytes: 2_500_000).getReadableSpeed(base: .byte), "2.5 MB/s")
        XCTAssertEqual(Units(bytes: 150_000_000).getReadableSpeed(base: .byte), "150 MB/s")
        XCTAssertEqual(Units(bytes: 2_000_000_000).getReadableSpeed(base: .byte), "2.0 GB/s")
        XCTAssertEqual(Units(bytes: 2_000_000_000_000).getReadableSpeed(base: .byte), "2.0 TB/s")
        XCTAssertEqual(Units(bytes: -5).getReadableSpeed(base: .byte), "0 KB/s")
    }
    
    func testUnitsGetReadableSpeed_bit() throws {
        XCTAssertEqual(Units(bytes: 100).getReadableSpeed(base: .bit), "0 Kb/s")
        XCTAssertEqual(Units(bytes: 50_000).getReadableSpeed(base: .bit), "400 Kb/s")
        XCTAssertEqual(Units(bytes: 500_000).getReadableSpeed(base: .bit), "4.0 Mb/s")
        XCTAssertEqual(Units(bytes: 200_000_000).getReadableSpeed(base: .bit), "1.6 Gb/s")
        XCTAssertEqual(Units(bytes: 200_000_000_000).getReadableSpeed(base: .bit), "1.6 Tb/s")
    }
    
    func testUnitsGetReadableSpeed_fixedUnit() throws {
        XCTAssertEqual(Units(bytes: 500_000).getReadableSpeed(base: .byte, unit: "KB"), "500.00 KB/s")
        XCTAssertEqual(Units(bytes: 500_000).getReadableSpeed(base: .byte, unit: "MB"), "0.50 MB/s")
        XCTAssertEqual(Units(bytes: 500_000).getReadableSpeed(base: .bit, unit: "MB"), "4.00 Mb/s")
        XCTAssertEqual(Units(bytes: 1_250_000_000).getReadableSpeed(base: .byte, unit: "GB"), "1.25 GB/s")
        XCTAssertEqual(Units(bytes: 1_250_000_000_000).getReadableSpeed(base: .byte, unit: "TB"), "1.25 TB/s")
    }
    
    func testUnitsGetReadableSpeed_fixedUnitZero() throws {
        for unit in ["KB", "MB", "GB", "TB"] {
            for base in [DataSizeBase.byte, .bit] {
                XCTAssertEqual(Units(bytes: 0).getReadableSpeed(base: base, unit: unit, omitUnits: true), "0.00")
                XCTAssertEqual(Units(bytes: 1).getReadableSpeed(base: base, unit: unit, omitUnits: true), base == .bit && unit == "KB" ? "0.01" : "0.00")
            }
        }
    }
    
    func testUnitsGetReadableSpeed_fixedUnitPrecision() throws {
        XCTAssertEqual(Units(bytes: 4_900).getReadableSpeed(unit: "MB"), "0.00 MB/s")
        XCTAssertEqual(Units(bytes: 5_100).getReadableSpeed(unit: "MB"), "0.01 MB/s")
        XCTAssertEqual(Units(bytes: 10_000).getReadableSpeed(unit: "MB"), "0.01 MB/s")
        XCTAssertEqual(Units(bytes: 350_000).getReadableSpeed(unit: "MB"), "0.35 MB/s")
        XCTAssertEqual(Units(bytes: 1_260_000).getReadableSpeed(unit: "MB"), "1.26 MB/s")
        XCTAssertEqual(Units(bytes: 9_999_000).getReadableSpeed(unit: "MB"), "10.00 MB/s")
        XCTAssertEqual(Units(bytes: 12_340_000).getReadableSpeed(unit: "MB"), "12.34 MB/s")
        XCTAssertEqual(Units(bytes: 99_999_000).getReadableSpeed(unit: "MB"), "100.00 MB/s")
        XCTAssertEqual(Units(bytes: 123_450_000).getReadableSpeed(unit: "MB"), "123.45 MB/s")
        XCTAssertEqual(Units(bytes: 1_000_000_000).getReadableSpeed(unit: "KB"), "1000000.00 KB/s")
    }
    
    func testHistoryStatisticMerge_keepsExactSum() throws {
        // A minute of 1s network samples with uneven durations rolled into one value.
        var samples: [(value: Double, duration: TimeInterval)] = []
        for i in 0..<60 {
            let duration: TimeInterval = i % 3 == 0 ? 0.5 : 1
            samples.append((Double(i * 1_000 + 7), duration))
        }
        var total = HistoryStatistic(average: samples[0].value, minimum: samples[0].value, maximum: samples[0].value, count: 1, duration: samples[0].duration, sum: samples[0].value)
        for s in samples.dropFirst() {
            total.merge(HistoryStatistic(average: s.value, minimum: s.value, maximum: s.value, count: 1, duration: s.duration, sum: s.value))
        }
        
        let traffic: Double = samples.map{ $0.value }.reduce(0, +)
        XCTAssertEqual(total.sum, traffic)
        XCTAssertEqual(total.count, 60)
        let duration: TimeInterval = samples.map{ $0.duration }.reduce(0, +)
        XCTAssertEqual(total.duration, duration)
        XCTAssertEqual(total.minimum, 7)
        XCTAssertEqual(total.maximum, 59_007)
        let weighted: Double = samples.map{ $0.value * $0.duration }.reduce(0, +) / duration
        XCTAssertEqual(total.average, weighted, accuracy: 1e-6)
    }
    
    func testHistoryStatisticMerge_dropsSumOfLegacyValues() throws {
        var value = HistoryStatistic(average: 1, minimum: 1, maximum: 1, count: 1, duration: 1, sum: 1)
        value.merge(HistoryStatistic(average: 2, minimum: 2, maximum: 2, count: 1, duration: 1))
        XCTAssertNil(value.sum)
        XCTAssertTrue(value.isValid)
    }
    
    func testHistoryBucket_hourlyRollup() throws {
        let hour = Date(timeIntervalSince1970: 1_800_000_000)
        let snapshot = Data("{}".utf8)
        var rolled: HistoryBucket? = nil
        var traffic: Double = 0
        for minute in 0..<60 {
            let value = Double(minute)
            traffic += value * 60
            let bucket = HistoryBucket(
                timestamp: hour.addingTimeInterval(TimeInterval(minute * 60)),
                recordedAt: hour.addingTimeInterval(TimeInterval(minute * 60 + 59)),
                snapshot: snapshot,
                values: ["/field:value": HistoryStatistic(average: value, minimum: value, maximum: value, count: 60, duration: 60, sum: value * 60)]
            )
            if rolled == nil {
                rolled = bucket.rebased(to: hour)
            } else {
                rolled?.merge(bucket)
            }
        }
        
        let value = try XCTUnwrap(rolled?.values["/field:value"])
        XCTAssertEqual(rolled?.timestamp, hour)
        XCTAssertEqual(rolled?.recordedAt, hour.addingTimeInterval(59 * 60 + 59))
        XCTAssertEqual(value.sum, traffic)
        XCTAssertEqual(value.count, 3_600)
        XCTAssertEqual(value.duration, 3_600)
        XCTAssertEqual(value.minimum, 0)
        XCTAssertEqual(value.maximum, 59)
        XCTAssertEqual(value.average, 29.5, accuracy: 1e-9)
        XCTAssertTrue(rolled?.isValid ?? false)
    }
    
    func testHistoryBucket_decodesWithoutSum() throws {
        let json = #"{"timestamp":0,"recordedAt":0,"snapshot":"e30=","values":{"/field:a":{"average":1,"minimum":1,"maximum":1,"count":1,"duration":1}}}"#
        let bucket = try JSONDecoder().decode(HistoryBucket.self, from: Data(json.utf8))
        XCTAssertNil(bucket.values["/field:a"]?.sum)
        XCTAssertTrue(bucket.isValid)
    }
    
    func testHistoryRange_pointsPerRange() throws {
        XCTAssertEqual(HistoryRange.hour.duration / HistoryRange.hour.interval, 60)
        XCTAssertEqual(HistoryRange.day.duration / HistoryRange.day.interval, 288)
        XCTAssertEqual(HistoryRange.week.duration / HistoryRange.week.interval, 168)
        XCTAssertEqual(HistoryRange.month.duration / HistoryRange.month.interval, 720)
        XCTAssertEqual(HistoryRange.quarter.duration / HistoryRange.quarter.interval, 720)
    }
    
    private struct TrafficSample: Codable {
        var download: Int
    }
    
    func testDB_rollupKeepsExactHourlyTraffic() throws {
        let path = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("StatsTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: path) }
        try FileManager.default.createDirectory(at: path, withIntermediateDirectories: true)
        let db = DB(paths: [path])
        
        // Three hours of 7s samples, older than the one day kept at minute resolution.
        let start = Date(timeIntervalSince1970: (floor(Date().timeIntervalSince1970 / 3600) - 30) * 3600)
        var expected: [Date: Double] = [:]
        var at = start
        var i = 0
        while at.addingTimeInterval(7) <= start.addingTimeInterval(3 * 3600) {
            let previous = at
            at = at.addingTimeInterval(7)
            let value = 1_000 + (i * 7_919) % 100_000
            db.recordHistory(key: "Test@Reader", value: TrafficSample(download: value), at: at, duration: 7)
            // A sample crossing an hour is split proportionally to its duration.
            var from = previous
            while from < at {
                let hour = Date(timeIntervalSince1970: floor(from.timeIntervalSince1970 / 3600) * 3600)
                let to = min(hour.addingTimeInterval(3600), at)
                expected[hour, default: 0] += Double(value) * to.timeIntervalSince(from) / 7
                from = to
            }
            i += 1
        }
        db.flush()
        db.historyRetentionChanged()
        db.flush()
        
        let loaded = expectation(description: "history")
        var buckets: [HistoryBucket] = []
        db.loadHistory(key: "Test@Reader", from: start, to: start.addingTimeInterval(3 * 3600), interval: 60) { list in
            buckets = list
            loaded.fulfill()
        }
        wait(for: [loaded], timeout: 10)
        
        // Only hourly buckets are left, minute buckets were removed by the rollup.
        XCTAssertEqual(buckets.map{ $0.timestamp }, (0..<3).map{ start.addingTimeInterval(TimeInterval($0) * 3600) })
        for bucket in buckets {
            let value = try XCTUnwrap(bucket.values["/field:download"])
            XCTAssertEqual(try XCTUnwrap(value.sum), try XCTUnwrap(expected[bucket.timestamp]), accuracy: 1e-6)
        }
        XCTAssertEqual(buckets.compactMap{ $0.values["/field:download"]?.duration }.reduce(0, +), at.timeIntervalSince(start), accuracy: 1e-6)
    }
}
