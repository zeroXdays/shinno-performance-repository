import Combine
@preconcurrency import CoreBluetooth
import Foundation

enum BluetoothState: Equatable {
    case waiting
    case poweredOn
    case poweredOff
    case unauthorized
    case unsupported
    case resetting

    var title: String {
        switch self {
        case .waiting: return "Waiting for Bluetooth"
        case .poweredOn: return "Bluetooth on"
        case .poweredOff: return "Bluetooth is off"
        case .unauthorized: return "Bluetooth access is off"
        case .unsupported: return "Bluetooth LE is not available"
        case .resetting: return "Bluetooth is restarting"
        }
    }

    var detail: String {
        switch self {
        case .waiting:
            return "Shinno Sync needs Bluetooth permission to find your lighting devices. Tap Allow when iOS asks."
        case .poweredOn:
            return "Shinno Sync scans for the lighting devices that ship with Shinno RGB kits."
        case .poweredOff:
            return "Turn Bluetooth on in iOS Settings to find and control your Shinno lighting devices."
        case .unauthorized:
            return "Allow Bluetooth for Shinno Sync in iOS Settings → Shinno Sync. The app uses it only to talk to your lighting devices."
        case .unsupported:
            return "This iPhone cannot use Bluetooth Low Energy, which Shinno Sync needs to control the kits."
        case .resetting:
            return "Bluetooth is restarting. Scanning will resume automatically."
        }
    }
}

final class BleHub: NSObject, ObservableObject {
    @Published var discovered: [CBPeripheral] = []
    @Published var scanning = false
    @Published var bluetoothReady = false
    @Published var bluetoothState: BluetoothState = .waiting
    @Published var status = "Waiting for Bluetooth"
    /// Local names from advertisements — `peripheral.name` is often nil until connect.
    @Published var advertisedNames: [UUID: String] = [:]
    /// Updated on every advertisement, but not published, so Scan can stay live without redrawing on each packet.
    private var lastSeen: [UUID: Date] = [:]

    private var central: CBCentralManager!
    private var writeChars: [UUID: CBCharacteristic] = [:]
    private var writableByUUID: [UUID: [CBUUID: CBCharacteristic]] = [:]
    private var notifyChars: [UUID: CBCharacteristic] = [:]
    private var handshook: Set<UUID> = []
    private var handshakePending: Set<UUID> = []
    private var peripherals: [UUID: CBPeripheral] = [:]
    private var connectWaiters: [UUID: CheckedContinuation<Void, Error>] = [:]
    private var lastWrite: [UUID: Date] = [:]
    private var shouldReconnect: Set<UUID> = []
    private var retryWork = Set<UUID>()
    private var lastConnectAttempt: [UUID: Date] = [:]
    private var connectStarted: [UUID: Date] = [:]
    private var autoReconnect = true
    /// Serial GATT writes — LEDDMX withResponse drops anything until didWrite returns.
    private var writeQueues: [UUID: [QueuedWrite]] = [:]
    private var writeInFlight: Set<UUID> = []
    private var writeWatchdogs: [UUID: DispatchWorkItem] = [:]
    private let restoreId = "com.shinnoperformance.lights.central"

    private struct QueuedWrite {
        let data: Data
        let characteristic: CBCharacteristic
        let type: CBCharacteristicWriteType
        let gap: TimeInterval
        /// Set on the LEDDMX status probe so we only coalesce after auth has gone out.
        var marksHandshakeComplete: Bool = false
    }

    var onReady: (() -> Void)?
    var onConnected: ((UUID) -> Void)?
    var onDisconnected: ((UUID) -> Void)?

    override init() {
        super.init()
        // Creating CBCentralManager is what triggers the iOS Bluetooth permission sheet.
        // Avoid restore-identifier on first launch — it can skip the prompt on some iOS builds.
        createCentral(withRestore: CBCentralManager.authorization == .allowedAlways)
    }

    private func createCentral(withRestore: Bool) {
        var options: [String: Any] = [
            CBCentralManagerOptionShowPowerAlertKey: true,
        ]
        if withRestore {
            options[CBCentralManagerOptionRestoreIdentifierKey] = restoreId
        }
        central = CBCentralManager(delegate: self, queue: .main, options: options)
        applyAuthorization()
    }

