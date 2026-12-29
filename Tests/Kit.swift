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
    
    func testProcessList_truncatedUTF8() throws {
        let arguments = ["42 龙猫云-官\\346\\226 12.5\n43 Usługa 10.0\n"]
        XCTAssertNil(process(path: "/usr/bin/printf", arguments: arguments))
        let output = processList(path: "/usr/bin/printf", arguments: arguments)
        XCTAssertEqual(output, "42 龙猫云-官\u{FFFD} 12.5\n43 Usługa 10.0\n")
    }
    
    func testProcessList_truncatedUTF8WithTimeout() throws {
        let arguments = ["龙猫云-官\\346\\226.42,100,200\nSafari.43,300,400\n"]
        XCTAssertNil(process(path: "/usr/bin/printf", arguments: arguments, timeout: 5))
        let output = processList(path: "/usr/bin/printf", arguments: arguments, timeout: 5)
        XCTAssertEqual(output, "龙猫云-官\u{FFFD}.42,100,200\nSafari.43,300,400\n")
    }
    
    func testProcess_emptyOutput() throws {
        XCTAssertNil(process(path: "/usr/bin/printf", arguments: [""]))
        XCTAssertNil(processList(path: "/usr/bin/printf", arguments: [""]))
        XCTAssertNil(process(path: "/usr/bin/printf", arguments: [""], timeout: 5))
        XCTAssertNil(processList(path: "/usr/bin/printf", arguments: [""], timeout: 5))
    }
    
    func testProcess_closesOutputPipes() throws {
        func pipeCount() -> Int {
            var info = stat()
            return (0..<getdtablesize()).count { fd in
                fstat(fd, &info) == 0 && (info.st_mode & S_IFMT) == S_IFIFO
            }
        }
        
        let before = pipeCount()
        let iterations = 10
        for _ in 0..<iterations {
            XCTAssertEqual(process(path: "/usr/bin/printf", arguments: ["ok"]), "ok")
            XCTAssertNil(processList(path: "/usr/bin/printf", arguments: [""]))
            XCTAssertNil(process(path: "/nonexistent", arguments: []))
        }
        // Other readers in the test host can open pipes during the loop.
        XCTAssertLessThan(pipeCount() - before, iterations)
    }
    
    func testProcess_environment() throws {
        let environment = ["STATS_TEST": "Usługa"]
        XCTAssertEqual(process(path: "/usr/bin/printenv", arguments: ["STATS_TEST"], environment: environment, timeout: 5), "Usługa\n")
    }
    
    func testProcessList_timeout() throws {
        let arguments = ["-c", "printf partial && exec /bin/sleep 5"]
        XCTAssertNil(processList(path: "/bin/sh", arguments: arguments, timeout: 1))
    }
    
    func testTextWidgetParseText_overlappingVariables() throws {
        XCTAssertEqual(TextWidget.parseText("$upload $upload.total").map { $0.value }, ["total", ""])
        XCTAssertEqual(TextWidget.parseText("$download $download.total").map { $0.value }, ["total", ""])
        XCTAssertEqual(TextWidget.parseText("$addr.public $addr.publicV6").map { $0.value }, ["publicV6", "public"])
        XCTAssertEqual(TextWidget.parseText("$wifi.channel $wifi.channelWidth").map { $0.value }, ["channelWidth", "channel"])
        XCTAssertEqual(TextWidget.parseText("$upload.total $upload").map { $0.value }, ["total", ""])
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
    
    func testPreviewHistory_pointsPerRange() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertEqual(PreviewHistory(hours: 1, now: now).count, 60)
        XCTAssertEqual(PreviewHistory(hours: 24, now: now).count, 1440)
        XCTAssertEqual(PreviewHistory(hours: 168, now: now).count, 168)
        XCTAssertEqual(PreviewHistory(hours: 720, now: now).count, 720)
        XCTAssertEqual(PreviewHistory(hours: 2160, now: now).count, 720)
        
        let history = PreviewHistory(hours: 2160, now: now)
        XCTAssertEqual(history.interval, 3*60*60)
        XCTAssertEqual(history.start.timeIntervalSince1970.truncatingRemainder(dividingBy: history.interval), 0)
        XCTAssertLessThanOrEqual(history.start.addingTimeInterval(Double(history.count - 1) * history.interval), now)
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
    
    private struct BandwidthSample: Codable {
        var upload: Int64
        var download: Int64
    }
    private struct UsageSample: Codable {
        var bandwidth: BandwidthSample
    }
    private struct RateSample: Codable {
        var upload: Double
        var download: Double
    }
    private struct ConnectivitySample: Codable {
        var online: Double
        var latency: Double?
    }
    
    private func temporaryDB() throws -> (DB, URL) {
        let path = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("StatsTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: path, withIntermediateDirectories: true)
        return (DB(paths: [path]), path)
    }
    
    private func loadAll(_ db: DB, key: String, from: Date, to: Date, interval: TimeInterval = 60) -> [HistoryBucket] {
        let loaded = expectation(description: "history")
        var buckets: [HistoryBucket] = []
        db.loadHistory(key: key, from: from, to: to, interval: interval) { list in
            buckets = list
            loaded.fulfill()
        }
        wait(for: [loaded], timeout: 10)
        return buckets
    }
    
    func testHistoryExtendedValue_addsField() throws {
        let value = HistoryExtendedValue(UsageSample(bandwidth: BandwidthSample(upload: 10, download: 20)), key: "rate", extra: RateSample(upload: 5, download: 10))
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(value)) as? [String: Any])
        XCTAssertEqual((object["bandwidth"] as? [String: Any])?["download"] as? Int, 20)
        XCTAssertEqual((object["rate"] as? [String: Any])?["upload"] as? Double, 5)
    }
    
    func testHistoryExtendedValue_nestedFields() throws {
        let rate = HistoryExtendedValue(UsageSample(bandwidth: BandwidthSample(upload: 10, download: 20)), key: "rate", extra: RateSample(upload: 5, download: 10))
        let value = HistoryExtendedValue(rate, key: "metered", extra: RateSample(upload: 10, download: 0))
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(value)) as? [String: Any])
        XCTAssertEqual((object["bandwidth"] as? [String: Any])?["download"] as? Int, 20)
        XCTAssertEqual((object["rate"] as? [String: Any])?["download"] as? Double, 10)
        XCTAssertEqual((object["metered"] as? [String: Any])?["upload"] as? Double, 10)
    }
    
    func testHistoryStatistic_combine() throws {
        XCTAssertNil(HistoryStatistic.combine([]))
        let combined = try XCTUnwrap(HistoryStatistic.combine([
            HistoryStatistic(average: 10, minimum: 2, maximum: 30, count: 3, duration: 30, sum: 300),
            HistoryStatistic(average: 40, minimum: 1, maximum: 90, count: 1, duration: 10, sum: 400)
        ]))
        XCTAssertEqual(combined.average, 17.5, accuracy: 1e-9)
        XCTAssertEqual(combined.minimum, 1)
        XCTAssertEqual(combined.maximum, 90)
        XCTAssertEqual(combined.sum, 700)
        XCTAssertEqual(combined.duration, 40)
    }
    
    // Network samples older than one day are rolled up into hours; totals, average, min and max speed must stay exact.
    func testHistorySummary_trafficAcrossRollup() throws {
        let (db, path) = try self.temporaryDB()
        defer { try? FileManager.default.removeItem(at: path) }
        let key = "Test@UsageReader"
        let start = Date(timeIntervalSince1970: (floor(Date().timeIntervalSince1970 / 3600) - 30) * 3600)
        
        var at = start
        var total: (upload: Double, download: Double) = (0, 0)
        var rates: (upload: [Double], download: [Double]) = ([], [])
        var i = 0
        // Irregular readings of 1-3s, as a late reading must not distort the per second extremes.
        while at < start.addingTimeInterval(2 * 3600) {
            let duration = TimeInterval(1 + i % 3)
            at = at.addingTimeInterval(duration)
            let upload = Int64((i * 7_919) % 50_000)
            let download = Int64(100_000 + (i * 104_729) % 900_000)
            total.upload += Double(upload)
            total.download += Double(download)
            rates.upload.append(Double(upload) / duration)
            rates.download.append(Double(download) / duration)
            let value = HistoryExtendedValue(UsageSample(bandwidth: BandwidthSample(upload: upload, download: download)), key: "rate",
                                             extra: RateSample(upload: Double(upload) / duration, download: Double(download) / duration))
            db.recordHistory(key: key, value: value, at: at, duration: duration)
            i += 1
        }
        db.flush()
        db.historyRetentionChanged()
        db.flush()
        
        let buckets = self.loadAll(db, key: key, from: start, to: at, interval: 3600)
        XCTAssertEqual(buckets.count, 2)
        let upload = HistorySummary.traffic(buckets, amount: "/field:bandwidth/field:upload", rate: "/field:rate/field:upload")
        let download = HistorySummary.traffic(buckets, amount: "/field:bandwidth/field:download", rate: "/field:rate/field:download")
        let duration = at.timeIntervalSince(start)
        
        XCTAssertEqual(try XCTUnwrap(upload.total), total.upload, accuracy: 1e-3)
        XCTAssertEqual(try XCTUnwrap(download.total), total.download, accuracy: 1e-3)
        XCTAssertEqual(try XCTUnwrap(upload.duration), duration, accuracy: 1e-6)
        XCTAssertEqual(try XCTUnwrap(upload.average), total.upload / duration, accuracy: 1e-6)
        XCTAssertEqual(try XCTUnwrap(download.average), total.download / duration, accuracy: 1e-6)
        XCTAssertEqual(upload.minimum, rates.upload.min())
        XCTAssertEqual(upload.maximum, rates.upload.max())
        XCTAssertEqual(download.minimum, rates.download.min())
        XCTAssertEqual(download.maximum, rates.download.max())
    }
    
    func testHistorySummary_emptyRange() throws {
        let traffic = HistorySummary.traffic([], amount: "/field:a", rate: "/field:b")
        XCTAssertNil(traffic.total)
        XCTAssertNil(traffic.average)
        XCTAssertNil(traffic.minimum)
        XCTAssertNil(traffic.maximum)
        XCTAssertNil(HistorySummary.statistic([], path: "/field:online"))
    }
    
    // Connectivity: uptime is the share of time online, latency only counts the time online.
    func testHistorySummary_connectivityAcrossRollup() throws {
        let (db, path) = try self.temporaryDB()
        defer { try? FileManager.default.removeItem(at: path) }
        let key = "Test@ConnectivityReader"
        let start = Date(timeIntervalSince1970: (floor(Date().timeIntervalSince1970 / 3600) - 30) * 3600)
        
        var at = start
        var onlineTime: TimeInterval = 0
        var latencyTime: Double = 0
        var latencies: [Double] = []
        var i = 0
        while at < start.addingTimeInterval(2 * 3600) {
            at = at.addingTimeInterval(2)
            // Offline for 10 minutes of the first hour.
            let offline = at > start.addingTimeInterval(600) && at <= start.addingTimeInterval(1200)
            let latency = 10 + Double(i % 50)
            if !offline {
                onlineTime += 2
                latencyTime += latency * 2
                latencies.append(latency)
            }
            db.recordHistory(key: key, value: ConnectivitySample(online: offline ? 0 : 1, latency: offline ? nil : latency), at: at, duration: 2)
            i += 1
        }
        db.flush()
        db.historyRetentionChanged()
        db.flush()
        
        let buckets = self.loadAll(db, key: key, from: start, to: at, interval: 3600)
        XCTAssertEqual(buckets.count, 2)
        let online = try XCTUnwrap(HistorySummary.statistic(buckets, path: "/field:online"))
        let latency = try XCTUnwrap(HistorySummary.statistic(buckets, path: "/field:latency"))
        XCTAssertEqual(online.average, onlineTime / at.timeIntervalSince(start), accuracy: 1e-9)
        XCTAssertEqual(latency.average, latencyTime / onlineTime, accuracy: 1e-9)
        XCTAssertEqual(latency.maximum, latencies.max())
        XCTAssertEqual(latency.minimum, latencies.min())
        
        // Per hour: the first hour was offline for 10 minutes.
        let hours = buckets.sorted{ $0.timestamp < $1.timestamp }.compactMap{ $0.values["/field:online"]?.average }
        XCTAssertEqual(hours[0], 50.0 / 60.0, accuracy: 1e-9)
        XCTAssertEqual(hours[1], 1, accuracy: 1e-9)
    }
    
    func testHistorySummary_groupSlots() throws {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let slots = (0..<10).map{ start.addingTimeInterval(TimeInterval($0) * 3600) }
        let snapshot = Data("{}".utf8)
        var buckets: [Date: HistoryBucket] = [:]
        for (index, slot) in slots.enumerated() where index != 1 && index < 8 {
            let value = index == 0 ? 0.5 : 1
            buckets[slot] = HistoryBucket(timestamp: slot, recordedAt: slot, snapshot: snapshot,
                                          values: ["/field:online": HistoryStatistic(average: value, minimum: 0, maximum: 1, count: 1, duration: 3600)])
        }
        let cells = HistorySummary.group(slots, buckets, size: 4, path: "/field:online")
        XCTAssertEqual(cells.map{ $0.timestamp }, [slots[0], slots[4], slots[8]])
        // Missing slots are skipped instead of counted as offline.
        XCTAssertEqual(try XCTUnwrap(cells[0].value).average, 2.5 / 3, accuracy: 1e-9)
        XCTAssertEqual(try XCTUnwrap(cells[1].value).average, 1, accuracy: 1e-9)
        XCTAssertNil(cells[2].value)
    }
    
    // Buckets recorded before the per second rate was stored count for the totals, not for min and max.
    func testHistorySummary_legacyBucketsWithoutRate() throws {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let snapshot = Data("{}".utf8)
        let legacy = HistoryBucket(timestamp: start, recordedAt: start, snapshot: snapshot, values: [
            "/field:bytes": HistoryStatistic(average: 400, minimum: 100, maximum: 1_000, count: 30, duration: 60, sum: 24_000)
        ])
        let current = HistoryBucket(timestamp: start.addingTimeInterval(60), recordedAt: start, snapshot: snapshot, values: [
            "/field:bytes": HistoryStatistic(average: 50, minimum: 10, maximum: 90, count: 60, duration: 60, sum: 3_000),
            "/field:rate": HistoryStatistic(average: 50, minimum: 10, maximum: 90, count: 60, duration: 60)
        ])
        let traffic = HistorySummary.traffic([legacy, current], amount: "/field:bytes", rate: "/field:rate")
        XCTAssertEqual(traffic.total, 27_000)
        XCTAssertEqual(try XCTUnwrap(traffic.average), 27_000 / 120, accuracy: 1e-9)
        XCTAssertEqual(traffic.minimum, 10)
        XCTAssertEqual(traffic.maximum, 90)
        XCTAssertEqual(traffic.duration, 120)
        XCTAssertEqual(traffic.rateDuration, 60)
    }
    
    // MARK: - Local-only enhancements (configurable retention, hourly rollup, long ranges)
    // These pin the local additions so a future rebase that accidentally drops them fails fast.
    
    func testHistoryRange_includesLongRanges() throws {
        let titles = HistoryRange.allCases.map { $0.title }
        for expected in ["Live", "1h", "24h", "7d", "30d", "90d"] {
            XCTAssertTrue(titles.contains(expected), "missing range \(expected)")
        }
        XCTAssertEqual(HistoryRange.quarter.duration, 90 * 24 * 60 * 60)
        XCTAssertEqual(HistoryRange.quarter.interval, 3 * 60 * 60)
        XCTAssertEqual(HistoryRange.month.duration, 30 * 24 * 60 * 60)
        XCTAssertEqual(HistoryRange.week.interval, 60 * 60)
    }
    
    func testHistoryRetention_isConfigurableWithFloor() throws {
        let key = DB.historyRetentionKey
        let original = Store.shared.int(key: key, defaultValue: DB.historyRetentionDefault)
        defer {
            Store.shared.set(key: key, value: original)
        }
        
        XCTAssertEqual(key, "history_retention")
        XCTAssertEqual(DB.historyRetentionDefault, 30)
        
        Store.shared.set(key: key, value: 90)
        XCTAssertEqual(DB.shared.historyRetention, TimeInterval(90 * 24 * 60 * 60))
        Store.shared.set(key: key, value: 0) // below the 1-day floor
        XCTAssertEqual(DB.shared.historyRetention, TimeInterval(24 * 60 * 60))
        Store.shared.set(key: key, value: DB.historyRetentionDefault)
        XCTAssertEqual(DB.shared.historyRetention, TimeInterval(DB.historyRetentionDefault * 24 * 60 * 60))
    }
    
    func testPreviewRanges_includeLongRanges() throws {
        let keys = PreviewRanges.map { $0.key }
        for expected in ["0", "1", "6", "12", "24", "168", "720", "2160"] {
            XCTAssertTrue(keys.contains(expected), "missing preview range key \(expected)")
        }
        let values = PreviewRanges.map { $0.value }
        for expected in ["Live", "1h", "6h", "12h", "24h", "7d", "30d", "90d"] {
            XCTAssertTrue(values.contains(expected), "missing preview range label \(expected)")
        }
    }
}
