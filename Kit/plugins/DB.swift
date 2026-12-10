//
//  DB.swift
//  Kit
//
//  Created by Serhiy Mytrovtsiy on 03/02/2024
//  Using Swift 5.0
//  Running on macOS 14.3
//
//  Copyright © 2024 Serhiy Mytrovtsiy. All rights reserved.
//

import Foundation

public struct HistoryStatistic: Codable {
    public var average: Double
    public var minimum: Double
    public var maximum: Double
    public var count: Int
    public var duration: TimeInterval
    // Sum of the sampled values, kept exact across merges (e.g. transferred bytes per bucket).
    public var sum: Double?
    
    public init(average: Double, minimum: Double, maximum: Double, count: Int, duration: TimeInterval, sum: Double? = nil) {
        self.average = average
        self.minimum = minimum
        self.maximum = maximum
        self.count = count
        self.duration = duration
        self.sum = sum
    }
    
    var isValid: Bool {
        self.average.isFinite && self.minimum.isFinite && self.maximum.isFinite && self.minimum <= self.maximum &&
        self.count >= 1 && self.duration.isFinite && self.duration > 0 && (self.sum?.isFinite ?? true)
    }
    
    mutating func merge(_ value: HistoryStatistic) {
        let duration = self.duration + value.duration
        self.average = self.average * (self.duration / duration) + value.average * (value.duration / duration)
        self.minimum = min(self.minimum, value.minimum)
        self.maximum = max(self.maximum, value.maximum)
        self.count += value.count
        self.duration = duration
        if let sum = self.sum, let other = value.sum {
            self.sum = sum + other
        } else {
            self.sum = nil
        }
    }

    // Combines statistics of several buckets: the average is weighted by duration, min and max stay true extremes
    // and the sum stays exact. Returns nil when no bucket has a value.
    public static func combine(_ list: [HistoryStatistic]) -> HistoryStatistic? {
        var result: HistoryStatistic? = nil
        for value in list where value.isValid {
            if result == nil {
                result = value
            } else {
                result?.merge(value)
            }
        }
        return result
    }
}

public struct HistoryBucket: Codable {
    public let timestamp: Date
    public var recordedAt: Date
    public var snapshot: Data
    public var values: [String: HistoryStatistic]
    
    public init(timestamp: Date, recordedAt: Date, snapshot: Data, values: [String: HistoryStatistic]) {
        self.timestamp = timestamp
        self.recordedAt = recordedAt
        self.snapshot = snapshot
        self.values = values
    }
    
    func rebased(to timestamp: Date) -> HistoryBucket {
        HistoryBucket(timestamp: timestamp, recordedAt: self.recordedAt, snapshot: self.snapshot, values: self.values)
    }
    
    var isValid: Bool {
        self.timestamp.timeIntervalSince1970.isFinite && self.recordedAt.timeIntervalSince1970.isFinite &&
        !self.snapshot.isEmpty && self.values.values.allSatisfy{ $0.isValid }
    }
    
    mutating func merge(_ bucket: HistoryBucket) {
        for (path, value) in bucket.values {
            if self.values[path] != nil {
                self.values[path]?.merge(value)
            } else {
                self.values[path] = value
            }
        }
        if bucket.recordedAt.timeIntervalSinceReferenceDate >= self.recordedAt.timeIntervalSinceReferenceDate {
            self.recordedAt = bucket.recordedAt
            self.snapshot = bucket.snapshot
        }
    }
}

// Encodes a value with one extra field next to its own fields, e.g. a derived rate stored in the history.
public struct HistoryExtendedValue<Base: Encodable, Extra: Encodable>: Encodable {
    private struct Key: CodingKey {
        var stringValue: String
        var intValue: Int? { nil }
        init(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { nil }
    }

    public let base: Base
    public let key: String
    public let extra: Extra

    public init(_ base: Base, key: String, extra: Extra) {
        self.base = base
        self.key = key
        self.extra = extra
    }