    /// Re-create the central manager so iOS shows the permission dialog if still notDetermined.
    func requestBluetoothAccess() {
        applyAuthorization()
        switch CBCentralManager.authorization {
        case .notDetermined:
            // Tear down and rebuild — first CBCentralManager init is what presents the system sheet.
            central = nil
            createCentral(withRestore: false)
            status = "Allow Bluetooth when iOS asks"
        case .denied, .restricted:
            bluetoothState = .unauthorized
            status = BluetoothState.unauthorized.detail
        case .allowedAlways:
            if central == nil {
                createCentral(withRestore: true)
            } else if central.state == .poweredOn {
                startScan()
            }
        @unknown default:
            createCentral(withRestore: false)
        }
    }

    private func applyAuthorization() {
        switch CBCentralManager.authorization {
        case .denied, .restricted:
            if bluetoothState != .unauthorized { bluetoothState = .unauthorized }
            if scanning { scanning = false }
            if bluetoothReady { bluetoothReady = false }
            if status != BluetoothState.unauthorized.detail {
                status = BluetoothState.unauthorized.detail
            }
        case .notDetermined:
            if bluetoothState != .waiting { bluetoothState = .waiting }
            if bluetoothReady { bluetoothReady = false }
            if status != "Allow Bluetooth when iOS asks" {
                status = "Allow Bluetooth when iOS asks"
            }
        case .allowedAlways:
            break
        @unknown default:
            break
        }
    }

    func displayName(for id: UUID) -> String {
        if let ad = advertisedNames[id], !ad.isEmpty { return ad }
        if let live = peripherals[id]?.name, !live.isEmpty { return live }
        if let found = discovered.first(where: { $0.identifier == id })?.name, !found.isEmpty {
            return found
        }
        return "Shinno lighting device"
    }

    func startScan() {
        applyAuthorization()
        guard CBCentralManager.authorization != .denied,
              CBCentralManager.authorization != .restricted
        else {
            return
        }
        if CBCentralManager.authorization == .notDetermined {
            requestBluetoothAccess()
            return
        }
        guard central.state == .poweredOn else {
            if status != bluetoothState.detail { status = bluetoothState.detail }
            return
        }
        if !scanning { scanning = true }
        // Keep an in-flight scan running. Restarting it drops advertisements and makes Scan hitch.
        if !central.isScanning {
            // Allow duplicates — first ads are often nameless; LED-DMX / BLEDDM
            // usually only put the local name on a later advertisement.
            central.scanForPeripherals(
                withServices: nil,
                options: [CBCentralManagerScanOptionAllowDuplicatesKey: true]
            )
        }
        refreshStatus()
    }

    /// Drop kits that have gone quiet so Scan keeps showing what is actually nearby.
    func pruneStaleDiscoveries(olderThan interval: TimeInterval = 8) {
        let cutoff = Date().addingTimeInterval(-interval)
        let stale = discovered.compactMap { peripheral -> UUID? in
            guard let seen = lastSeen[peripheral.identifier], seen < cutoff else { return nil }
            return peripheral.identifier
        }
        guard !stale.isEmpty else { return }
        for id in stale {
            lastSeen[id] = nil
        }
        discovered.removeAll { stale.contains($0.identifier) }
        refreshStatus()
    }

    func refreshStatus() {
        let next: String
        if bluetoothState != .poweredOn {
            next = bluetoothState.detail
        } else if discovered.isEmpty {
            next = "Scanning for nearby lighting kits…"
        } else {
            next = "Found \(discovered.count) nearby · keep kits powered"
        }
        if status != next { status = next }
    }

    func remember(_ ids: [UUID]) {
        shouldReconnect.formUnion(ids)
    }

    func setAutoReconnect(_ enabled: Bool) {
        autoReconnect = enabled
        if !enabled {
            let pending = shouldReconnect
            shouldReconnect.removeAll()
            for id in pending {
                guard connectWaiters[id] == nil,
                      let peripheral = peripherals[id],
                      peripheral.state == .connecting
                else { continue }
                connectStarted[id] = nil
                central.cancelPeripheralConnection(peripheral)
            }
        }
    }

