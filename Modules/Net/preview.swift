//
//  preview.swift
//  Stats
//
//  Created by Serhiy Mytrovtsiy on 09/05/2026
//  Using Swift 6.0
//  Running on macOS 26.4
//
//  Copyright © 2026 Serhiy Mytrovtsiy. All rights reserved.
//  

import Cocoa
import Kit

internal class Preview: PreviewWrapper {
    private var latestProcesses: [Network_Process]?
    private var latestUsage: Network_Usage?
    private var latestConnectivity: Network_Connectivity?
    private let chartHistory = NetworkChartData(capacity: 600)
    private let connectivityHistory = GridChartData(capacity: 300)
    
    private var chart: NetworkChartView? = nil
    private var grid: GridChartView? = nil
    
    private var historySection: PreferencesSection? = nil
    private var connectivitySection: PreferencesSection? = nil
    private var historyFields: [String: ValueField] = [:]
    private var historyLabels: [String: NSTextField] = [:]
    private var lastTraffic: (upload: HistorySummary.Traffic, download: HistorySummary.Traffic)? = nil
    private var uptimeField: ValueField? = nil
    private var averageLatencyField: ValueField? = nil
    private var maximumLatencyField: ValueField? = nil
    // Live shows the statistics of the last minutes stored in the history.
    private let liveSummaryDuration: TimeInterval = 10*60
    
    private var downloadRow: BandwidthPreview? = nil
    private var uploadRow: BandwidthPreview? = nil
    
    private var totalUploadField: ValueField? = nil
    private var totalDownloadField: ValueField? = nil
    private var statusField: StatusBadgeView? = nil
    private var connectivityField: StatusBadgeView? = nil
    private var latencyField: ValueField? = nil
    private var jitterField: ValueField? = nil
    
    private var interfaceField: ValueField? = nil
    private var interfaceStatusField: StatusBadgeView? = nil
    private var macAddressField: ValueField? = nil
    private var connectionTypeField: ValueField? = nil
    private var ssidField: ValueField? = nil
    private var bssidField: ValueField? = nil
    private var standardField: ValueField? = nil
    private var securityField: ValueField? = nil
    private var channelField: ValueField? = nil
    private var signalField: ValueField? = nil
    private var speedField: ValueField? = nil
    
    private var localIPField: ValueField? = nil
    private var publicIPv4Field: ValueField? = nil
    private var publicIPv6Field: ValueField? = nil
    private var dnsField: ValueField? = nil
    
    private var initialized: Bool = false
    private var connectionInitialized: Bool = false
    private var initializedProcesses: Bool = false
    
    private var processes: ProcessesView? = nil
    private var processesSection: PreferencesSection? = nil
    private var topAppsRows: [AppUsageRow] = []
    private var topAppsSection: PreferencesSection? = nil
    private var appUsageLiveRows: [AppUsageRow] = []
    private var appUsageHistoryRows: [AppUsageRow] = []
    private var appUsageLiveContainer: NSStackView? = nil
    private var appUsageHistoryContainer: NSStackView? = nil
    private var appUsageHistorySection: PreferencesSection? = nil
    private var appUsageRange: HistoryRange = .live
    private var latestApps: [Network_App]? = nil
    private var topListMode: String {
        Store.shared.string(key: "\(self.module.stringValue)_topList", defaultValue: "both")
    }
    private var hiddenApps: Set<String> {
        Set(Store.shared.array(key: "\(self.module.stringValue)_appUsageHidden", defaultValue: []) as? [String] ?? [])
    }
    
    private var numberOfProcesses: Int {
        Store.shared.int(key: "\(self.module.stringValue)_processes", defaultValue: 8)
    }
    
    private var downloadColorState: SColor = .secondBlue
    private var downloadColor: NSColor {
        var value = NSColor.systemBlue
        if let color = self.downloadColorState.additional as? NSColor {
            value = color
        }
        return value
    }
    private var uploadColorState: SColor = .secondRed
    private var uploadColor: NSColor {
        var value = NSColor.systemRed
        if let color = self.uploadColorState.additional as? NSColor {
            value = color
        }
        return value
    }
    
    private var base: DataSizeBase {
        DataSizeBase(rawValue: Store.shared.string(key: "\(self.module.stringValue)_base", defaultValue: "byte")) ?? .byte
    }
    private var speedUnit: String {
        networkSpeedUnit(from: Store.shared.string(key: "\(self.module.stringValue)_speedUnit", defaultValue: NetworkSpeedUnitAuto)).key
    }
    
    public init(_ module: ModuleType) {
        super.init(type: module)
    }
    