    public func encode(to encoder: Encoder) throws {
        try self.base.encode(to: encoder)
        var container = encoder.container(keyedBy: Key.self)
        try container.encode(self.extra, forKey: Key(stringValue: self.key))
    }
}

public enum HistorySummary {
    // All samples of `path` within the buckets combined into one statistic, nil when there are none.
    public static func statistic(_ buckets: [HistoryBucket], path: String) -> HistoryStatistic? {
        HistoryStatistic.combine(buckets.compactMap{ $0.values[path] })
    }

    // Totals and per-second speeds of a transferred amount.
    // `amount` is the amount transferred per sample, `rate` the same sample divided by its duration.
    public struct Traffic {
        // Exact sum of the recorded amounts.
        public let total: Double?
        // Total divided by the recorded time of the amount, so gaps without samples do not lower it.
        public let average: Double?
        // Slowest and fastest single sample.
        public let minimum: Double?
        public let maximum: Double?
        // Time covered by the recorded samples.
        public let duration: TimeInterval?
    }

    public static func traffic(_ buckets: [HistoryBucket], amount: String, rate: String) -> Traffic {
        // Buckets recorded before the rate was stored only have the amount per reading, their extremes are
        // divided by the mean reading duration of the bucket.
        let rates: [HistoryStatistic] = buckets.compactMap { bucket in
            if let value = bucket.values[rate] {
                return value
            }
            guard let value = bucket.values[amount], value.count > 0 else { return nil }
            let duration = value.duration / Double(value.count)
            return HistoryStatistic(average: value.average / duration, minimum: value.minimum / duration,
                                    maximum: value.maximum / duration, count: value.count, duration: value.duration)
        }
        let amount = self.statistic(buckets, path: amount)
        let rate = HistoryStatistic.combine(rates)
        let total = amount?.sum
        var average: Double? = nil
        if let total, let duration = amount?.duration, duration > 0 {
            average = total / duration
        }
        return Traffic(total: total, average: average, minimum: rate?.minimum, maximum: rate?.maximum, duration: amount?.duration)
    }

    // Groups consecutive slots into one cell, e.g. hours into days. Missing buckets are skipped,
    // a cell without any bucket is nil.
    public static func group(_ slots: [Date], _ buckets: [Date: HistoryBucket], size: Int, path: String) -> [(timestamp: Date, value: HistoryStatistic?)] {
        let size = max(size, 1)
        return stride(from: 0, to: slots.count, by: size).map { index in
            let list = slots[index..<min(index + size, slots.count)].compactMap{ buckets[$0]?.values[path] }
            return (slots[index], HistoryStatistic.combine(list))
        }
    }
}

public class DB {
    public static let shared = DB()
    
    private var lldb: LLDB? = nil
    private let queue = DispatchQueue(label: "eu.exelban.db")
    private let ttl: Int = 60*60
    private var compactionTimer: DispatchSourceTimer?
    
    private let historyQueue = DispatchQueue(label: "eu.exelban.db.history")
    // Minute buckets are kept for this period, older history is rolled up into hourly buckets.
    private let historyDetailedPeriod: TimeInterval = 24*60*60
    public var historyRetention: TimeInterval {
        TimeInterval(max(Store.shared.int(key: DB.historyRetentionKey, defaultValue: DB.historyRetentionDefault), 1)) * 24*60*60
    }
    private var historyTimer: DispatchSourceTimer?
    // Only unsaved samples are kept in memory; stored history is merged when reading or saving.
    private var historyBuckets: [String: [Date: HistoryBucket]] = [:]
    private var historyKeys: Set<String>?
    private var lastHistoryCleanup: Date?
    
    public static let historyRetentionKey: String = "history_retention"
    public static let historyRetentionDefault: Int = 30
    
    public var _writeTS: [String: Date] = [:]
    public var writeTS: [String: Date] {
        get { self.queue.sync { self._writeTS } }
        set { self.queue.sync { self._writeTS = newValue } }
    }
    
    private var _values: [String: Codable] = [:]
    public var values: [String: Codable] {
        get { self.queue.sync { self._values } }
        set { self.queue.sync { self._values = newValue } }
    }
    