    /// Saved kits are often missing from `retrievePeripherals` until Scan sees them again.
    func knownPeripheral(id: UUID) -> CBPeripheral? {
        if let live = peripherals[id] { return live }
        guard central.state == .poweredOn else { return nil }
        guard let retrieved = central.retrievePeripherals(withIdentifiers: [id]).first else { return nil }
        peripherals[id] = retrieved
        retrieved.delegate = self
        return retrieved
    }

    func restore(_ ids: [UUID]) {
        guard autoReconnect else { return }
        guard central.state == .poweredOn else {
            remember(ids)
            return
        }
        remember(ids)
        startScan()
        let retrieved = central.retrievePeripherals(withIdentifiers: ids)
        for peripheral in retrieved {
            peripherals[peripheral.identifier] = peripheral
            peripheral.delegate = self
            connectIfNeeded(peripheral)
        }
        for peripheral in peripherals.values where ids.contains(peripheral.identifier) {
            connectIfNeeded(peripheral)
        }
    }

    private func connectIfNeeded(_ peripheral: CBPeripheral) {
        guard autoReconnect, shouldReconnect.contains(peripheral.identifier) else { return }
        guard central.state == .poweredOn else { return }
        peripherals[peripheral.identifier] = peripheral
        peripheral.delegate = self
        switch peripheral.state {
        case .connected:
            connectStarted[peripheral.identifier] = nil
            // A restored link can already be connected with no write characteristic yet.
            // Discovering services is what marks the kit connected in the app.
            if writeChars[peripheral.identifier] == nil {
                peripheral.discoverServices(nil)
            } else {
                onConnected?(peripheral.identifier)
            }
            return
        case .connecting:
            let started = connectStarted[peripheral.identifier] ?? Date()
            connectStarted[peripheral.identifier] = started
            if Date().timeIntervalSince(started) > 8 {
                connectStarted[peripheral.identifier] = nil
                central.cancelPeripheralConnection(peripheral)
                scheduleRetry(peripheral)
            }
            return
        default:
            if let last = lastConnectAttempt[peripheral.identifier], Date().timeIntervalSince(last) < 3 {
                scheduleRetry(peripheral)
                return
            }
            lastConnectAttempt[peripheral.identifier] = Date()
            connectStarted[peripheral.identifier] = Date()
            central.connect(peripheral, options: nil)
        }
    }

