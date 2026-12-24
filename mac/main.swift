import AppKit
import IOBluetooth
import OSLog
import ServiceManagement

let logger = Logger(subsystem: "com.pknspace.nimay", category: "app")
func log(_ s: String) { logger.notice("\(s, privacy: .public)") }

extension IOBluetoothDevice {
    /// Upper-case, colon-separated, as Android writes it.
    var address: String { (addressString ?? "").uppercased().replacingOccurrences(of: "-", with: ":") }
    var addressBytes: Data { Data(address.split(separator: ":").compactMap { UInt8($0, radix: 16) }) }
}

final class App: NSObject, NSApplicationDelegate, NSMenuDelegate {
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    var status = ""
    var busy = false { didSet { refresh() } }
    var failed = false { didSet { refresh() } }

    let link = Link()
    let updater = Updater()
    var watchers: [IOBluetoothUserNotification] = []
    var disconnectWatcher: IOBluetoothUserNotification?
    var deadline = Date()
    var pulls = 0

    // MARK: Devices

    func paired(_ major: Int) -> [IOBluetoothDevice] {
        var seen = Set<String>()
        return (IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice] ?? [])
            .filter { Int($0.deviceClassMajor) == major && seen.insert($0.address).inserted }
    }
    var allBuds: [IOBluetoothDevice] { paired(kBluetoothDeviceClassMajorAudio) }

    func chosen(_ key: String, _ list: [IOBluetoothDevice]) -> IOBluetoothDevice? {
        let saved = UserDefaults.standard.string(forKey: key)
        return list.first { $0.address == saved } ?? (list.count == 1 ? list[0] : nil)
    }
    var buds: IOBluetoothDevice? { chosen("buds", allBuds) }

    // MARK: Start

    func applicationDidFinishLaunching(_ n: Notification) {
        item.button?.target = self
        item.button?.action = #selector(clicked)
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        link.onWanted = { [weak self] in self?.letGo() }
        link.start()
        if let w = IOBluetoothDevice.register(forConnectNotifications: self, selector: #selector(deviceConnected(_:device:))) {
            watchers.append(w)
        }
        refresh()
        // Lets scripts and hotkey apps trigger it: scripts/connect.sh.
        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(pull), name: .init("com.pknspace.nimay.connect"), object: nil)
        Task { await updater.check(asked: false) }
    }

    @objc func deviceConnected(_ n: IOBluetoothUserNotification, device: IOBluetoothDevice) {
        guard device.address == buds?.address else { return }
        disconnectWatcher?.unregister()
        disconnectWatcher = device.register(forDisconnectNotification: self, selector: #selector(deviceGone(_:device:)))
        log("buds connected")
        failed = false
    }
    @objc func deviceGone(_ n: IOBluetoothUserNotification, device: IOBluetoothDevice) {
        log("buds disconnected")
        refresh()
    }

    // MARK: Take the buds

    @objc func pull() {
        guard !busy else { return }
        guard let buds else { return fail("Choose your earbuds in the menu") }
        if buds.isConnected() { status = "Already on this Mac"; return refresh() }
        failed = false
        busy = true
        status = "Connecting…"
        log("pull")
        link.ask(buds.addressBytes) { [weak self] why in
            log(why)
            self?.deadline = Date().addingTimeInterval(15)
            self?.giveUp(after: 20)
            self?.connect()
        }
    }

    /// macOS sometimes never reports how a connection went (seen when the buds had lost their pairing),
    /// which would leave this busy and ignoring clicks for good.
    func giveUp(after seconds: Double) {
        pulls += 1
        let n = pulls
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in
            guard let self, self.busy, n == self.pulls else { return }
            if self.buds?.isConnected() == true { return self.connected() }
            self.fail("Earbuds didn't finish connecting. If this keeps happening, pair them again")
        }
    }

    func connect() {
        guard let buds else { return fail("Choose your earbuds in the menu") }
        if buds.isConnected() { return connected() }
        let r = buds.openConnection(self)
        if r != kIOReturnSuccess { retry(r) }
    }
    @objc func connectionComplete(_ device: IOBluetoothDevice, status r: IOReturn) {
        guard busy else { return }
        r == kIOReturnSuccess ? connected() : retry(r)
    }
    func retry(_ r: IOReturn) {
        log("connect failed \(r)")
        guard Date() < deadline else { return fail("Couldn't reach the earbuds") }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { [weak self] in
            if self?.busy == true { self?.connect() }
        }
    }
    func connected() {
        log("connected")
        status = "On this Mac"
        busy = false
    }
    func fail(_ s: String) {
        log(s)
        status = s
        failed = true
        busy = false
    }

    // MARK: Let the phone take them

    func letGo() {
        log("phone wants the buds")
        guard let buds, !busy, buds.isConnected() else { return }
        let r = buds.closeConnection()
        if r != kIOReturnSuccess { log("letting go failed \(r)") }
        refresh()
    }

    // MARK: Menu bar

    func refresh() {
        let here = buds?.isConnected() == true
        link.held = here ? buds?.addressBytes : nil
        let name = busy ? "ellipsis" : failed ? "exclamationmark.triangle" : "earbuds"
        item.button?.image = NSImage(systemSymbolName: name, accessibilityDescription: "Nimay")
        item.button?.appearsDisabled = !here && !busy && !failed
        item.button?.toolTip = busy || failed ? status : here ? "Earbuds are on this Mac" : "Click to connect earbuds here"
    }

    @objc func clicked() {
        let e = NSApp.currentEvent
        if e?.type == .rightMouseUp || e?.modifierFlags.contains(.control) == true || buds == nil || buds?.isConnected() == true {
            let menu = buildMenu()
            menu.delegate = self
            item.menu = menu
            item.button?.performClick(nil)
        } else { pull() }
    }
    func menuDidClose(_ menu: NSMenu) { item.menu = nil }

    func buildMenu() -> NSMenu {
        let m = NSMenu()
        let here = buds?.isConnected() == true
        m.addItem(withTitle: busy || failed ? status : here ? "Earbuds are on this Mac" : "Earbuds aren't on this Mac", action: nil, keyEquivalent: "")
        if !here { add(m, "Connect here", #selector(pull)) }
        m.addItem(.separator())
        section(m, "Earbuds", "buds", allBuds, buds)
        m.addItem(.separator())
        add(m, "Open at Login", #selector(toggleLogin)).state = SMAppService.mainApp.status == .enabled ? .on : .off
        add(m, "Check for Updates…", #selector(checkForUpdates))
        m.addItem(withTitle: "Quit Nimay", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        return m
    }

    @discardableResult func add(_ m: NSMenu, _ title: String, _ action: Selector) -> NSMenuItem {
        let i = m.addItem(withTitle: title, action: action, keyEquivalent: "")
        i.target = self
        return i
    }
    func section(_ m: NSMenu, _ title: String, _ key: String, _ list: [IOBluetoothDevice], _ current: IOBluetoothDevice?) {
        let sub = NSMenu()
        if list.isEmpty { sub.addItem(withTitle: "Pair it in Bluetooth settings first", action: nil, keyEquivalent: "") }
        for d in list {
            let i = add(sub, d.name ?? d.address, #selector(choose(_:)))
            i.representedObject = [key, d.address]
            i.state = d.address == current?.address ? .on : .off
        }
        m.addItem(withTitle: "\(title): \(current?.name ?? "choose")", action: nil, keyEquivalent: "").submenu = sub
    }
    @objc func choose(_ i: NSMenuItem) {
        guard let v = i.representedObject as? [String] else { return }
        UserDefaults.standard.set(v[1], forKey: v[0])
        failed = false
    }
    @objc func checkForUpdates() { Task { await updater.check(asked: true) } }
    @objc func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() }
            else { try SMAppService.mainApp.register() }
        } catch { fail("Open at Login: \(error.localizedDescription)") }
    }
}

let app = NSApplication.shared
let delegate = App()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