    init(paths: [URL]? = nil) {
        let fileManager = FileManager.default
        let supportPath = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!.appendingPathComponent("Stats")
        let tmpPath = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("Stats")
        
        for path in paths ?? [supportPath, tmpPath] {
            try? fileManager.createDirectory(at: path, withIntermediateDirectories: true, attributes: nil)
            if let lldb = LLDB(path.appendingPathComponent("lldb").path) {
                self.lldb = lldb
                self.startHistoryTimer()
                self.startCompactionTimer()
                return
            }
        }
        
        print("ERROR INITIALIZE DB")
    }
    
    deinit {
        self.historyTimer?.cancel()
        self.compactionTimer?.cancel()
        self.lldb?.close()
    }
    
    public func setup<T: Codable>(_ type: T.Type, _ key: String) {
        self.clean(key)
        if let raw = self.lldb?.findOne(key), let value = try? JSONDecoder().decode(type, from: Data(raw.utf8)) {
            self.queue.sync { self._values[key] = value }
        }
    }
    
    public func insert(key: String, value: Codable, force: Bool = false) {
        let str: String? = self.queue.sync {
            self._values[key] = value
            let now = Date()
            if !force, let ts = self._writeTS[key], (now.timeIntervalSince1970-ts.timeIntervalSince1970) < 30 {
                return nil
            }
            guard let blobData = try? JSONEncoder().encode(value), let str = String(data: blobData, encoding: .utf8) else { return nil }
            self._writeTS[key] = now
            return str
        }
        guard let str else { return }
        
        self.lldb?.insert(key, value: str)
    }
    
    public func findOne<T: Decodable>(_ dynamicType: T.Type, key: String) -> T? {
        return self.values[key] as? T
    }
    
    public func recordHistory<T: Encodable>(key: String, value: T, at: Date = Date(), duration: TimeInterval = 1) {
        guard !key.isEmpty, at.timeIntervalSince1970.isFinite, duration.isFinite, duration > 0 else { return }
        guard at.addingTimeInterval(60) > at else { return }
        guard let snapshot = try? JSONEncoder().encode(value),
              let object = try? JSONSerialization.jsonObject(with: snapshot, options: .fragmentsAllowed) else { return }
        var values: [String: Double] = [:]
        self.historyValues(object, path: "", values: &values)
        
        self.historyQueue.async {
            let cutoff = Date().addingTimeInterval(-self.historyRetention)
            var start = max(at.addingTimeInterval(-min(duration, self.historyRetention)), cutoff)
            guard start < at else { return }
            
            self.historyKeys?.insert(key)
            while start < at {
                let timestamp = self.historyMinute(start)
                let end = min(timestamp.addingTimeInterval(60), at)
                let part = end.timeIntervalSince(start)
                let share = part / duration
                
                let statistics = values.mapValues{ HistoryStatistic(average: $0, minimum: $0, maximum: $0, count: 1, duration: part, sum: $0 * share) }
                let bucket = HistoryBucket(timestamp: timestamp, recordedAt: at, snapshot: snapshot, values: statistics)
                if self.historyBuckets[key]?[timestamp] != nil {
                    self.historyBuckets[key]?[timestamp]?.merge(bucket)
                } else {
                    self.historyBuckets[key, default: [:]][timestamp] = bucket
                }
                start = end
            }
        }
    }
    
    // Buckets are aggregated into `interval` seconds; history older than one day is only available hourly.
    public func loadHistory(key: String, from: Date, to: Date, interval: TimeInterval = 60, completion: @escaping ([HistoryBucket]) -> Void) {
        self.historyQueue.async {
            guard from.timeIntervalSince1970.isFinite, to.timeIntervalSince1970.isFinite, from < to, interval.isFinite, interval >= 60 else {
                DispatchQueue.main.async { completion([]) }
                return
            }
            let start = self.historyMinute(max(from, Date().addingTimeInterval(-self.historyRetention)))
            let end = self.historyMinute(to).addingTimeInterval(to == self.historyMinute(to) ? 0 : 60)
            guard start < end else {
                DispatchQueue.main.async { completion([]) }
                return
            }
            var buckets: [HistoryBucket] = []
            buckets += (self.load(key: key, from: self.historyHour(start), to: end, hourly: true) ?? [:]).values
            buckets += (self.load(key: key, from: start, to: end) ?? [:]).values
            buckets += (self.historyBuckets[key] ?? [:]).values.filter{ $0.timestamp.timeIntervalSinceReferenceDate >= start.timeIntervalSinceReferenceDate && $0.timestamp < end }
            
            var values: [Date: HistoryBucket] = [:]
            for bucket in buckets {
                let timestamp = Date(timeIntervalSince1970: floor(bucket.timestamp.timeIntervalSince1970 / interval) * interval)
                if values[timestamp] != nil {
                    values[timestamp]?.merge(bucket)
                } else {
                    values[timestamp] = bucket.rebased(to: timestamp)
                }
            }
            let result = values.values.sorted{ $0.timestamp < $1.timestamp }
            DispatchQueue.main.async { completion(result) }
        }
    }
    