    private func scheduleRetry(_ peripheral: CBPeripheral) {
        let id = peripheral.identifier
        guard shouldReconnect.contains(id) else { return }
        guard !retryWork.contains(id) else { return }
        retryWork.insert(id)
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak self] in
            guard let self else { return }
            self.retryWork.remove(id)
            guard self.shouldReconnect.contains(id) else { return }
            if let live = self.peripherals[id] {
                self.connectIfNeeded(live)
            } else {
                self.connectIfNeeded(peripheral)
            }
        }
    }

    func forget(_ id: UUID) {
        shouldReconnect.remove(id)
        connectStarted[id] = nil
        lastConnectAttempt[id] = nil
        if let peripheral = peripherals[id] {
            central.cancelPeripheralConnection(peripheral)
        }
        writeChars[id] = nil
        writableByUUID[id] = nil
        notifyChars[id] = nil
        handshook.remove(id)
        handshakePending.remove(id)
        writeQueues[id] = nil
        writeInFlight.remove(id)
        writeWatchdogs[id]?.cancel()
        writeWatchdogs[id] = nil
        advertisedNames[id] = nil
        lastSeen[id] = nil
        discovered.removeAll { $0.identifier == id }
    }

    func disconnect(_ id: UUID) {
        shouldReconnect.remove(id)
        connectStarted[id] = nil
        if let peripheral = peripherals[id] {
            central.cancelPeripheralConnection(peripheral)
        }
    }

    func connect(_ peripheral: CBPeripheral) async throws {
        peripherals[peripheral.identifier] = peripheral
        peripheral.delegate = self
        if autoReconnect {
            shouldReconnect.insert(peripheral.identifier)
        }
        if peripheral.state == .connected, writeChars[peripheral.identifier] != nil {
            onConnected?(peripheral.identifier)
            return
        }
        let peripheralId = peripheral.identifier
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            connectWaiters[peripheralId] = continuation
            if peripheral.state == .connected {
                peripheral.discoverServices(nil)
            } else {
                central.connect(peripheral, options: nil)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 10) { [weak self] in
                guard let hub = self else { return }
                guard let waiter = hub.connectWaiters.removeValue(forKey: peripheralId) else { return }
                waiter.resume(throwing: BleError.timeout)
            }
        }
    }

    func peripheral(id: UUID) -> CBPeripheral? {
        peripherals[id]
    }

    func writableUUIDs(for id: UUID) -> [CBUUID] {
        guard let map = writableByUUID[id] else { return [] }
        return Array(map.keys)
    }

    func write(_ peripheral: CBPeripheral, frames: [Data], prefer preferUUID: CBUUID? = nil) {
        let map = writableByUUID[peripheral.identifier] ?? [:]
        let characteristic =
            (preferUUID.flatMap { map[$0] })
            ?? writeChars[peripheral.identifier]
            ?? map[ElkProtocol.fff3]
            ?? map[ElkProtocol.ffe1]
            ?? map.values.first
        guard let characteristic else { return }

        let name = displayName(for: peripheral.identifier)
        let isLeddmx = ElkProtocol.isLeddmxName(name) || characteristic.uuid == ElkProtocol.ffe1
        // LEDDMX: prefer write-without-response when the char offers it (led-hue-cycle /
        // LED LAMP path). withResponse is fine as a fallback and is still serialized.
        let writeType: CBCharacteristicWriteType = {
            if characteristic.properties.contains(.writeWithoutResponse) {
                return .withoutResponse
            }
            return .withResponse
        }()

        ensureLeddmxReady(peripheral)

        let id = peripheral.identifier
        let gap = isLeddmx ? 0.07 : 0.035
        // Latest user command wins — colour-wheel spam must not pile up behind stale frames.
        // Keep an in-flight handshake prefix if auth has not finished yet.
        if isLeddmx, handshook.contains(id) {
            writeQueues[id] = []
        } else if !isLeddmx {
            // Non-DMX: still coalesce pending so rapid UI updates stay current.
            if !writeInFlight.contains(id) {
                writeQueues[id] = []
            }
        }

        var queue = writeQueues[id] ?? []
        for frame in frames {
            queue.append(QueuedWrite(data: frame, characteristic: characteristic, type: writeType, gap: gap))
        }
        writeQueues[id] = queue
        lastWrite[id] = Date()
        drainWriteQueue(id)
    }

    /// LEDDMX ignores commands until the 2A handshake (+ notify) lands after connect.
    private func ensureLeddmxReady(_ peripheral: CBPeripheral) {
        let id = peripheral.identifier
        guard ElkProtocol.isLeddmxName(displayName(for: id)) else { return }
        guard !handshook.contains(id), !handshakePending.contains(id) else { return }
        guard let characteristic = writeChars[id] ?? writableByUUID[id]?[ElkProtocol.ffe1] else { return }

        handshakePending.insert(id)
        let notify = notifyChars[id] ?? characteristic
        if notify.properties.contains(.notify) || notify.properties.contains(.indicate) {
            peripheral.setNotifyValue(true, for: notify)
        }

        let writeType: CBCharacteristicWriteType =
            characteristic.properties.contains(.writeWithoutResponse) ? .withoutResponse : .withResponse

        // Match LED+LAMP: wait ~300ms after GATT is up, then auth + status via the serial queue.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self, weak peripheral] in
            guard let self, let peripheral else { return }
            var queue = self.writeQueues[id] ?? []
            let gap = 0.1
            queue.insert(
                contentsOf: [
                    QueuedWrite(
                        data: ElkProtocol.leddmxHandshake(),
                        characteristic: characteristic,
                        type: writeType,
                        gap: gap
                    ),
                    QueuedWrite(
                        data: ElkProtocol.leddmxStatusQuery,
                        characteristic: characteristic,
                        type: writeType,
                        gap: gap,
                        marksHandshakeComplete: true
                    ),
                ],
                at: 0
            )
            self.writeQueues[id] = queue
            self.handshakePending.remove(id)
            self.drainWriteQueue(id)
        }
    }

    private func drainWriteQueue(_ id: UUID) {
        guard !writeInFlight.contains(id) else { return }
        guard var queue = writeQueues[id], !queue.isEmpty else { return }
        guard let peripheral = peripherals[id] ?? discovered.first(where: { $0.identifier == id }) else {
            writeQueues[id] = nil
            return
        }
        let next = queue.removeFirst()
        writeQueues[id] = queue
        writeInFlight.insert(id)

        if next.type == .withoutResponse, !peripheral.canSendWriteWithoutResponse {
            writeQueues[id] = [next] + (writeQueues[id] ?? [])
            writeInFlight.remove(id)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
                self?.drainWriteQueue(id)
            }
            return
        }

        peripheral.writeValue(next.data, for: next.characteristic, type: next.type)
        if next.marksHandshakeComplete {
            handshook.insert(id)
        }

        if next.type == .withoutResponse {
            // No callback — pace ourselves, then continue.
            writeWatchdogs[id]?.cancel()
            let work = DispatchWorkItem { [weak self] in
                guard let self else { return }
                self.writeInFlight.remove(id)
                self.writeWatchdogs[id] = nil
                self.drainWriteQueue(id)
            }
            writeWatchdogs[id] = work
            DispatchQueue.main.asyncAfter(deadline: .now() + next.gap, execute: work)
        } else {
            // withResponse: wait for didWriteValueFor (or timeout so one stall cannot freeze the kit).
            writeWatchdogs[id]?.cancel()
            let work = DispatchWorkItem { [weak self] in
                guard let self else { return }
                guard self.writeInFlight.contains(id) else { return }
                self.writeInFlight.remove(id)
                self.writeWatchdogs[id] = nil
                self.drainWriteQueue(id)
            }
            writeWatchdogs[id] = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: work)
        }
    }

    private func completeWrite(_ id: UUID) {
        writeWatchdogs[id]?.cancel()
        writeWatchdogs[id] = nil
        guard writeInFlight.contains(id) else {
            drainWriteQueue(id)
            return
        }
        writeInFlight.remove(id)
        let gap = writeQueues[id]?.first?.gap ?? 0.05
        DispatchQueue.main.asyncAfter(deadline: .now() + gap) { [weak self] in
            self?.drainWriteQueue(id)
        }
    }
}