    public override func loadContent() {
        self.loadColors()
        
        self.addArrangedSubview(PreferencesSection([self.usageView()]))
        let history = self.historyView()
        let historySection = PreferencesSection(title: localizedString("Usage history"), accessory: history.control, [history, self.historySummaryView()])
        self.historySection = historySection
        self.addArrangedSubview(historySection)
        self.addArrangedSubview(self.appUsageHistoryView())
        let connectivity = self.connectivityView()
        let connectivitySection = PreferencesSection(title: localizedString("Connectivity history"), [connectivity, self.connectivitySummaryView()])
        self.connectivitySection = connectivitySection
        self.addArrangedSubview(connectivitySection)
        history.link(connectivity)
        
        let splitView = NSStackView()
        splitView.orientation = .horizontal
        splitView.distribution = .fillEqually
        splitView.alignment = .top
        let details = self.detailsView()
        let interface = self.interfaceView()
        splitView.addArrangedSubview(PreferencesSection(title: localizedString("Details"), [details]))
        splitView.addArrangedSubview(PreferencesSection(title: localizedString("Interface"), [interface]))
        details.heightAnchor.constraint(equalTo: interface.heightAnchor).isActive = true
        
        self.addArrangedSubview(splitView)
        self.addArrangedSubview(PreferencesSection(title: localizedString("Address"), [self.addressesView()]))
        
        self.addArrangedSubview(self.topProcesses())
        self.addArrangedSubview(self.topApps())
        
        if let value = self.latestUsage { self.renderUsage(value) }
        self.renderConnectivity(self.latestConnectivity)
        if let list = self.latestProcesses { self.renderProcesses(list) }
        self.renderTopApps()
    }
    
