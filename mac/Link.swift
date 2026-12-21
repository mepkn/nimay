import CoreBluetooth

/// How the two devices ask each other to let go of the buds, over Bluetooth Low Energy.
///
/// - Phone wants them: it broadcasts a service UUID ending in the buds' address. The Mac listens for
///   that while it has the buds, and lets go. No reply; the phone just starts connecting.
/// - Mac wants them: the phone, while it has the buds, advertises a service with one writable
///   characteristic. The Mac writes the buds' address there; the write is answered once they are free.
///
/// The Mac always opens the connection, because encryption fails when the phone does ("MIC
/// failure"). Not RFCOMM: bluetoothd leaks a slot per RFCOMM listener and refuses connections after
/// about 30. Must match Link.java.
final class Link: NSObject, CBCentralManagerDelegate, CBPeripheralDelegate {
    static let phone = CBUUID(string: "7b1f4c52-3d0e-4a86-9c55-6b61616e0002")
    static let release = CBUUID(string: "7b1f4c52-3d0e-4a86-9c55-6b61616e0003")
    static func wanted(_ address: Data) -> CBUUID {
        CBUUID(string: "7b1f4c52-3d0e-4a86-9c56-" + address.map { String(format: "%02x", $0) }.joined())
    }

    /// The phone wants the buds.
    var onWanted: () -> Void = {}
    /// Address of the buds while they are on this Mac, which is when the phone may ask for them.
    var held: Data? { didSet { if held != oldValue { listen() } } }

    private var client: CBCentralManager!
    private var peer: CBPeripheral?
    private var message = Data()
    private var done: ((String) -> Void)?
    private var attempt = 0

    func start() { client = CBCentralManager(delegate: self, queue: .main) }

    // MARK: Being asked

    private func listen() {
        guard client.state == .poweredOn, done == nil else { return }
        client.stopScan() // a new scan reports a phone again even if the last one saw it
        if let held { client.scanForPeripherals(withServices: [Self.wanted(held)]) }
    }

    // MARK: Asking

    /// `done` always runs, with what happened. No phone found means it isn't holding the buds.
    func ask(_ address: Data, _ done: @escaping (String) -> Void) {
        guard client.state == .poweredOn else { return done("bluetooth not ready") }
        self.done = done
        message = address
        attempt += 1
        let n = attempt
        client.scanForPeripherals(withServices: [Self.phone])
        after(3, n) { if self.peer == nil { self.finish("phone doesn't have them") } }
        after(9, n) { self.finish("phone didn't answer") }
    }
    private func after(_ s: Double, _ n: Int, _ f: @escaping () -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + s) { if n == self.attempt { f() } }
    }
    private func finish(_ why: String) {
        guard let d = done else { return }
        done = nil
        client.stopScan()
        if let peer { client.cancelPeripheralConnection(peer) }
        peer = nil
        listen()
        d(why)
    }

    func centralManagerDidUpdateState(_ c: CBCentralManager) { listen() }
    func centralManager(_ c: CBCentralManager, didDiscover p: CBPeripheral, advertisementData: [String: Any], rssi: NSNumber) {
        guard done != nil else {
            if held != nil { onWanted() }
            return
        }
        guard peer == nil else { return }
        peer = p
        p.delegate = self
        c.stopScan()
        c.connect(p)
    }
    func centralManager(_ c: CBCentralManager, didConnect p: CBPeripheral) { p.discoverServices([Self.phone]) }
    func centralManager(_ c: CBCentralManager, didFailToConnect p: CBPeripheral, error: Error?) { failed(p, "connect", error) }
    func centralManager(_ c: CBCentralManager, didDisconnectPeripheral p: CBPeripheral, error: Error?) { failed(p, "link closed", error) }
    func peripheral(_ p: CBPeripheral, didDiscoverServices error: Error?) {
        guard let s = p.services?.first(where: { $0.uuid == Self.phone }) else { return failed(p, "services", error) }
        p.discoverCharacteristics([Self.release], for: s)
    }
    func peripheral(_ p: CBPeripheral, didDiscoverCharacteristicsFor s: CBService, error: Error?) {
        guard let c = s.characteristics?.first(where: { $0.uuid == Self.release }) else { return failed(p, "characteristic", error) }
        p.writeValue(message, for: c, type: .withResponse)
    }
    func peripheral(_ p: CBPeripheral, didWriteValueFor c: CBCharacteristic, error: Error?) {
        guard p === peer else { return }
        finish(error.map { "phone refused: \($0.localizedDescription)" } ?? "phone let go")
    }
    private func failed(_ p: CBPeripheral, _ what: String, _ e: Error?) {
        if p === peer { finish("\(what): \(e?.localizedDescription ?? "none")") }
    }
}
