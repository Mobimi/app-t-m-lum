//
//  PerformanceView.swift
//  MemoryLab
//

import SwiftUI
import UIKit
import Combine
import Metal

final class PerformanceMonitor: ObservableObject {
    @Published var cpuPercent: Double? = nil
    @Published var availableMemoryMB: UInt32 = 0
    @Published var wiredMemoryMB: UInt32 = 0
    @Published var compressedMemoryMB: UInt32 = 0
    @Published var thermalState: ProcessInfo.ThermalState = .nominal
    @Published var lowPowerMode = false
    @Published var batteryPercent: Int? = nil
    @Published var batteryStateText = "Unavailable"
    @Published var gpuName = "Unavailable"
    @Published var gpuWorkingSetMB: UInt64 = 0
    @Published var gpuAllocatedMB: UInt64 = 0
    @Published var gpuUnifiedMemory = false

    let totalMemoryMB: UInt64 = ProcessInfo.processInfo.physicalMemory / 1_048_576

    private let gpu = MTLCreateSystemDefaultDevice()
    private var timer: Timer?

    init() {
        UIDevice.current.isBatteryMonitoringEnabled = true
    }

    func start() {
        perfmon_cpu_reset()
        refresh()
        timer?.invalidate()
        let newTimer = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.refresh()
        }
        RunLoop.main.add(newTimer, forMode: .common)
        timer = newTimer
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        perfmon_cpu_reset()
    }

    func refresh() {
        var cpu: Double = 0
        if perfmon_cpu_usage_percent(&cpu) == 0 {
            cpuPercent = cpu
        }

        var available: UInt32 = 0
        var wired: UInt32 = 0
        var compressed: UInt32 = 0
        if perfmon_memory_stats(&available, &wired, &compressed) == 0 {
            availableMemoryMB = available
            wiredMemoryMB = wired
            compressedMemoryMB = compressed
        }

        thermalState = ProcessInfo.processInfo.thermalState
        lowPowerMode = ProcessInfo.processInfo.isLowPowerModeEnabled

        let level = UIDevice.current.batteryLevel
        if level >= 0 {
            batteryPercent = Int((level * 100).rounded())
            switch UIDevice.current.batteryState {
            case .charging: batteryStateText = "charging"
            case .full: batteryStateText = "full"
            case .unplugged: batteryStateText = "battery"
            case .unknown: batteryStateText = "unknown state"
            @unknown default: batteryStateText = "unknown state"
            }
        } else {
            batteryPercent = nil
            batteryStateText = "Unavailable"
        }

        if let gpu {
            gpuName = gpu.name
            gpuWorkingSetMB = gpu.recommendedMaxWorkingSetSize / 1_048_576
            gpuAllocatedMB = UInt64(max(0, gpu.currentAllocatedSize)) / 1_048_576
            gpuUnifiedMemory = gpu.hasUnifiedMemory
        }
    }
}

struct PerformanceView: View {
    @StateObject private var monitor = PerformanceMonitor()

    private var thermalText: String {
        switch monitor.thermalState {
        case .nominal: return "Nominal"
        case .fair: return "Fair"
        case .serious: return "Serious"
        case .critical: return "Critical"
        @unknown default: return "Unknown"
        }
    }

    private var thermalColor: Color {
        switch monitor.thermalState {
        case .nominal: return .green
        case .fair: return .yellow
        case .serious: return .orange
        case .critical: return .red
        @unknown default: return .secondary
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    row("CPU load", monitor.cpuPercent.map { String(format: "%.1f%%", $0) } ?? "Sampling…")
                    row("Physical RAM", "\(monitor.totalMemoryMB) MB")
                    row("Available memory (approx.)", "\(monitor.availableMemoryMB) MB", color: .green)
                    row("Wired memory", "\(monitor.wiredMemoryMB) MB")
                    row("Compressed memory", "\(monitor.compressedMemoryMB) MB")
                } header: {
                    HeaderLabel(text: "CPU & Memory", icon: "speedometer")
                } footer: {
                    Text("Available is an approximation (free + file-backed + purgeable pages), not an exact free-RAM value.")
                }

                Section {
                    row("Thermal state", thermalText, color: thermalColor)
                    row("Low Power Mode", monitor.lowPowerMode ? "On" : "Off")
                    row("Battery", monitor.batteryPercent.map { "\($0)% · \(monitor.batteryStateText)" } ?? "Unavailable")
                } header: {
                    HeaderLabel(text: "Thermal & Power", icon: "thermometer")
                } footer: {
                    Text("Thermal state comes from ProcessInfo (nominal / fair / serious / critical), not a temperature in °C.")
                }

                Section {
                    row("GPU", monitor.gpuName)
                    row("Recommended working set", monitor.gpuWorkingSetMB > 0 ? "\(monitor.gpuWorkingSetMB) MB" : "—")
                    row("This app's Metal allocation", "\(monitor.gpuAllocatedMB) MB")
                    row("Unified memory", monitor.gpuUnifiedMemory ? "Yes" : "No")
                } header: {
                    HeaderLabel(text: "GPU", icon: "cpu")
                } footer: {
                    Text("Read-only. recommendedMaxWorkingSetSize is an estimate, not a hardware cap. GPU utilization is not exposed by public iOS APIs.")
                }

                Section {
                    Text("This dashboard is read-only and does not need the exploit. CPU priority tweaks, daemon toggles and a Low Power Mode switch are not enabled in this build.")
                        .font(.footnote)
                        .foregroundColor(.secondary)
                } header: {
                    HeaderLabel(text: "Notes", icon: "info.circle")
                }
            }
            .navigationTitle("Performance")
            .onAppear { monitor.start() }
            .onDisappear { monitor.stop() }
        }
    }

    private func row(_ title: String, _ value: String, color: Color = .secondary) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value)
                .foregroundColor(color)
                .monospacedDigit()
                .multilineTextAlignment(.trailing)
        }
    }
}
