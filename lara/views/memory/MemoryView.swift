//
//  MemoryView.swift
//  MemoryLab
//

import SwiftUI
import Darwin

struct MemoryProcess: Identifiable, Hashable {
    let pid: Int32
    let processName: String
    let displayName: String?
    let uid: UInt32

    var id: Int32 { pid }

    var label: String {
        if let displayName, !displayName.isEmpty, displayName != processName {
            return "\(displayName) — \(processName)"
        }
        return processName
    }
}

struct MemoryView: View {
    @EnvironmentObject private var mgr: laramgr
    @Environment(\.scenePhase) private var scenePhase

    @State private var armed = false
    @State private var processes: [MemoryProcess] = []
    @State private var selectedPid: Int32? = nil
    @State private var memoryLimit: Double = 3072
    @State private var priority: Int = 0
    @State private var busy = false
    @State private var refreshing = false
    @State private var statusText: String? = nil
    @State private var statusIsError = false
    @State private var currentLimitText: String? = nil
    @State private var currentSwappable: Bool? = nil
    @State private var appSwapFlag: Int32 = -1
    @State private var availableMemoryMB: UInt32 = 0
    @State private var didInitialRefresh = false
    @State private var closeAfterCurrentOperation = false

    private let priorityOptions: [Int] = [0, 140]

    private var totalMemoryMB: Double {
        Double(ProcessInfo.processInfo.physicalMemory) / 1_048_576.0
    }

    private var maxLimitMB: Double {
        min(4096.0, max(1024.0, totalMemoryMB - 1024.0))
    }

    private var limitRange: ClosedRange<Double> {
        512.0...maxLimitMB
    }

    private var selectedProcess: MemoryProcess? {
        processes.first { $0.pid == selectedPid }
    }

    private var swapFlagText: String {
        if appSwapFlag == 1 { return "enabled" }
        if appSwapFlag == 0 { return "disabled by kernel" }
        return "unavailable"
    }