    public override func unloadContent() {
        self.processes?.setLock(false)
        self.arrangedSubviews.forEach { self.removeArrangedSubview($0) }
        self.subviews.forEach { $0.removeFromSuperview() }
        self.topAppsRows = []
        self.topAppsSection = nil
        self.appUsageLiveRows = []
        self.appUsageHistoryRows = []
        self.appUsageLiveContainer = nil
        self.appUsageHistoryContainer = nil
        self.appUsageHistorySection = nil
        self.chart = nil
        self.grid = nil
        self.historySection = nil
        self.connectivitySection = nil
        self.historyFields = [:]
        self.historyLabels = [:]
        self.lastTraffic = nil
        self.uptimeField = nil
        self.averageLatencyField = nil
        self.maximumLatencyField = nil
        self.downloadRow = nil
        self.uploadRow = nil
        self.totalUploadField = nil
        self.totalDownloadField = nil
        self.statusField = nil
        self.connectivityField = nil
        self.latencyField = nil
        self.jitterField = nil
        self.interfaceField = nil
        self.interfaceStatusField = nil
        self.macAddressField = nil
        self.connectionTypeField = nil
        self.ssidField = nil
        self.bssidField = nil
        self.standardField = nil
        self.securityField = nil
        self.channelField = nil
        self.signalField = nil
        self.speedField = nil
        self.localIPField = nil
        self.publicIPv4Field = nil
        self.publicIPv6Field = nil
        self.dnsField = nil
        self.processes = nil
        self.processesSection = nil
        self.initialized = false
        self.connectionInitialized = false
        self.initializedProcesses = false
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    private func loadColors() {
        self.downloadColorState = SColor.fromString(Store.shared.string(key: "\(self.module.stringValue)_downloadColor", defaultValue: self.downloadColorState.key))
        self.uploadColorState = SColor.fromString(Store.shared.string(key: "\(self.module.stringValue)_uploadColor", defaultValue: self.uploadColorState.key))
    }
    
    private func usageView() -> NSView {
        let view = NSStackView()
        view.distribution = .fillEqually
        view.orientation = .horizontal
        view.translatesAutoresizingMaskIntoConstraints = false
        view.heightAnchor.constraint(equalToConstant: 100).isActive = true
        view.edgeInsets = NSEdgeInsets(
            top: Constants.Settings.margin,
            left: Constants.Settings.margin,
            bottom: Constants.Settings.margin,
            right: Constants.Settings.margin
        )
        view.spacing = Constants.Settings.margin
        
        let download = BandwidthPreview(icon: "arrow.down", title: localizedString("Downloading"), color: self.downloadColor)
        let upload = BandwidthPreview(icon: "arrow.up", title: localizedString("Uploading"), color: self.uploadColor)
        self.downloadRow = download
        self.uploadRow = upload
        
        let zero = Units(bytes: 0).getReadableTuple(base: self.base, unit: self.speedUnit)
        for row in [upload, download] {
            row.setSpeed(zero.0, unit: zero.1)
            view.addArrangedSubview(row)
        }
        upload.widthAnchor.constraint(equalTo: download.widthAnchor).isActive = true
        
        return view
    }
    
    private func historyView() -> HistoryRangeView {
        let chart = NetworkChartView(num: 600, history: self.chartHistory)
        self.chart = chart
        chart.setColors(in: self.downloadColor, out: self.uploadColor)
        chart.setLegend(x: true, y: false)
        
        // Long ranges show the traffic transferred per chart point instead of the speed.
        let historyChart = NetworkChartView(num: 2, animation: false)
        historyChart.setColors(in: self.downloadColor, out: self.uploadColor)
        historyChart.setLegend(x: true, y: false)
        var suffix = ""
        historyChart.setToolTipFunc { v in
            "\(Units(bytes: Int64(v.value)).getReadableMemory())\(suffix)"
        }
        
        let view = HistoryRangeView(key: "\(self.module.stringValue)@UsageReader", live: chart, history: historyChart) { range, slots, buckets in
            let hours = Int(range.interval / 3600)
            if hours > 1 {
                suffix = " / \(hours) \(localizedString("hours"))"
            } else {
                suffix = hours == 1 ? " / \(localizedString("hour"))" : " / \(Int(range.interval / 60)) \(localizedString("min"))"
            }
            historyChart.setLegendFormat(range.legendFormat)
            let traffic: (String) -> [DoubleValue?] = { path in
                slots.map { ts in buckets[ts]?.values[path]?.sum.map { DoubleValue($0, at: ts) } }
            }
            historyChart.setPoints(upload: traffic("/field:bandwidth/field:upload"), download: traffic("/field:bandwidth/field:download"))
        }
        view.liveDuration = self.liveSummaryDuration
        view.summary = { [weak self] range, buckets in
            self?.renderHistorySummary(range, buckets)
            self?.loadAppUsageHistory(range)
        }
        view.heightAnchor.constraint(equalToConstant: 140).isActive = true
        
        return view
    }
    
    private func historySummaryView() -> NSView {
        let view = NSStackView()
        view.orientation = .horizontal
        view.distribution = .fillEqually
        view.alignment = .top
        view.spacing = Constants.Settings.margin*2
        
        for (direction, color) in [("upload", self.uploadColor), ("download", self.downloadColor)] {
            let column = NSStackView()
            column.orientation = .vertical
            column.distribution = .gravityAreas
            column.spacing = 2
            let title = direction == "upload" ? "Total upload" : "Total download"
            self.historyFields["\(direction)/total"] = previewRow(column, color: color, title: "\(localizedString(title)):", value: "—")
            self.historyFields["\(direction)/average"] = previewRow(column, title: "\(localizedString("Average")):", value: "—")
            self.historyFields["\(direction)/minimum"] = previewRow(column, title: "\(localizedString("Min")):", value: "—")
            self.historyFields["\(direction)/maximum"] = previewRow(column, title: "\(localizedString("Max")):", value: "—")
            self.historyFields["\(direction)/metered"] = previewRow(column, title: "\(localizedString("Metered")):", value: "—")
            self.historyLabels["\(direction)/minimum"] = self.label(of: self.historyFields["\(direction)/minimum"])
            self.historyLabels["\(direction)/maximum"] = self.label(of: self.historyFields["\(direction)/maximum"])
            view.addArrangedSubview(column)
        }
        
        return view
    }
    
    private func renderHistorySummary(_ range: HistoryRange, _ buckets: [HistoryBucket]) {
        let upload = HistorySummary.traffic(buckets, amount: "/field:bandwidth/field:upload", rate: "/field:rate/field:upload")
        let download = HistorySummary.traffic(buckets, amount: "/field:bandwidth/field:download", rate: "/field:rate/field:download")
        self.lastTraffic = (upload, download)
        self.renderTraffic()
        // Share of the traffic that went through a metered connection, e.g. a phone hotspot.
        for (direction, total) in [("upload", upload.total), ("download", download.total)] {
            let metered = HistorySummary.statistic(buckets, path: "/field:metered/field:\(direction)")?.sum
            var value = "—"
            if let metered {
                value = Units(bytes: Int64(metered.rounded())).getReadableMemory()
                if let total, total > 0 {
                    value += " (\(Int((metered / total * 100).rounded()))%)"
                }
            }
            self.historyFields["\(direction)/metered"]?.stringValue = value
        }
        self.historySection?.setSubtitle(self.coverage(range, duration: [upload.duration, download.duration].compactMap{ $0 }.max()))
    }
    
    private func renderTraffic() {
        guard let traffic = self.lastTraffic else { return }
        let speed: (Double?) -> String = { value in
            value.map{ Units(bytes: Int64($0.rounded())).getReadableSpeed(base: self.base, unit: self.speedUnit) } ?? "—"
        }
        for (direction, value) in [("upload", traffic.upload), ("download", traffic.download)] {
            self.historyFields["\(direction)/total"]?.stringValue = value.total.map{ Units(bytes: Int64($0.rounded())).getReadableMemory() } ?? "—"
            self.historyFields["\(direction)/average"]?.stringValue = speed(value.average)
            self.historyFields["\(direction)/minimum"]?.stringValue = speed(value.minimum)
            self.historyFields["\(direction)/maximum"]?.stringValue = speed(value.maximum)
            // Min and max only exist for samples recorded with their per second rate; say how much time they cover
            // when it is less than the totals, e.g. right after upgrading from a version without it.
            var scope = ""
            if let duration = value.duration, (value.rateDuration ?? 0) < duration - 60 {
                scope = " (\(value.rateDuration.map{ self.duration($0) } ?? "—"))"
            }
            self.historyLabels["\(direction)/minimum"]?.stringValue = "\(localizedString("Min"))\(scope):"
            self.historyLabels["\(direction)/maximum"]?.stringValue = "\(localizedString("Max"))\(scope):"
        }
    }
    
    private func label(of field: ValueField?) -> NSTextField? {
        field?.superview?.subviews.compactMap{ $0 as? NSTextField }.first{ $0 !== field }
    }
    
    // Says which period the statistics cover: the last minutes for Live, otherwise the recorded time of the range.
    private func coverage(_ range: HistoryRange, duration: TimeInterval?) -> String {
        if range == .live {
            return localizedString("Last 10 minutes")
        }
        guard let duration, duration > 0 else { return localizedString("No data") }
        return localizedString("Recorded", self.duration(duration), range.title)
    }
    
    private func duration(_ duration: TimeInterval) -> String {
        let minutes = max(Int((duration / 60).rounded()), 1)
        let days = minutes / (24*60)
        let hours = (minutes % (24*60)) / 60
        let value: String
        if days > 0 {
            value = hours > 0 ? "\(days)d \(hours)h" : "\(days)d"
        } else if hours > 0 {
            value = minutes % 60 > 0 ? "\(hours)h \(minutes % 60)m" : "\(hours)h"
        } else {
            value = "\(minutes)m"
        }
        return value
    }
    
    private func connectivityView() -> HistoryRangeView {
        let grid = GridChartView(grid: (50, 6), history: self.connectivityHistory)
        self.grid = grid
        
        // Each history cell is colored by the share of time online: green online, orange partly, red offline.
        let historyGrid = GridChartView()
        let formatter = DateFormatter()
        historyGrid.setToolTipFunc { v in
            "\(formatter.string(from: v.ts)) · \(Preview.percent(v.value))"
        }
        
        let view = HistoryRangeView(key: "\(self.module.stringValue)@ConnectivityReader", live: grid, history: historyGrid) { range, slots, buckets in
            // Long ranges are grouped into fewer cells: 30d in 4 hour cells, 90d in 6 hour cells.
            let size = range == .month ? 4 : range == .quarter ? 2 : 1
            formatter.dateFormat = range.duration > 24*60*60 ? "dd/MM HH:mm" : "HH:mm"
            let cells = HistorySummary.group(slots, buckets, size: size, path: "/field:online")
            historyGrid.setValues(cells.map{ cell in cell.value.map{ DoubleValue($0.average, at: cell.timestamp) } })
        }
        view.liveDuration = self.liveSummaryDuration
        view.summary = { [weak self] range, buckets in
            self?.renderConnectivitySummary(range, buckets)
        }
        view.heightAnchor.constraint(equalToConstant: 80).isActive = true
        
        return view
    }
    
    private func connectivitySummaryView() -> NSView {
        let view = NSStackView()
        view.orientation = .horizontal
        view.distribution = .fillEqually
        view.spacing = Constants.Settings.margin*2
        
        self.uptimeField = previewRow(view, title: "\(localizedString("Uptime")):", value: "—")
        self.averageLatencyField = previewRow(view, title: "\(localizedString("Average latency")):", value: "—")
        self.maximumLatencyField = previewRow(view, title: "\(localizedString("Maximum latency")):", value: "—")
        
        return view
    }
    
    private func renderConnectivitySummary(_ range: HistoryRange, _ buckets: [HistoryBucket]) {
        let online = HistorySummary.statistic(buckets, path: "/field:online")
        let latency = HistorySummary.statistic(buckets, path: "/field:latency")
        self.uptimeField?.stringValue = online.map{ Preview.percent($0.average) } ?? "—"
        self.averageLatencyField?.stringValue = latency.map{ "\(Int($0.average.rounded())) ms" } ?? "—"
        self.maximumLatencyField?.stringValue = latency.map{ "\(Int($0.maximum.rounded())) ms" } ?? "—"
        self.connectivitySection?.setSubtitle(self.coverage(range, duration: online?.duration))
    }
    
    // Rounds down, so a short outage never reads as 100%.
    private static func percent(_ value: Double) -> String {
        let value = min(max(value, 0), 1) * 100
        guard value < 100 else { return "100%" }
        return String(format: "%.1f%%", floor(value * 10) / 10)
    }
    
    private func detailsView() -> NSView {
        let view = NSStackView()
        view.orientation = .vertical
        view.distribution = .gravityAreas
        view.spacing = 2
        
        self.totalUploadField = previewRow(view, color: self.uploadColor, title: "\(localizedString("Total upload")):", value: "0")
        self.totalDownloadField = previewRow(view, color: self.downloadColor, title: "\(localizedString("Total download")):", value: "0")
        self.statusField = previewBadgeRow(view, title: "\(localizedString("Status")):", ok: "Online", notOk: "Offline")
        self.connectivityField = previewBadgeRow(view, title: "\(localizedString("Internet connection")):", ok: "Online", notOk: "Offline")
        self.latencyField = previewRow(view, title: "\(localizedString("Latency")):", value: "0 ms")
        self.jitterField = previewRow(view, title: "\("Jitter"):", value: "0 ms")
        
        return view
    }
    
    private func interfaceView() -> NSView {
        let view = NSStackView()
        view.orientation = .vertical
        view.distribution = .gravityAreas
        view.spacing = 2
        
        self.interfaceField = previewRow(view, title: "\(localizedString("Interface")):", value: localizedString("Unknown"))
        self.interfaceStatusField = previewBadgeRow(view, title: "\(localizedString("Status")):")
        self.connectionTypeField = previewRow(view, title: "\(localizedString("Connection type")):", value: localizedString("Unknown"))
        self.macAddressField = previewRow(view, title: "\(localizedString("Physical address")):", value: localizedString("Unknown"))
        self.macAddressField?.isSelectable = true
        self.ssidField = previewRow(view, title: "\(localizedString("Network")):", value: "")
        self.ssidField?.superview?.isHidden = true
        self.bssidField = previewRow(view, title: "\("BSSID"):", value: "")
        self.bssidField?.isSelectable = true
        self.bssidField?.superview?.isHidden = true
        self.standardField = previewRow(view, title: "\(localizedString("Standard")):", value: "")
        self.standardField?.superview?.isHidden = true
        self.securityField = previewRow(view, title: "\(localizedString("Security")):", value: "")
        self.securityField?.superview?.isHidden = true
        self.channelField = previewRow(view, title: "\(localizedString("Channel")):", value: "")
        self.channelField?.superview?.isHidden = true
        self.signalField = previewRow(view, title: "\(localizedString("Signal")):", value: "")
        self.signalField?.superview?.isHidden = true
        self.speedField = previewRow(view, title: "\(localizedString("Speed")):", value: localizedString("Unknown"))
        
        return view
    }
    
    private func addressesView() -> NSView {
        let view = NSStackView()
        view.orientation = .vertical
        view.distribution = .fillEqually
        view.spacing = 2
        
        self.localIPField = previewRow(view, title: "\(localizedString("Local IP")):", value: localizedString("Unknown"), valueClass: CopyableValueField.self)
        self.localIPField?.isSelectable = true
        self.localIPField?.toolTip = localizedString("Click to copy")
        self.publicIPv4Field = previewRow(view, title: "\(localizedString("Public IP")) (v4):", value: "", valueClass: CopyableValueField.self)
        self.publicIPv4Field?.isSelectable = true
        self.publicIPv4Field?.toolTip = localizedString("Click to copy")
        self.publicIPv4Field?.superview?.isHidden = true
        self.publicIPv6Field = previewRow(view, title: "\(localizedString("Public IP")) (v6):", value: "", valueClass: CopyableValueField.self)
        self.publicIPv6Field?.isSelectable = true
        self.publicIPv6Field?.toolTip = localizedString("Click to copy")
        self.publicIPv6Field?.superview?.isHidden = true
        self.dnsField = previewRow(view, title: "\(localizedString("DNS Server")):", value: localizedString("Unknown"))
        self.dnsField?.isSelectable = true
        
        return view
    }
    
    private func topProcesses() -> NSView {
        let view = ProcessesView(
            values: [(localizedString("Downloading"), self.downloadColor), (localizedString("Uploading"), self.uploadColor)],
            n: self.numberOfProcesses,
            showPID: true
        )
        self.processes = view
        
        let section = PreferencesSection(title: localizedString("Top processes"), [view])
        section.isHidden = self.numberOfProcesses == 0 || self.topListMode == "apps" || self.topListMode == "off"
        self.processesSection = section
        
        return section
    }
    
    // Live per-app rates, shown instead of Top processes when the Top lists setting picks apps.
    private func topApps() -> NSView {
        let container: NSStackView = NSStackView()
        container.orientation = .vertical
        container.alignment = .leading
        container.spacing = 0
        container.addArrangedSubview(AppUsageRow.header(downloadColor: self.downloadColor, uploadColor: self.uploadColor))
        self.topAppsRows = []
        for _ in 0..<6 {
            let row = AppUsageRow()
            self.topAppsRows.append(row)
            container.addArrangedSubview(row)
            row.widthAnchor.constraint(equalTo: container.widthAnchor).isActive = true
        }
        container.addArrangedSubview(NSView()) // trailing filler keeps the rows at their height
        
        let section = PreferencesSection(title: localizedString("Top apps"), [container])
        section.isHidden = self.topListMode != "apps"
        self.topAppsSection = section
        
        return section
    }
    
    // Per-app totals: Live shows the cumulative totals since the reset, the history ranges
    // aggregate the samples recorded by the reader; the range follows the Usage history.
    private func appUsageHistoryView() -> NSView {
        let stack: NSStackView = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 0
        
        let liveContainer: NSStackView = NSStackView()
        liveContainer.orientation = .vertical
        liveContainer.alignment = .leading
        liveContainer.spacing = 0
        liveContainer.addArrangedSubview(AppUsageRow.header(downloadColor: self.downloadColor, uploadColor: self.uploadColor))
        self.appUsageLiveRows = []
        for _ in 0..<6 {
            let row = AppUsageRow()
            self.appUsageLiveRows.append(row)
            liveContainer.addArrangedSubview(row)
            row.widthAnchor.constraint(equalTo: liveContainer.widthAnchor).isActive = true
        }
        
        let historyContainer: NSStackView = NSStackView()
        historyContainer.orientation = .vertical
        historyContainer.alignment = .leading
        historyContainer.spacing = 0
        historyContainer.addArrangedSubview(AppUsageRow.header(downloadColor: self.downloadColor, uploadColor: self.uploadColor))
        self.appUsageHistoryRows = []
        for _ in 0..<6 {
            let row = AppUsageRow()
            self.appUsageHistoryRows.append(row)
            historyContainer.addArrangedSubview(row)
            row.widthAnchor.constraint(equalTo: historyContainer.widthAnchor).isActive = true
        }
        historyContainer.isHidden = true
        
        stack.addArrangedSubview(liveContainer)
        stack.addArrangedSubview(historyContainer)
        
        let section = PreferencesSection(title: localizedString("App usage history"), [stack])
        section.isHidden = self.topListMode != "both" && self.topListMode != "apps"
        self.appUsageHistorySection = section
        self.appUsageLiveContainer = liveContainer
        self.appUsageHistoryContainer = historyContainer
        
        return section
    }
    
    public func appUsageCallback(_ list: [Network_App]?) {
        self.latestApps = list
        self.renderTopApps()
        if self.appUsageRange == .live {
            self.renderAppUsageLive()
        }
    }
    
    private func renderAppUsageLive() {
        guard !self.appUsageLiveRows.isEmpty else { return }
        let hidden = self.hiddenApps
        var filled = 0
        for app in self.latestApps ?? [] where !hidden.contains(app.identifier) {
            guard filled < self.appUsageLiveRows.count else { break }
            self.appUsageLiveRows[filled].set(app)
            filled += 1
        }
        for i in filled..<self.appUsageLiveRows.count {
            self.appUsageLiveRows[i].clear()
        }
    }
    
    private func renderTopApps() {
        guard !self.topAppsRows.isEmpty else { return }
        let hidden = self.hiddenApps
        var filled = 0
        for app in self.latestApps ?? [] where !hidden.contains(app.identifier) {
            guard filled < self.topAppsRows.count else { break }
            self.topAppsRows[filled].set(app, rates: true)
            filled += 1
        }
        for i in filled..<self.topAppsRows.count {
            self.topAppsRows[i].clear()
        }
    }
    
    // The App usage list follows the range selected for the Usage history: Live shows the
    // cumulative totals since the reset, the history ranges aggregate the recorded samples.
    private func loadAppUsageHistory(_ range: HistoryRange) {
        self.appUsageRange = range
        if range == .live {
            self.appUsageHistoryContainer?.isHidden = true
            self.appUsageLiveContainer?.isHidden = false
            self.renderAppUsageLive()
            return
        }
        self.appUsageLiveContainer?.isHidden = true
        self.appUsageHistoryContainer?.isHidden = false
        
        let now = Date()
        let interval = range.interval
        let start = Date(timeIntervalSince1970: (floor(now.timeIntervalSince1970 / interval) * interval) - range.duration + interval)
        DB.shared.loadHistory(key: "\(self.module.stringValue)@AppUsageReader", from: start, to: now, interval: interval) { [weak self] buckets in
            self?.renderAppUsageHistory(buckets)
        }
    }
    
    private func renderAppUsageHistory(_ buckets: [HistoryBucket]) {
        guard !self.appUsageHistoryRows.isEmpty else { return }
        var known: [String: Network_App] = [:]
        if let list = self.latestApps {
            for app in list {
                known[app.identifier] = app
            }
        }
        let rows = AppUsageRow.aggregateAppUsage(buckets, hidden: self.hiddenApps, known: known)
        
        for (i, row) in self.appUsageHistoryRows.enumerated() {
            if i < rows.count {
                row.set(rows[i])
            } else {
                row.clear()
            }
        }
    }
    
    // Rebuilds the top lists after the Top lists setting changed.
    public func topListsUpdated() {
        DispatchQueue.main.async(execute: {
            guard self.contentLoaded else { return }
            let mode = self.topListMode
            self.processesSection?.isHidden = mode == "apps" || mode == "off" || self.numberOfProcesses == 0
            self.topAppsSection?.isHidden = mode != "apps"
            let showApps = mode == "both" || mode == "apps"
            self.appUsageHistorySection?.isHidden = !showApps
            if showApps {
                if self.appUsageRange == .live {
                    self.renderAppUsageLive()
                } else {
                    self.loadAppUsageHistory(self.appUsageRange)
                }
            }
        })
    }
    
    public func numberOfProcessesUpdated() {
        self.processes?.setLock(false)
        self.processes?.setNumberOfProcesses(self.numberOfProcesses)
        self.processesSection?.isHidden = self.numberOfProcesses == 0
        self.initializedProcesses = false
    }
    
    public func processCallback(_ list: [Network_Process]?) {
        guard let list else { return }
        
        DispatchQueue.main.async(execute: {
            self.latestProcesses = list
            guard self.contentLoaded else { return }
            self.renderProcesses(list)
        })
    }
    
    private func renderProcesses(_ list: [Network_Process]) {
        guard (self.window?.isVisible ?? false) || !self.initializedProcesses, let view = self.processes else { return }
        
        for i in 0..<view.count {
            if list.indices.contains(i) {
                let process = list[i]
                let download = Units(bytes: Int64(process.download)).getReadableSpeed(base: self.base, unit: self.speedUnit)
                let upload = Units(bytes: Int64(process.upload)).getReadableSpeed(base: self.base, unit: self.speedUnit)
                view.set(i, process, [download, upload])
            } else {
                view.set(i, nil, [])
            }
        }
        self.initializedProcesses = true
    }
    
    public func usageCallback(_ value: Network_Usage) {
        let date = Date()
        DispatchQueue.main.async(execute: {
            self.latestUsage = value
            self.chartHistory.append(upload: Double(value.bandwidth.upload), download: Double(value.bandwidth.download), at: date)
            self.chart?.historyUpdated()
            guard self.contentLoaded else { return }
            self.renderUsage(value)
        })
    }
    
    private func renderUsage(_ value: Network_Usage) {
        if (self.window?.isVisible ?? false) || !self.initialized {
            let upload = Units(bytes: value.bandwidth.upload).getReadableTuple(base: self.base, unit: self.speedUnit)
            let download = Units(bytes: value.bandwidth.download).getReadableTuple(base: self.base, unit: self.speedUnit)
            
            self.uploadRow?.setSpeed(upload.0, unit: upload.1)
            self.downloadRow?.setSpeed(download.0, unit: download.1)
            
            self.totalUploadField?.stringValue = Units(bytes: value.total.upload).getReadableMemory()
            self.totalDownloadField?.stringValue = Units(bytes: value.total.download).getReadableMemory()
            
            self.statusField?.setStatus(value.status)
            
            if let interface = value.interface {
                self.interfaceField?.stringValue = "\(interface.displayName) (\(interface.BSDName))"
                self.interfaceStatusField?.setStatus(interface.status)
                self.macAddressField?.stringValue = interface.address
                self.speedField?.stringValue = "\(Int(interface.transmitRate.rounded()))Mbps"
            } else {
                self.interfaceField?.stringValue = localizedString("Unknown")
                self.interfaceStatusField?.setStatus(nil)
                self.macAddressField?.stringValue = localizedString("Unknown")
                self.speedField?.stringValue = localizedString("Unknown")
            }
            
            self.connectionTypeField?.stringValue = value.connectionType?.rawValue.capitalized ?? localizedString("Unknown")
            
            let isWifi = value.connectionType == .wifi
            
            if isWifi, let ssid = value.wifiDetails.ssid {
                self.ssidField?.stringValue = ssid
                self.ssidField?.superview?.isHidden = false
            } else {
                self.ssidField?.superview?.isHidden = true
            }
            
            if isWifi, let bssid = value.wifiDetails.bssid {
                self.bssidField?.stringValue = bssid
                self.bssidField?.superview?.isHidden = false
            } else {
                self.bssidField?.superview?.isHidden = true
            }
            
            if isWifi, let standard = value.wifiDetails.standard {
                self.standardField?.stringValue = standard
                self.standardField?.superview?.isHidden = false
            } else {
                self.standardField?.superview?.isHidden = true
            }
            
            if isWifi, let security = value.wifiDetails.security {
                self.securityField?.stringValue = security
                self.securityField?.superview?.isHidden = false
            } else {
                self.securityField?.superview?.isHidden = true
            }
            
            if isWifi, let channel = value.wifiDetails.channel {
                var str = channel
                var extras: [String] = []
                if let band = value.wifiDetails.channelBand { extras.append(band) }
                if let width = value.wifiDetails.channelWidth { extras.append(width) }
                if !extras.isEmpty {
                    str += " (\(extras.joined(separator: ", ")))"
                }
                self.channelField?.stringValue = str
                self.channelField?.superview?.isHidden = false
            } else {
                self.channelField?.superview?.isHidden = true
            }
            
            if isWifi, let rssi = value.wifiDetails.RSSI {
                var str = "\(rssi) dBm"
                if let noise = value.wifiDetails.noise {
                    str += " (\(localizedString("Noise")): \(noise) dBm)"
                }
                self.signalField?.stringValue = str
                self.signalField?.superview?.isHidden = false
            } else {
                self.signalField?.superview?.isHidden = true
            }
            
            var localIP = localizedString("Unknown")
            if let v4 = value.laddr.v4, !v4.isEmpty {
                localIP = v4
            } else if let v6 = value.laddr.v6, !v6.isEmpty {
                localIP = v6
            }
            self.localIPField?.stringValue = localIP
            
            if let v4 = value.raddr.v4, !v4.isEmpty {
                var ip = v4
                if let cc = value.raddr.countryCode, !cc.isEmpty {
                    if let flag = countryFlag(cc) {
                        ip += " (\(flag) \(cc))"
                    } else {
                        ip += " (\(cc))"
                    }
                }
                self.publicIPv4Field?.stringValue = ip
                self.publicIPv4Field?.superview?.isHidden = false
            } else {
                self.publicIPv4Field?.superview?.isHidden = true
            }
            
            if let v6 = value.raddr.v6, !v6.isEmpty {
                var ip = v6
                if let cc = value.raddr.countryCode, !cc.isEmpty {
                    if let flag = countryFlag(cc) {
                        ip += " (\(flag) \(cc))"
                    } else {
                        ip += " (\(cc))"
                    }
                }
                self.publicIPv6Field?.stringValue = ip
                self.publicIPv6Field?.superview?.isHidden = false
            } else {
                self.publicIPv6Field?.superview?.isHidden = true
            }
            
            if !value.dns.isEmpty {
                self.dnsField?.stringValue = value.dns.joined(separator: ", ")
            } else {
                self.dnsField?.stringValue = localizedString("Unknown")
            }
            
            self.initialized = true
        }
        
        if let chart = self.chart {
            chart.setBase(self.base)
            chart.setSpeedUnit(self.speedUnit)
        }
        self.renderTraffic()
    }
    
    public func connectivityCallback(_ value: Network_Connectivity?) {
        let date = Date()
        DispatchQueue.main.async(execute: {
            self.latestConnectivity = value
            if let value {
                self.connectivityHistory.append(value.status, at: date)
                self.grid?.historyUpdated()
            }
            guard self.contentLoaded else { return }
            self.renderConnectivity(value)
        })
    }
    
    private func renderConnectivity(_ value: Network_Connectivity?) {
        if (self.window?.isVisible ?? false) || !self.connectionInitialized {
            if let value {
                self.connectivityField?.setStatus(value.status)
                self.latencyField?.stringValue = "\(Int(value.latency)) ms"
                self.jitterField?.stringValue = "\(Int(value.jitter)) ms"
            }
            self.connectionInitialized = true
        }
    }
}

private class BandwidthPreview: NSView {
    private let valueView = NSTextField(labelWithString: "")
    private let unitView = NSTextField(labelWithString: "")
    private let title: String
    