    public func flush() {
        self.historyQueue.sync {
            self.persistHistory(completedOnly: false, cleanup: false)
        }
    }
    
    // Applies a changed retention without waiting for the next scheduled cleanup.
    public func historyRetentionChanged() {
        self.historyQueue.async {
            self.lastHistoryCleanup = nil
            self.cleanupHistory()
        }
    }
    
    private func historyMinute(_ date: Date) -> Date {
        Date(timeIntervalSince1970: floor(date.timeIntervalSince1970 / 60) * 60)
    }
    
    private func historyHour(_ date: Date) -> Date {
        Date(timeIntervalSince1970: floor(date.timeIntervalSince1970 / 3600) * 3600)
    }
    
    private func historyValues(_ object: Any, path: String, values: inout [String: Double]) {
        if let number = object as? NSNumber {
            if CFGetTypeID(number) != CFBooleanGetTypeID(), number.doubleValue.isFinite {
                values[path] = number.doubleValue
            }
        } else if let object = object as? [String: Any] {
            for (key, value) in object {
                self.historyValues(value, path: "\(path)/field:\(self.historyPath(key))", values: &values)
            }
        } else if let array = object as? [Any] {
            let identifiers = array.map{ ($0 as? [String: Any]).flatMap{ self.historyIdentity($0) } }
            var counts: [String: Int] = [:]
            identifiers.compactMap{ $0 }.forEach{ counts[$0, default: 0] += 1 }
            
            for (index, value) in array.enumerated() {
                if value is [String: Any] {
                    // Ambiguous objects remain in the snapshot without combining unrelated measurements.
                    guard let identifier = identifiers[index], counts[identifier] == 1 else { continue }
                    self.historyValues(value, path: "\(path)/item:\(self.historyPath(identifier))", values: &values)
                } else {
                    self.historyValues(value, path: "\(path)/index:\(index)", values: &values)
                }
            }
        }
    }
    
    private func historyPath(_ value: String) -> String {
        // Segment types distinguish fields, array indices and device identities.
        value.replacingOccurrences(of: "~", with: "~0").replacingOccurrences(of: "/", with: "~1")
    }
    
    private func historyIdentity(_ object: [String: Any]) -> String? {
        for key in ["id", "uuid", "BSDName"] {
            if let value = object[key] as? String, !value.isEmpty {
                return "\(key):\(value)"
            }
        }
        if let ioClass = object["IOClass"] as? String, let model = object["model"] as? String, !ioClass.isEmpty, !model.isEmpty {
            return "IOClass:\(ioClass.utf8.count):\(ioClass)\(model)"
        }
        return nil
    }
    
    // The current minute stays in memory until it is complete, so it is not rewritten on every tick.
    private func persistHistory(completedOnly: Bool = true, cleanup: Bool = true) {
        if cleanup {
            self.cleanupHistory()
        }
        var values: [String: [HistoryBucket]] = [:]
        let current = self.historyMinute(Date())
        
        for (key, list) in self.historyBuckets {
            for (timestamp, value) in list where !completedOnly || timestamp < current {
                guard let stored = self.load(key: key, from: timestamp, to: timestamp.addingTimeInterval(60)),
                      stored.keys.allSatisfy({ $0 == timestamp }) else { continue }
                var bucket = value
                if var previous = stored[timestamp] {
                    previous.merge(value)
                    bucket = previous
                }
                guard bucket.isValid else { continue }
                values[key, default: []].append(bucket)
            }
        }
        
        guard !values.isEmpty, self.save(values) else { return }
        for (key, list) in values {
            for bucket in list {
                self.historyBuckets[key]?.removeValue(forKey: bucket.timestamp)
            }
            if self.historyBuckets[key]?.isEmpty == true {
                self.historyBuckets.removeValue(forKey: key)
            }
        }
    }
    