enum BleError: LocalizedError {
    case timeout
    case noCharacteristic

    var errorDescription: String? {
        switch self {
        case .timeout: return "The device did not accept the connection. Keep it powered and close, then try Add again."
        case .noCharacteristic: return "No writable LED characteristic was found on this device."
        }
    }
}

extension BleHub: CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        applyAuthorization()
        bluetoothReady = central.state == .poweredOn
        switch central.state {
        case .poweredOn:
            bluetoothState = .poweredOn
            onReady?()
            startScan()
        case .poweredOff:
            scanning = false
            bluetoothState = .poweredOff
            status = BluetoothState.poweredOff.detail
        case .unauthorized:
            scanning = false
            bluetoothState = .unauthorized
            status = BluetoothState.unauthorized.detail
        case .unsupported:
            scanning = false
            bluetoothState = .unsupported
            status = BluetoothState.unsupported.detail
        case .resetting:
            scanning = false
            bluetoothState = .resetting
            status = BluetoothState.resetting.detail
        default:
            if CBCentralManager.authorization == .notDetermined {
                bluetoothState = .waiting
                status = "Allow Bluetooth when iOS asks"
            } else {
                scanning = false
                bluetoothState = .waiting
                status = BluetoothState.waiting.detail
            }
        }
    }

    func centralManager(_ central: CBCentralManager, willRestoreState dict: [String: Any]) {
        let restored = dict[CBCentralManagerRestoredStatePeripheralsKey] as? [CBPeripheral] ?? []
        for peripheral in restored {
            peripherals[peripheral.identifier] = peripheral
            peripheral.delegate = self
            connectIfNeeded(peripheral)
        }
        startScan()
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral, advertisementData: [String: Any], rssi RSSI: NSNumber) {
        peripherals[peripheral.identifier] = peripheral
        peripheral.delegate = self

        lastSeen[peripheral.identifier] = Date()
        let localName = advertisementData[CBAdvertisementDataLocalNameKey] as? String
        let name = localName ?? peripheral.name
        if let name, !name.isEmpty, advertisedNames[peripheral.identifier] != name {
            advertisedNames[peripheral.identifier] = name
        }
        let resolved = advertisedNames[peripheral.identifier] ?? name
        // Nameless or generic LED hits stay hidden until the advertisement names a kit we can drive.
        let matchesName = ElkProtocol.looksLikeController(resolved)
        guard matchesName else {
            if shouldReconnect.contains(peripheral.identifier) {
                connectIfNeeded(peripheral)
            }
            return
        }
        let already = discovered.contains(where: { $0.identifier == peripheral.identifier })
        if !already {
            discovered.append(peripheral)
            refreshStatus()
        }
        if shouldReconnect.contains(peripheral.identifier) {
            connectIfNeeded(peripheral)
        }
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        connectStarted[peripheral.identifier] = nil
        let name = displayName(for: peripheral.identifier)
        status = "Connected \(name)"
        peripheral.discoverServices(nil)
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        connectStarted[peripheral.identifier] = nil
        lastConnectAttempt[peripheral.identifier] = nil
        connectWaiters.removeValue(forKey: peripheral.identifier)?.resume(throwing: error ?? BleError.timeout)
        scheduleRetry(peripheral)
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        writeChars[peripheral.identifier] = nil
        writableByUUID[peripheral.identifier] = nil
        notifyChars[peripheral.identifier] = nil
        handshook.remove(peripheral.identifier)
        handshakePending.remove(peripheral.identifier)
        writeQueues[peripheral.identifier] = nil
        writeInFlight.remove(peripheral.identifier)
        writeWatchdogs[peripheral.identifier]?.cancel()
        writeWatchdogs[peripheral.identifier] = nil
        onDisconnected?(peripheral.identifier)
        connectStarted[peripheral.identifier] = nil
        lastConnectAttempt[peripheral.identifier] = nil
        if shouldReconnect.contains(peripheral.identifier) {
            let name = displayName(for: peripheral.identifier)
            status = "Reconnecting \(name)"
            connectIfNeeded(peripheral)
            scheduleRetry(peripheral)
        }
    }
}