    var body: some View {
        NavigationStack {
            List {
                controlSection

                if !mgr.dsready {
                    Section {
                        Text("Run the exploit in the first tab first. After Kernel R/W is ready, come back here and arm memory control.")
                            .foregroundColor(.secondary)
                    } header: {
                        HeaderLabel(text: "Getting Started", icon: "info.circle")
                    }
                } else {
                    if !mgr.hasOffsets {
                        Section {
                            Text("Kernelcache offsets are missing. Go to the first tab and tap Fetch Kernelcache before arming memory control.")
                                .foregroundColor(.secondary)
                        } header: {
                            HeaderLabel(text: "Kernelcache Needed", icon: "info.circle")
                        }
                    }
                    targetSection
                    if armed {
                        limitSection
                    }
                    swapSection
                    notesSection
                }
            }
            .navigationTitle("Memory")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(action: refreshAll) {
                        Image(systemName: "arrow.clockwise")
                    }
                    .disabled(!mgr.dsready || busy)
                }
            }
            .onAppear {
                if !didInitialRefresh {
                    didInitialRefresh = true
                    memoryLimit = min(3072.0, maxLimitMB)
                }
                refreshAll()
            }
            .onChange(of: mgr.dsready) { ready in
                if ready {
                    refreshAll()
                } else {
                    armed = false
                    processes = []
                    selectedPid = nil
                    currentLimitText = nil
                    currentSwappable = nil
                }
            }
            .onChange(of: mgr.sbxready) { ready in
                if ready, mgr.dsready {
                    refreshProcesses()
                }
            }
            .onChange(of: selectedPid) { pid in
                currentLimitText = nil
                currentSwappable = nil
                if let pid, armed {
                    loadCurrent(pid: pid)
                }
            }
            .onChange(of: scenePhase) { phase in
                if phase == .background {
                    if armed, !busy {
                        closeSession(message: "launchd session closed because MemoryLab left the foreground.")
                    } else if armed || busy {
                        closeAfterCurrentOperation = true
                    }
                } else if phase == .active, !busy {
                    refreshAll()
                }
            }
            .onDisappear {
                if armed, !busy {
                    closeSession()
                } else if armed || busy {
                    closeAfterCurrentOperation = true
                }
            }
        }
    }

    private var controlSection: some View {
        Section {
            HStack {
                Text("Jetsam control")
                Spacer()
                Image(systemName: armed ? "checkmark.circle.fill" : "circle")
                    .foregroundColor(armed ? .green : .secondary)
            }

            Button(action: armControl) {
                Label(armed ? "Memory control armed" : "Arm memory control", systemImage: "lock.open")
            }
            .disabled(armed || busy || !mgr.dsready || !mgr.hasOffsets)

            if armed {
                Button(role: .destructive, action: disarmControl) {
                    Label("Close launchd session", systemImage: "lock")
                }
                .disabled(busy)
            }

            if let statusText {
                Text(statusText)
                    .font(.footnote)
                    .foregroundColor(statusIsError ? .red : .green)
            }
        } header: {
            HeaderLabel(text: "Memory Control", icon: "memorychip")
        } footer: {
            Text("Creates a RemoteCall stable thread inside launchd and uses it to call memorystatus_control as root. No files are changed. The session is one-shot: it closes after an Apply and when MemoryLab leaves the foreground. Tap Close launchd session before force-quitting. This is not a jailbreak.")
        }
    }

    private var targetSection: some View {
        Section {
            if processes.isEmpty {
                Text(refreshing ? "Scanning running apps..." : "No running user apps found. Open the game, then refresh.")
                    .foregroundColor(.secondary)
            } else {
                Picker("Running app", selection: $selectedPid) {
                    Text("Select an app").tag(Int32?.none)
                    ForEach(processes) { process in
                        Text("\(process.label) · \(process.pid)")
                            .tag(Optional(process.pid))
                    }
                }
                .pickerStyle(.menu)

                if let process = selectedProcess {
                    Text("PID \(process.pid) · uid \(process.uid)")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .monospacedDigit()
                }

                if let currentLimitText {
                    Text(currentLimitText)
                        .font(.footnote)
                        .foregroundColor(.secondary)
                        .monospacedDigit()
                }
            }

            Button(action: refreshProcesses) {
                Label("Refresh running apps", systemImage: "arrow.clockwise")
            }
            .disabled(refreshing || busy || !mgr.dsready)
        } header: {
            HeaderLabel(text: "Running Apps", icon: "app.badge")
        } footer: {
            Text("Lists running processes owned by uid 501; known system daemons are hidden. After Initialize System, installed-app names are added as labels. A missing app-name match no longer hides a running app.")
        }
    }

    private var limitSection: some View {
        Section {
            HStack {
                Text("Limit")
                Spacer()
                Text("\(Int(memoryLimit)) MB")
                    .monospacedDigit()
                    .foregroundColor(.secondary)
            }

            Slider(value: $memoryLimit, in: limitRange, step: 256) {
                Text("Memory limit")
            }

            Text("Device RAM \(Int(totalMemoryMB)) MB · available approx \(availableMemoryMB) MB · slider 512–\(Int(maxLimitMB)) MB.")
                .font(.footnote)
                .foregroundColor(.secondary)

            Picker("Priority", selection: $priority) {
                ForEach(priorityOptions, id: \.self) { value in
                    Text(priorityLabel(value)).tag(value)
                }
            }
            .pickerStyle(.menu)

            Button(action: { applyLimit(reset: false) }) {
                Label("Apply boost", systemImage: "bolt.fill")
            }
            .disabled(busy || selectedPid == nil)

            Button(action: { applyLimit(reset: true) }) {
                Label("Reset to system default", systemImage: "arrow.counterclockwise")
            }
            .disabled(busy || selectedPid == nil)
        } header: {
            HeaderLabel(text: "Memory Limit", icon: "gauge")
        } footer: {
            Text("A boost raises only the active Jetsam limit; inactive stays at the system default (3072 MB) and drops when the app is not active. Auto priority uses the normal foreground band (100); 140 is the highest manual option. Above 3072 MB, MemoryLab requires enough headroom (1536 MB reserve + the increase). The launchd session closes after Apply. This adds no RAM.")
        }
    }

    private var swapSection: some View {
        Section {
            HStack {
                Text("App swap")
                Spacer()
                Text(swapFlagText)
                    .foregroundColor(appSwapFlag == 1 ? .green : .secondary)
            }

            if appSwapFlag == 1 {
                if let pid = selectedPid, let currentSwappable {
                    Text("Selected app coalition: \(currentSwappable ? "swappable" : "not swappable")")
                        .font(.footnote)
                        .foregroundColor(.secondary)
                }

                Button(action: markSwappable) {
                    Label("Mark selected app swappable", systemImage: "arrow.left.arrow.right")
                }
                .disabled(busy || !armed || selectedPid == nil)
            } else {
                Text("This A14 iPhone does not expose full app swap. iOS still compresses and swaps suspended apps with its built-in freezer automatically; no fake virtual-RAM switch is added here.")
                    .font(.footnote)
                    .foregroundColor(.secondary)
            }
        } header: {
            HeaderLabel(text: "Swap / Virtual Memory", icon: "arrow.left.arrow.right")
        } footer: {
            Text("Probe: kern.memorystatus_swap_all_apps = \(appSwapFlag). Full app swap is dependent on the device and kernel configuration. Marking is one-way until the target coalition exits.")
        }
    }

    private var notesSection: some View {
        Section {
            Text("Limit/priority overrides are per boot/runtime and disappear when the target exits, the app is respawned, or after a respring. Reapply if the game launches again.")
                .font(.footnote)
                .foregroundColor(.secondary)
            Text("This is kernel read/write tooling, not a full jailbreak. Do not use it on a device with data you cannot afford to lose.")
                .font(.footnote)
                .foregroundColor(.secondary)
        } header: {
            HeaderLabel(text: "Important", icon: "exclamationmark.triangle")
        }
    }

    private func priorityLabel(_ value: Int) -> String {
        switch value {
        case 0: return "Auto · 100 (recommended)"
        case 100: return "Foreground · 100"
        case 140: return "High · 140"
        default: return "\(value)"
        }
    }

    private func updateAvailableMemory() {
        var available: UInt32 = 0
        if memctl_available_memory_mb(&available) == 0 {
            availableMemoryMB = available
        }
    }

    private func setStatus(_ text: String, error: Bool) {
        statusText = text
        statusIsError = error
    }

    private func closeSession(message: String? = nil) {
        _ = memctl_restore()
        armed = false
        currentLimitText = nil
        currentSwappable = nil
        closeAfterCurrentOperation = false
        if let message {
            setStatus(message, error: false)
        }
    }

    private func errorText(_ prefix: String, _ code: Int32) -> String {
        let detail = String(cString: memctl_last_message())
        if code == 0 {
            return detail.isEmpty ? prefix : "\(prefix): \(detail)"
        }
        return detail.isEmpty ? "\(prefix) (errno \(code))" : "\(prefix): \(detail) (errno \(code))"
    }

    private func refreshAll() {
        guard mgr.dsready else {
            armed = false
            currentLimitText = nil
            currentSwappable = nil
            return
        }

        armed = memctl_is_ready() == 1
        appSwapFlag = memctl_swap_all_apps_enabled()
        updateAvailableMemory()
        memoryLimit = min(max(memoryLimit, limitRange.lowerBound), limitRange.upperBound)
        refreshProcesses()
        if armed, let pid = selectedPid {
            loadCurrent(pid: pid)
        }
    }

    private func refreshProcesses() {
        guard mgr.dsready else {
            processes = []
            selectedPid = nil
            return
        }

        refreshing = true
        var displayMap: [String: String] = [:]
        var prefixMap: [String: String] = [:]
        if mgr.sbxready, let appList = mgr.getAppList() {
            for (_, info) in appList where !info.executable.isEmpty {
                let display = info.displayName.isEmpty ? info.bundleName : info.displayName
                let finalDisplay = display.isEmpty ? info.executable : display
                let executable = info.executable.lowercased()
                displayMap[executable] = finalDisplay
                prefixMap[String(executable.prefix(32))] = finalDisplay
                prefixMap[String(executable.prefix(31))] = finalDisplay
            }
        }

        var count: Int32 = 0
        guard let entries = proclist(nil, &count) else {
            refreshing = false
            setStatus("Could not read the running-process list.", error: true)
            return
        }
        defer { free_proclist(entries) }

        let hiddenSystemNames: Set<String> = [
            "springboard", "backboardd", "launchd", "runningboardd", "assertiond",
            "lsd", "logd", "watchdogd", "thermalmonitord", "powerd", "configd",
            "symptomsd", "mediaserverd", "coreaudiod", "audiomxd", "lockdownd",
            "installd", "amfid", "mobileassetd", "reportcrash", "osanalyticshelper",
            "diagnosticd", "syslogd", "notifyd", "distnoted", "usereventagent",
            "tccd", "bluetoothd", "wifid", "commcenter", "securityd", "trustd",
            "keybagd", "fseventsd", "suggestd", "searchd", "dasd", "duetexpertd",
            "chronod", "sharingd", "apsd", "identityservicesd", "imagent",
            "maild", "appstored",
        ]
        let ownPid = getpid()
        var found: [MemoryProcess] = []

        for index in 0..<Int(count) {
            let entry = entries[index]
            let pid = Int32(bitPattern: entry.pid)
            if pid <= 0 || pid == ownPid || entry.uid != 501 { continue }

            let name = withUnsafePointer(to: entry.name) { pointer in
                pointer.withMemoryRebound(to: CChar.self, capacity: 32) {
                    String(cString: $0)
                }
            }
            if name.isEmpty { continue }

            let lowerName = name.lowercased()
            if hiddenSystemNames.contains(lowerName) { continue }
            let display = displayMap[lowerName] ?? prefixMap[lowerName]

            found.append(
                MemoryProcess(
                    pid: pid,
                    processName: name,
                    displayName: display,
                    uid: entry.uid
                )
            )
        }

        found.sort {
            let lhsMapped = $0.displayName != nil
            let rhsMapped = $1.displayName != nil
            if lhsMapped != rhsMapped {
                return lhsMapped && !rhsMapped
            }
            return $0.label.localizedCaseInsensitiveCompare($1.label) == .orderedAscending
        }
        processes = found
        refreshing = false

        if let pid = selectedPid, !found.contains(where: { $0.pid == pid }) {
            selectedPid = nil
        }
        if found.isEmpty {
            setStatus("No matching running apps found. Open the game, then refresh.", error: false)
        }
    }

    private func armControl() {
        guard !busy, mgr.dsready, mgr.hasOffsets else { return }
        busy = true
        setStatus("Arming via launchd RemoteCall…", error: false)

        DispatchQueue.global(qos: .userInitiated).async {
            let error = memctl_prepare()
            let message = String(cString: memctl_last_message())
            DispatchQueue.main.async {
                busy = false
                armed = error == 0
                if armed {
                    setStatus(message.isEmpty ? "Memory control armed." : message, error: false)
                    appSwapFlag = memctl_swap_all_apps_enabled()
                    updateAvailableMemory()
                    mgr.logmsg("(mem) \(message)")
                    refreshProcesses()
                    if closeAfterCurrentOperation {
                        closeSession(message: "launchd session closed because MemoryLab left the foreground.")
                    } else if let pid = selectedPid {
                        loadCurrent(pid: pid)
                    }
                } else {
                    setStatus(errorText("Arm failed", error), error: true)
                    mgr.logmsg("(mem) \(errorText("Arm failed", error))")
                    closeAfterCurrentOperation = false
                }
            }
        }
    }

    private func disarmControl() {
        guard armed, !busy else { return }
        closeSession(message: "launchd RemoteCall session closed.")
        mgr.logmsg("(mem) launchd RemoteCall session closed")
    }

    private func loadCurrent(pid: Int32) {
        guard armed else {
            currentLimitText = nil
            currentSwappable = nil
            return
        }
        guard !busy else { return }

        busy = true
        let checkSwappable = appSwapFlag == 1
        DispatchQueue.global(qos: .userInitiated).async {
            var active: Int32 = 0
            var inactive: Int32 = 0
            var activeAttr: UInt32 = 0
            var inactiveAttr: UInt32 = 0
            let error = memctl_get_limit(pid, &active, &inactive, &activeAttr, &inactiveAttr)

            var swappableResult: Bool? = nil
            if error == 0 && checkSwappable {
                var isSwappable: Int32 = 0
                let swapError = memctl_get_swappable(pid, &isSwappable)
                if swapError == 0 {
                    swappableResult = isSwappable != 0
                }
            }

            DispatchQueue.main.async {
                busy = false
                if closeAfterCurrentOperation {
                    closeSession(message: "launchd session closed because MemoryLab left the foreground.")
                    return
                }
                guard armed, selectedPid == pid else { return }
                if error == 0 {
                    let fatalActive = (activeAttr & 1) != 0
                    let fatalInactive = (inactiveAttr & 1) != 0
                    currentLimitText = "Current: \(active) MB active\(fatalActive ? " (fatal)" : "") / \(inactive) MB inactive\(fatalInactive ? " (fatal)" : "")"
                    if active > 0 {
                        memoryLimit = min(max(Double(active), limitRange.lowerBound), limitRange.upperBound)
                    }
                } else {
                    currentLimitText = "Current limit unavailable (errno \(error))"
                }
                currentSwappable = swappableResult
            }
        }
    }

    private func applyLimit(reset: Bool) {
        guard let pid = selectedPid, armed, !busy else { return }
        let value: Int32 = reset ? 0 : Int32(memoryLimit.rounded())
        let resolvedPriority: Int32 = reset ? 100 : Int32(priority == 0 ? 100 : priority)
        busy = true

        DispatchQueue.global(qos: .userInitiated).async {
            var error = memctl_set_limit(pid, value)
            let limitMessage = String(cString: memctl_last_message())
            var message = limitMessage

            if error == 0 {
                error = memctl_set_priority(pid, resolvedPriority)
                let priorityMessage = String(cString: memctl_last_message())
                if error == 0 {
                    message = "\(limitMessage) \(priorityMessage)"
                } else {
                    message = "Limit applied, but priority failed: \(priorityMessage)"
                }
            }

            // One-shot: never leave launchd hijacked after an apply attempt.
            _ = memctl_restore()

            DispatchQueue.main.async {
                busy = false
                closeAfterCurrentOperation = false
                armed = false
                currentLimitText = nil
                currentSwappable = nil
                updateAvailableMemory()
                if error == 0 {
                    setStatus(message, error: false)
                    mgr.logmsg("(mem) \(message)")
                } else {
                    let text = message.isEmpty ? "Apply failed (errno \(error))." : "\(message) (errno \(error))"
                    setStatus(text, error: true)
                    mgr.logmsg("(mem) \(text)")
                }
            }
        }
    }

    private func markSwappable() {
        guard let pid = selectedPid, armed, !busy, appSwapFlag == 1 else { return }
        busy = true

        DispatchQueue.global(qos: .userInitiated).async {
            let error = memctl_mark_swappable(pid)
            let message = String(cString: memctl_last_message())
            _ = memctl_restore()
            DispatchQueue.main.async {
                busy = false
                closeAfterCurrentOperation = false
                armed = false
                currentLimitText = nil
                currentSwappable = nil
                if error == 0 {
                    setStatus(message, error: false)
                    mgr.logmsg("(mem) \(message)")
                } else {
                    setStatus(errorText("Swap request failed", error), error: true)
                }
            }
        }
    }
}