    private func cleanupHistory() {
        let now = Date()
        let cutoff = self.historyMinute(now.addingTimeInterval(-self.historyRetention))
        for key in Array(self.historyBuckets.keys) {
            self.historyBuckets[key] = self.historyBuckets[key]?.filter{ $0.key.timeIntervalSinceReferenceDate >= cutoff.timeIntervalSinceReferenceDate }
            if self.historyBuckets[key]?.isEmpty == true {
                self.historyBuckets.removeValue(forKey: key)
            }
        }
        
        if let lastCleanup = self.lastHistoryCleanup, now.timeIntervalSinceReferenceDate >= lastCleanup.timeIntervalSinceReferenceDate, now.timeIntervalSince(lastCleanup) < 15*60 {
            return
        }
        // A failed step is retried on the next scheduled cleanup instead of every minute.
        self.lastHistoryCleanup = now
        let discovered = self.historyKeys == nil
        if discovered {
            self.historyKeys = self.storedHistoryKeys()
        }
        self.rollupHistory(now: now, cutoff: cutoff)
        self.prune(before: cutoff, all: discovered)
    }
    
    // Moves complete hours older than the detailed period from minute buckets into hourly buckets.
    private func rollupHistory(now: Date, cutoff: Date) {
        let boundary = self.historyHour(now.addingTimeInterval(-self.historyDetailedPeriod))
        guard cutoff < boundary else { return }
        
        for key in self.historyKeys ?? [] {
            guard let minutes = self.load(key: key, from: cutoff, to: boundary),
                  let first = minutes.keys.min(), let last = minutes.keys.max(),
                  var hours = self.load(key: key, from: self.historyHour(first), to: self.historyHour(last).addingTimeInterval(3600), hourly: true) else { continue }
            for bucket in minutes.values {
                let timestamp = self.historyHour(bucket.timestamp)
                if hours[timestamp] != nil {
                    hours[timestamp]?.merge(bucket)
                } else {
                    hours[timestamp] = bucket.rebased(to: timestamp)
                }
            }
            let prefix = self.historyPrefix(key)
            let removed = minutes.keys.compactMap{ self.historyTimestamp($0).map{ "\(prefix)\($0)" } }
            _ = self.save([key: Array(hours.values)], hourly: true, remove: removed)
        }
    }
    
    private func storedHistoryKeys() -> Set<String> {
        var keys: Set<String> = []
        for prefix in ["history@v2@", "history@v2h@"] {
            for name in (self.lldb?.keys(prefix) as? [String]) ?? [] {
                let parts = name.dropFirst(prefix.count).split(separator: "@")
                guard parts.count == 2, let data = Data(base64Encoded: String(parts[0])), let key = String(data: data, encoding: .utf8) else { continue }
                keys.insert(key)
            }
        }
        return keys
    }
    
    private func startHistoryTimer() {
        let timer = DispatchSource.makeTimerSource(queue: self.historyQueue)
        timer.schedule(deadline: .now() + 60, repeating: 60, leeway: .seconds(5))
        timer.setEventHandler { [weak self] in
            self?.persistHistory()
        }
        timer.resume()
        self.historyTimer = timer
        self.historyQueue.async { [weak self] in
            self?.cleanupHistory()
        }
    }
    