extension BleHub: CBPeripheralDelegate {
    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        peripheral.services?.forEach { peripheral.discoverCharacteristics(nil, for: $0) }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        // Wait until every service has reported characteristics, then pick the
        // write char that matches the kit dialect (LED-DMX → FFE1, BLEDDM → FFF3).
        guard peripheral.services?.allSatisfy({ $0.characteristics != nil }) == true else { return }

        var map: [CBUUID: CBCharacteristic] = [:]
        for service in peripheral.services ?? [] {
            for characteristic in service.characteristics ?? [] {
                let writable = characteristic.properties.contains(.writeWithoutResponse)
                    || characteristic.properties.contains(.write)
                guard writable else { continue }
                map[characteristic.uuid] = characteristic
            }
        }
        writableByUUID[peripheral.identifier] = map

        // Prefer FFE1 for notify when present (LEDDMX / LEDBLE).
        for service in peripheral.services ?? [] {
            if let ffe1 = service.characteristics?.first(where: { $0.uuid == ElkProtocol.ffe1 }) {
                notifyChars[peripheral.identifier] = ffe1
            }
        }

        let name = displayName(for: peripheral.identifier)
        let model = ElkProtocol.resolve(name: name, writable: Array(map.keys))
        let preferred = [model.writeUUID, ElkProtocol.fff3, ElkProtocol.ffe1]
        let match = preferred.compactMap { map[$0] }.first
            ?? map.values.first

        if let match {
            writeChars[peripheral.identifier] = match
            if ElkProtocol.isLeddmxName(name) {
                ensureLeddmxReady(peripheral)
            }
            onConnected?(peripheral.identifier)
            connectWaiters.removeValue(forKey: peripheral.identifier)?.resume()
        } else if connectWaiters[peripheral.identifier] != nil {
            connectWaiters.removeValue(forKey: peripheral.identifier)?.resume(throwing: BleError.noCharacteristic)
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic, error: Error?) {
        _ = characteristic
        _ = error
        completeWrite(peripheral.identifier)
    }

    func peripheralIsReady(toSendWriteWithoutResponse peripheral: CBPeripheral) {
        if !writeInFlight.contains(peripheral.identifier) {
            drainWriteQueue(peripheral.identifier)
        }
    }
}
