import CoreBluetooth
import Foundation

final class PhonePairing: NSObject, CBCentralManagerDelegate, CBPeripheralDelegate {
    private static let service = CBUUID(string: "4B247242-EA34-4028-AE73-3B6B10C27ABB")
    private static let exchange = CBUUID(string: "46EC7C13-66D3-49A9-ACBD-02DE3214D60C")

    struct Phone: Equatable {
        let id: UUID
        let name: String
    }

    private struct Candidate {
        let phone: Phone
        let peripheral: CBPeripheral
        let seen: ContinuousClock.Instant
    }

    private let clock = ContinuousClock()
    private var central: CBCentralManager?
    private var candidates: [UUID: Candidate] = [:]
    private var connection: Candidate?
    private var pendingID: UUID?
    private var timer: Timer?
    private var attemptDeadline: ContinuousClock.Instant?
    private var message = "Tap Pair with Mac in Unsleep on your phone."

    var onUpdate: (([Phone], String, Bool) -> Void)?
    var onPair: ((UUID, String) -> Void)?

    func start() {
        guard central == nil else { return }
        central = CBCentralManager(delegate: self, queue: .main)
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.prune() }
        self.timer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        endAttempt()
        central?.stopScan()
        central?.delegate = nil
        central = nil
        candidates.removeAll()
    }

    func pair(_ id: UUID) {
        guard connection == nil, let central, let candidate = candidates[id] else { return }
        connection = candidate
        attemptDeadline = clock.now.advanced(by: .seconds(45))
        candidate.peripheral.delegate = self
        message = "Pairing with \(candidate.phone.name)… Confirm any Bluetooth prompts."
        publish()
        central.connect(candidate.peripheral)
    }

    private func endAttempt() {
        if let peripheral = connection?.peripheral {
            peripheral.delegate = nil
            central?.cancelPeripheralConnection(peripheral)
        }
        connection = nil
        pendingID = nil
        attemptDeadline = nil
    }

    private func fail(_ reason: String) {
        endAttempt()
        message = reason
        publish()
    }

    private func prune() {
        if let deadline = attemptDeadline, deadline <= clock.now {
            fail("Pairing timed out. Reopen pairing on the phone and try again.")
        }
        let oldest = clock.now.advanced(by: .seconds(-10))
        let priorCount = candidates.count
        candidates = candidates.filter { $0.value.seen >= oldest }
        if candidates.count != priorCount { publish() }
    }

    private func publish() {
        let phones = candidates.values.map(\.phone).sorted {
            ($0.name, $0.id.uuidString) < ($1.name, $1.id.uuidString)
        }
        onUpdate?(phones, message, connection != nil)
    }

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        guard central === self.central else { return }
        if central.state == .poweredOn {
            message = "Tap Pair with Mac in Unsleep on your phone."
            central.scanForPeripherals(withServices: [Self.service], options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])
        } else {
            endAttempt()
            candidates.removeAll()
            switch central.state {
            case .unauthorized: message = "Allow Unsleep in System Settings → Privacy & Security → Bluetooth."
            case .poweredOff: message = "Turn on Bluetooth to find your phone."
            case .unsupported: message = "Bluetooth LE is unavailable."
            default: message = "Starting Bluetooth…"
            }
        }
        publish()
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral, advertisementData: [String: Any], rssi: NSNumber) {
        guard central === self.central else { return }
        let previous = candidates[peripheral.identifier]?.phone
        let advertised = advertisementData[CBAdvertisementDataLocalNameKey] as? String
        let name = advertised ?? previous?.name ?? peripheral.name ?? "Android phone"
        let phone = Phone(id: peripheral.identifier, name: String(name.prefix(40)))
        candidates[phone.id] = Candidate(phone: phone, peripheral: peripheral, seen: clock.now)
        if previous != phone { publish() }
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        guard connection?.peripheral === peripheral else { return }
        peripheral.discoverServices([Self.service])
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        if connection?.peripheral === peripheral { fail("Couldn’t connect. Keep pairing open on the phone and try again.") }
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        if connection?.peripheral === peripheral { fail("The phone disconnected before pairing finished.") }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard connection?.peripheral === peripheral else { return }
        guard error == nil, let service = peripheral.services?.first(where: { $0.uuid == Self.service }) else {
            fail("The phone’s pairing service is unavailable.")
            return
        }
        peripheral.discoverCharacteristics([Self.exchange], for: service)
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard connection?.peripheral === peripheral else { return }
        guard error == nil, let exchange = service.characteristics?.first(where: { $0.uuid == Self.exchange }) else {
            fail("The phone’s pairing service is unavailable.")
            return
        }
        peripheral.readValue(for: exchange)
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard connection?.peripheral === peripheral, characteristic.uuid == Self.exchange else { return }
        guard error == nil, let value = characteristic.value, value.count == 16 else {
            fail("Couldn’t verify the phone. Accept Bluetooth pairing on both devices and try again.")
            return
        }
        let bytes = Array(value)
        pendingID = UUID(uuid: (bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
            bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]))
        peripheral.writeValue(value, for: characteristic, type: .withResponse)
    }

    func peripheral(_ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic, error: Error?) {
        guard let connection, connection.peripheral === peripheral, characteristic.uuid == Self.exchange else { return }
        guard error == nil, let id = pendingID else {
            fail("The phone couldn’t finish pairing. Try again.")
            return
        }
        endAttempt()
        candidates.removeValue(forKey: connection.phone.id)
        message = "Paired with \(connection.phone.name)."
        publish()
        onPair?(id, connection.phone.name)
    }
}