    private func startCompactionTimer() {
        let key = "maintenance@lastCompactionCheck"
        let interval: TimeInterval = 7*24*60*60
        let lastCheck = TimeInterval(self.lldb?.findOne(key) ?? "") ?? 0
        let elapsed = Date().timeIntervalSince1970 - lastCheck
        let delay = elapsed >= 0 && elapsed < interval ? interval - elapsed : 0
        
        let queue = DispatchQueue(label: "eu.exelban.db.compaction", qos: .utility)
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(wallDeadline: .now() + delay, repeating: interval, leeway: .seconds(60))
        timer.setEventHandler { [weak self] in
            guard let self, let lldb = self.lldb else { return }
            lldb.compactIfNeeded()
            lldb.insert(key, value: String(Date().currentTimeSeconds()))
        }
        timer.resume()
        self.compactionTimer = timer
    }
    
    private func clean(_ key: String) {
        guard let keys = self.lldb?.keys(key) as? [String] else { return }
        let maxLiveTS = Date().currentTimeSeconds() - self.ttl
        var toDeleteKeys: [String] = []
        
        keys.forEach { (key: String) in
            if let ts = key.split(separator: "@").last, let ts = Int(ts), ts < maxLiveTS {
                toDeleteKeys.append(key)
            }
        }
        
        self.lldb?.deleteMany(toDeleteKeys)
    }
    
    private func historyPrefix(_ key: String, hourly: Bool = false) -> String {
        "history@\(hourly ? "v2h" : "v2")@\(Data(key.utf8).base64EncodedString())@"
    }
    
    private func historyTimestamp(_ date: Date) -> String? {
        guard let seconds = Int64(exactly: date.timeIntervalSince1970.rounded(.towardZero)) else { return nil }
        let timestamp = UInt64(bitPattern: seconds) ^ (UInt64(1) << 63)
        return String(format: "%020llu", timestamp)
    }
    
    private func load(key: String, from: Date, to: Date, hourly: Bool = false) -> [Date: HistoryBucket]? {
        let prefix = self.historyPrefix(key, hourly: hourly)
        guard let start = self.historyTimestamp(from), let end = self.historyTimestamp(to) else { return nil }
        guard let values = self.lldb?.findRange(
            prefix,
            from: "\(prefix)\(start)",
            to: "\(prefix)\(end)"
        ) else { return nil }
        var buckets: [Date: HistoryBucket] = [:]
        
        for (key, value) in values {
            guard let bucket = try? JSONDecoder().decode(HistoryBucket.self, from: Data(value.utf8)),
                  bucket.isValid,
                  let timestamp = self.historyTimestamp(bucket.timestamp),
                  key == "\(prefix)\(timestamp)" else {
                return nil
            }
            buckets[bucket.timestamp] = bucket
        }
        
        return buckets
    }
    
    private func save(_ buckets: [String: [HistoryBucket]], hourly: Bool = false, remove: [String] = []) -> Bool {
        var values: [String: String] = [:]
        for (key, list) in buckets {
            let prefix = self.historyPrefix(key, hourly: hourly)
            for bucket in list {
                guard bucket.isValid,
                      let timestamp = self.historyTimestamp(bucket.timestamp),
                      let data = try? JSONEncoder().encode(bucket),
                      let value = String(data: data, encoding: .utf8) else { return false }
                values["\(prefix)\(timestamp)"] = value
            }
        }
        guard !values.isEmpty || !remove.isEmpty else { return true }
        guard !remove.isEmpty else { return self.lldb?.insertMany(values) ?? false }
        return self.lldb?.insertMany(values, deleteMany: remove) ?? false
    }
    
    // Hourly buckets are kept while any part of their hour is within the retention.
    // The full scan runs once per launch, later cleanups only touch the expired range of each known key.
    private func prune(before: Date, all: Bool) {
        let hour = self.historyHour(before)
        guard let minuteTimestamp = self.historyTimestamp(before), let hourTimestamp = self.historyTimestamp(hour) else { return }
        if all {
            _ = self.lldb?.delete(before: "history@", timestamp: hourTimestamp)
        }
        for key in self.historyKeys ?? [] {
            let minutes = self.historyPrefix(key)
            let hours = self.historyPrefix(key, hourly: true)
            _ = self.lldb?.deleteRange(minutes, to: "\(minutes)\(minuteTimestamp)")
            _ = self.lldb?.deleteRange(hours, to: "\(hours)\(hourTimestamp)")
        }
    }
}
