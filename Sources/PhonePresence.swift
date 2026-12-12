import CoreBluetooth
import Foundation

final class PhonePresence: NSObject, CBCentralManagerDelegate {
    enum Status: String {
        case off = "Sleep controls are off"
        case starting = "Starting Bluetooth…"
        case unavailable = "Bluetooth unavailable"
        case poweredOff = "Bluetooth is off"
        case unauthorized = "Bluetooth access is denied"
        case away = "Waiting for phone"
        case nearby = "Phone nearby"
    }

    static let gracePeriod = Duration.seconds(300)
    private let clock = ContinuousClock()
    private var central: CBCentralManager?
    private var service: CBUUID?
    private var deadline: ContinuousClock.Instant?
    private var expiryTimer: Timer?
    private var suspended = false

    private(set) var status: Status = .off {
        didSet {
            if status != oldValue { onChange?() }
        }
    }
    var onChange: (() -> Void)?

    func watch(_ id: UUID?) {
        let next = id.map { CBUUID(string: $0.uuidString) }
        guard service != next else { return }
        if central?.isScanning == true { central?.stopScan() }
        central?.delegate = nil
        central = nil
        service = next
        updateScan()
    }

    func suspend() {
        suspended = true
        updateScan()
    }

    func resume() {
        suspended = false
        updateScan()
    }

    private func updateScan() {
        if central?.isScanning == true { central?.stopScan() }
        expiryTimer?.invalidate()
        expiryTimer = nil
        deadline = nil

        guard let service, !suspended else {
            status = .off
            return
        }
        guard let central else {
            status = .starting
            self.central = CBCentralManager(delegate: self, queue: .main)
            return
        }

        switch central.state {
        case .poweredOn:
            central.scanForPeripherals(
                withServices: [service],
                options: [CBCentralManagerScanOptionAllowDuplicatesKey: true]
            )
            status = .away
        case .poweredOff: status = .poweredOff
        case .unauthorized: status = .unauthorized
        case .unsupported: status = .unavailable
        default: status = .starting
        }
    }

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        guard central === self.central else { return }
        updateScan()
    }

    func centralManager(
        _ central: CBCentralManager,
        didDiscover peripheral: CBPeripheral,
        advertisementData: [String: Any],
        rssi: NSNumber
    ) {
        // Core Bluetooth applies the service filter before delivering the callback.
        // The service UUID field can still be absent from the advertisement data.
        guard central === self.central, central.isScanning else { return }

        deadline = clock.now.advanced(by: Self.gracePeriod)
        if expiryTimer == nil { scheduleExpiry(after: Self.gracePeriod / .seconds(1)) }
        status = .nearby
    }

    private func scheduleExpiry(after delay: TimeInterval) {
        let timer = Timer(timeInterval: delay, repeats: false) { [weak self] _ in
            self?.checkExpiry()
        }
        expiryTimer = timer
        RunLoop.main.add(timer, forMode: .common)
        RunLoop.main.add(timer, forMode: .modalPanel)
    }

    private func checkExpiry() {
        guard let deadline else { return }
        let remaining = clock.now.duration(to: deadline) / .seconds(1)
        if remaining > 0 {
            scheduleExpiry(after: remaining)
            return
        }
        self.deadline = nil
        expiryTimer = nil
        status = .away
    }
}