    public init(icon: String, title: String, color: NSColor) {
        self.title = title
        super.init(frame: .zero)
        
        let iconView = NSImageView()
        iconView.image = NSImage(systemSymbolName: icon, accessibilityDescription: nil)
        iconView.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 18, weight: .semibold)
        iconView.contentTintColor = color
        iconView.imageScaling = .scaleNone
        iconView.translatesAutoresizingMaskIntoConstraints = false
        
        let tile = NSView()
        tile.wantsLayer = true
        tile.layer?.cornerRadius = 8
        tile.layer?.backgroundColor = color.withAlphaComponent(0.1).cgColor
        tile.addSubview(iconView)
        
        self.valueView.font = .monospacedDigitSystemFont(ofSize: 26, weight: .bold)
        self.valueView.textColor = color
        self.valueView.lineBreakMode = .byTruncatingTail
        self.valueView.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        self.unitView.font = .systemFont(ofSize: 14, weight: .semibold)
        self.unitView.textColor = color
        
        let speed = NSStackView(views: [self.valueView, self.unitView])
        speed.alignment = .firstBaseline
        speed.spacing = 2
        
        let label = NSTextField(labelWithString: title)
        label.font = .systemFont(ofSize: 12)
        label.textColor = .secondaryLabelColor
        
        let details = NSStackView(views: [speed, label])
        details.orientation = .vertical
        details.alignment = .leading
        details.spacing = 0
        
        let content = NSStackView(views: [tile, details])
        content.alignment = .centerY
        content.spacing = 8
        content.translatesAutoresizingMaskIntoConstraints = false
        self.addSubview(content)
        
        NSLayoutConstraint.activate([
            tile.widthAnchor.constraint(equalToConstant: 36),
            tile.heightAnchor.constraint(equalTo: tile.widthAnchor),
            iconView.centerXAnchor.constraint(equalTo: tile.centerXAnchor),
            iconView.centerYAnchor.constraint(equalTo: tile.centerYAnchor),
            content.leadingAnchor.constraint(equalTo: self.centerXAnchor, constant: -70),
            content.centerYAnchor.constraint(equalTo: self.centerYAnchor),
            content.trailingAnchor.constraint(lessThanOrEqualTo: self.trailingAnchor),
            content.heightAnchor.constraint(lessThanOrEqualTo: self.heightAnchor)
        ])
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    public func setSpeed(_ value: String, unit: String) {
        self.valueView.stringValue = value
        self.unitView.stringValue = unit
        self.toolTip = "\(self.title): \(value) \(unit)"
    }
}
