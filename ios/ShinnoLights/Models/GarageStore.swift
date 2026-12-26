import Combine
import CoreBluetooth
import Foundation
import SwiftUI

enum ZoneKind: String, CaseIterable, Identifiable, Codable {
    case emblem, mirrors, bumper, grille, custom
    var id: String { rawValue }
    var title: String {
        switch self {
        case .emblem: return "Emblem"
        case .mirrors: return "Mirrors"
        case .bumper: return "Bumper"
        case .grille: return "Grille"
        case .custom: return "Other"
        }
    }

    /// Zones shown in pickers for a car. Grille is parked until we have a badge kit to test.
    static func assignable(for car: CarKind) -> [ZoneKind] {
        car.kitZones + [.custom]
    }

    /// Fallback when car is unknown — prefer assignable(for:).
    static var assignable: [ZoneKind] {
        assignable(for: .q50)
    }
}

enum CarKind: String, CaseIterable, Identifiable, Codable {
    case q50, g37, q60, q70
    var id: String { rawValue }
    var title: String {
        switch self {
        case .q50: return "Q50"
        case .g37: return "G37"
        case .q60: return "Q60"
        case .q70: return "Q70"
        }
    }
    var enabled: Bool { self == .q50 || self == .g37 }
    var pickerLabel: String { enabled ? title : "\(title) — soon" }

    /// Kit zones offered for this car. G37 is emblem-only until mirrors/bumper kits land.
    var kitZones: [ZoneKind] {
        switch self {
        case .g37:
            return [.emblem]
        case .q50, .q60, .q70:
            return [.emblem, .mirrors, .bumper]
        }
    }

    /// Multi-zone Paths UI — hidden on G37 until mirrors/bumper kits are supported.
    var supportsZonePaths: Bool {
        switch self {
        case .q50: return true
        case .g37, .q60, .q70: return false
        }
    }
}

enum KitSide: String, Codable, CaseIterable, Identifiable {
    case center, left, right, both
    var id: String { rawValue }
    var title: String {
        switch self {
        case .center: return "Center"
        case .left: return "Left"
        case .right: return "Right"
        case .both: return "Both sides"
        }
    }

    static func `default`(for zone: ZoneKind) -> KitSide {
        zone == .mirrors || zone == .bumper ? .both : .center
    }
}

enum ControlTarget: Equatable, Hashable {
    case all
    case zone(ZoneKind)
    case side(ZoneKind, KitSide)

    var title: String {
        switch self {
        case .all: return "All lights"
        case .zone(let zone): return zone.title
        case .side(let zone, let side): return "\(zone.title) · \(side.title)"
        }
    }

    var zone: ZoneKind? {
        switch self {
        case .all: return nil
        case .zone(let zone), .side(let zone, _): return zone
        }
    }
}

enum SpeedLever: String, Codable, CaseIterable, Identifiable {
    case brightness, color, animations, queues, pathSpeed
    var id: String { rawValue }
    var title: String {
        switch self {
        case .brightness: return "Brightness"
        case .color: return "Color"
        case .animations: return "Animations"
        case .queues: return "Queues"
        case .pathSpeed: return "Path speed"
        }
    }
}

struct SpeedQueueStep: Codable, Equatable, Identifiable {
    var id: String
    var title: String
    var effectName: String?
    var pathId: String?
    var seconds: Int
}

struct SpeedBand: Codable, Equatable, Identifiable {
    var id: String
    var name: String
    var minMph: Double
    var maxMph: Double?
    var color: RGB
    var colorName: String
    var brightness: Int
    var pathSpeed: Int
    var effectSpeed: Int
    var queue: [SpeedQueueStep]

    enum CodingKeys: String, CodingKey {
        case id, name, minMph, maxMph, color, colorName, brightness, pathSpeed, effectSpeed, queue
    }

    init(
        id: String,
        name: String,
        minMph: Double,
        maxMph: Double?,
        color: RGB,
        colorName: String,
        brightness: Int,
        pathSpeed: Int,
        effectSpeed: Int = 50,
        queue: [SpeedQueueStep]
    ) {
        self.id = id
        self.name = name
        self.minMph = minMph
        self.maxMph = maxMph
        self.color = color
        self.colorName = colorName
        self.brightness = brightness
        self.pathSpeed = pathSpeed
        self.effectSpeed = effectSpeed
        self.queue = queue
    }

    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        id = try box.decode(String.self, forKey: .id)
        name = try box.decode(String.self, forKey: .name)
        minMph = try box.decode(Double.self, forKey: .minMph)
        maxMph = try box.decodeIfPresent(Double.self, forKey: .maxMph)
        color = try box.decode(RGB.self, forKey: .color)
        colorName = try box.decode(String.self, forKey: .colorName)
        brightness = try box.decode(Int.self, forKey: .brightness)
        pathSpeed = try box.decode(Int.self, forKey: .pathSpeed)
        effectSpeed = try box.decodeIfPresent(Int.self, forKey: .effectSpeed) ?? 50
        queue = try box.decode([SpeedQueueStep].self, forKey: .queue)
    }

    func encode(to encoder: Encoder) throws {
        var box = encoder.container(keyedBy: CodingKeys.self)
        try box.encode(id, forKey: .id)
        try box.encode(name, forKey: .name)
        try box.encode(minMph, forKey: .minMph)
        try box.encodeIfPresent(maxMph, forKey: .maxMph)
        try box.encode(color, forKey: .color)
        try box.encode(colorName, forKey: .colorName)
        try box.encode(brightness, forKey: .brightness)
        try box.encode(pathSpeed, forKey: .pathSpeed)
        try box.encode(effectSpeed, forKey: .effectSpeed)
        try box.encode(queue, forKey: .queue)
    }

    var rangeLabel: String {
        if let maxMph {
            return "\(Int(minMph))–\(Int(maxMph)) mph"
        }
        return "\(Int(minMph))+ mph"
    }

    var modeLabel: String {
        if queue.count > 1 { return "Queue" }
        if let only = queue.first { return only.title }
        return "Solid"
    }

    func playbackLabel(config: SpeedDriveConfig) -> String {
        if queue.isEmpty || !config.playsAnimations {
            return "Solid color"
        }
        if config.loopsQueues, queue.count > 1 {
            return "Loop \(queue.count) steps"
        }
        return "Hold \(queue.first?.title ?? "animation")"
    }
}

struct SpeedDriveConfig: Codable, Equatable {
    var levers: [SpeedLever]
    var bands: [SpeedBand]
    var finishStepFirst: Bool

    func allows(_ lever: SpeedLever) -> Bool { levers.contains(lever) }

    /// Animations is the parent switch. Queues only loops when Animations is also on.
    var playsAnimations: Bool { allows(.animations) }
    var loopsQueues: Bool { allows(.animations) && allows(.queues) }

    mutating func setLever(_ lever: SpeedLever, on: Bool) {
        if on {
            if !levers.contains(lever) { levers.append(lever) }
            if lever == .queues, !levers.contains(.animations) {
                levers.append(.animations)
            }
        } else {
            levers.removeAll { $0 == lever }
            if lever == .animations {
                levers.removeAll { $0 == .queues }
            }
        }
    }

    /// Keep neighboring bands sharing one edge so a speed always lands in exactly one band.
    /// A single example band can use any from and until the owner types.
    mutating func normalizeBandRanges() {
        guard !bands.isEmpty else { return }
        if bands.count == 1 {
            bands[0].minMph = max(0, bands[0].minMph)
            if let maxMph = bands[0].maxMph {
                bands[0].maxMph = max(bands[0].minMph + 1, maxMph)
            }
            return
        }
        bands[0].minMph = max(0, bands[0].minMph)
        for index in bands.indices {
            bands[index].minMph = max(0, bands[index].minMph)
            if index > 0 {
                bands[index].minMph = bands[index - 1].maxMph ?? bands[index].minMph
            }
            if index == bands.count - 1 {
                bands[index].maxMph = nil
            } else {
                let floor = bands[index].minMph + 1
                let ceiling = bands[index].maxMph ?? floor
                bands[index].maxMph = max(floor, ceiling)
            }
        }
    }

    /// Replace the old automatic Parked / City / Highway set with the one editable example.
    mutating func replaceAutomaticBandsIfNeeded() {
        let automatic = Set(["parked", "city", "highway"])
        guard bands.count == 3, Set(bands.map(\.id)) == automatic else { return }
        bands = SpeedDriveConfig.standard.bands
    }

    static let standard = SpeedDriveConfig(
        levers: [.brightness, .color, .animations, .queues],
        bands: [
            SpeedBand(
                id: "example",
                name: "Example",
                minMph: 0,
                maxMph: nil,
                color: RGB(r: 196, g: 18, b: 32),
                colorName: "Red",
                brightness: 50,
                pathSpeed: 50,
                effectSpeed: 50,
                queue: []
            ),
        ],
        finishStepFirst: false
    )

    func band(forMph mph: Double) -> SpeedBand {
        bands.first { band in
            guard mph >= band.minMph else { return false }
            guard let maxMph = band.maxMph else { return true }
            return mph < maxMph
        } ?? bands.last ?? SpeedDriveConfig.standard.bands[0]
    }

    mutating func addBand() {
        if bands.isEmpty {
            bands = SpeedDriveConfig.standard.bands
        }
        normalizeBandRanges()
        guard let previous = bands.last else { return }
        let start = previous.minMph + 10
        bands[bands.count - 1].maxMph = start
        bands.append(
            SpeedBand(
                id: UUID().uuidString,
                name: "Speed \(bands.count + 1)",
                minMph: start,
                maxMph: nil,
                color: previous.color,
                colorName: previous.colorName,
                brightness: previous.brightness,
                pathSpeed: previous.pathSpeed,
                effectSpeed: previous.effectSpeed,
                queue: []
            )
        )
        normalizeBandRanges()
    }

    mutating func removeBand(id: String) {
        guard bands.count > 1, let index = bands.firstIndex(where: { $0.id == id }) else { return }
        bands.remove(at: index)
        normalizeBandRanges()
    }

    /// Stay in the current band until speed is clearly past its edge, so GPS jitter does not flap the lights.
    func band(forMph mph: Double, holding currentId: String, slack: Double = 1.5) -> SpeedBand {
        let next = band(forMph: mph)
        guard let current = bands.first(where: { $0.id == currentId }), next.id != current.id else {
            return next
        }
        let above = current.maxMph.map { mph >= $0 + slack } ?? false
        let below = mph < current.minMph - slack
        return (above || below) ? next : current
    }
}

struct AppSettings: Codable, Equatable {
    var speedDrive: Bool = false
    /// Kept for decode compatibility — auto-add of new devices is removed; Scan → Add only.
    var autoAdd = false
    var autoConnect = true
    var rememberDevices = true
    var car: CarKind = .q50
    var speedDriveConfig: SpeedDriveConfig = .standard
    var daySchedule: DaySchedule = .standard
    /// False only on a fresh install, before the car and kit questions are answered.
    var setupComplete = false
    var kitPlan = KitPlan()

    enum CodingKeys: String, CodingKey {
        case speedDrive, autoAdd, autoConnect, rememberDevices, car, speedDriveConfig, daySchedule, setupComplete, kitPlan
    }

    init() {}

    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        speedDrive = try box.decodeIfPresent(Bool.self, forKey: .speedDrive) ?? false
        autoAdd = try box.decodeIfPresent(Bool.self, forKey: .autoAdd) ?? false
        autoConnect = try box.decodeIfPresent(Bool.self, forKey: .autoConnect) ?? true
        rememberDevices = try box.decodeIfPresent(Bool.self, forKey: .rememberDevices) ?? true
        car = try box.decodeIfPresent(CarKind.self, forKey: .car) ?? .q50
        speedDriveConfig = try box.decodeIfPresent(SpeedDriveConfig.self, forKey: .speedDriveConfig) ?? .standard
        daySchedule = try box.decodeIfPresent(DaySchedule.self, forKey: .daySchedule) ?? .standard
        // Older installs already chose a car in Garage. Only a missing settings file is a first install.
        setupComplete = try box.decodeIfPresent(Bool.self, forKey: .setupComplete) ?? true
        kitPlan = try box.decodeIfPresent(KitPlan.self, forKey: .kitPlan) ?? KitPlan()
    }

    func encode(to encoder: Encoder) throws {
        var box = encoder.container(keyedBy: CodingKeys.self)
        try box.encode(speedDrive, forKey: .speedDrive)
        try box.encode(autoAdd, forKey: .autoAdd)
        try box.encode(autoConnect, forKey: .autoConnect)
        try box.encode(rememberDevices, forKey: .rememberDevices)
        try box.encode(car, forKey: .car)
        try box.encode(speedDriveConfig, forKey: .speedDriveConfig)
        try box.encode(daySchedule, forKey: .daySchedule)
        try box.encode(setupComplete, forKey: .setupComplete)
        try box.encode(kitPlan, forKey: .kitPlan)
    }
}

struct KitPlan: Codable, Equatable {
    var zones: [ZoneKind] = []
    /// Zones the owner said have a separate Left and Right kit.
    var splitZones: [ZoneKind] = []

    func expectedCount(for zone: ZoneKind) -> Int {
        guard zones.contains(zone) else { return 0 }
        return splitZones.contains(zone) ? 2 : 1
    }

    var expectedKitCount: Int {
        zones.reduce(0) { $0 + expectedCount(for: $1) }
    }

    func scanHint(for car: CarKind) -> String {
        if car == .g37 {
            return "Power the G37 emblem."
        }
        if zones.isEmpty {
            return "Power the Q50 kits."
        }
        return "Power \(zones.map(\.title).joined(separator: ", "))."
    }
}

struct DayPeriod: Codable, Equatable, Identifiable {
    var id: String
    var name: String
    /// Minutes after midnight when this look starts.
    var startMinute: Int
    var power: Bool
    var brightness: Int
    var color: RGB
    var colorName: String
    /// Nil keeps a solid color. A name runs that animation.
    var effectName: String?
    var effectSpeed: Int

    var startLabel: String {
        String(format: "%d:%02d", startMinute / 60, startMinute % 60)
    }
}

struct DaySchedule: Codable, Equatable {
    var enabled: Bool
    var periods: [DayPeriod]

    static let standard = DaySchedule(
        enabled: false,
        periods: [
            DayPeriod(id: "example", name: "Example", startMinute: 8 * 60, power: true, brightness: 60, color: RGB(r: 196, g: 18, b: 32), colorName: "Red", effectName: nil, effectSpeed: 50),
        ]
    )

    mutating func replaceAutomaticPeriodsIfNeeded() {
        let automatic = Set(["morning", "day", "evening", "night"])
        guard periods.count == 4, Set(periods.map(\.id)) == automatic else { return }
        periods = DaySchedule.standard.periods
    }

    func period(at date: Date, calendar: Calendar = .current) -> DayPeriod? {
        guard !periods.isEmpty else { return nil }
        let minute = calendar.component(.hour, from: date) * 60 + calendar.component(.minute, from: date)
        let ordered = periods.sorted { $0.startMinute < $1.startMinute }
        return ordered.last { $0.startMinute <= minute } ?? ordered.last
    }

    mutating func addPeriod() {
        let taken = Set(periods.map(\.startMinute))
        var minute = 12 * 60
        while taken.contains(minute) {
            minute = (minute + 30) % (24 * 60)
        }
        periods.append(
            DayPeriod(
                id: UUID().uuidString,
                name: "Time \(periods.count + 1)",
                startMinute: minute,
                power: true,
                brightness: 60,
                color: RGB(r: 196, g: 18, b: 32),
                colorName: "Red",
                effectName: nil,
                effectSpeed: 50
            )
        )
        periods.sort { $0.startMinute < $1.startMinute }
    }

    mutating func removePeriod(id: String) {
        guard periods.count > 1 else { return }
        periods.removeAll { $0.id == id }
    }
}

struct ScenePreset: Identifiable {
    let id: String
    let name: String
    let color: RGB
    let brightness: Int
    let power: Bool
    let effectId: Int?
    let effectSpeed: Int?
}

struct PairedController: Identifiable, Equatable {
    let id: UUID
    var name: String
    var advertisedName: String
    var zone: ZoneKind
    var side: KitSide
    var modelId: String
    var power: Bool
    var color: RGB
    var brightness: Int
    var effectId: Int?
    var effectSpeed: Int
    var connected: Bool
}

@MainActor
final class GarageStore: ObservableObject {
    @Published var controllers: [PairedController] = []
    @Published var target: ControlTarget = .all
    @Published var lastError: String? {
        didSet {
            errorClear?.cancel()
            guard let message = lastError else { return }
            errorClear = Task { @MainActor in
                try? await Task.sleep(nanoseconds: 4_000_000_000)
                if lastError == message { lastError = nil }
            }
        }
    }
    private var errorClear: Task<Void, Never>?
    @Published var settings = AppSettings()
    @Published var activePathId: String?
    @Published var activePathZones: [ZoneKind] = []
    /// Nil keeps the path on the colors already set on the kits.
    @Published var pathColorOverride: RGB?
    @Published var pathSpeed: Int = 55 {
        didSet {
            let clamped = min(100, max(0, pathSpeed))
            if pathSpeed != clamped {
                pathSpeed = clamped
                return
            }
            if activePathId != nil, oldValue != pathSpeed {
                scheduleNextPathStep()
            }
        }
    }

    let hub = BleHub()
    private var pathTimer: Timer?
    private var pathStepIndex = 0
    private var colorWriteWork: DispatchWorkItem?
    /// Kits saved per car so Q50 and G37 can both stay in the garage.
    private var garageByCar: [CarKind: [PairedController]] = [:]

    var selected: [PairedController] {
        controllers.filter { matchesTarget($0) }
    }

    func deviceCount(for car: CarKind) -> Int {
        if car == settings.car { return controllers.count }
        return garageByCar[car]?.count ?? 0
    }

    static let scenes: [ScenePreset] = [
        .init(id: "night", name: "Night", color: RGB(r: 220, g: 232, b: 255), brightness: 28, power: true, effectId: nil, effectSpeed: nil),
        .init(id: "red", name: "Red", color: RGB(r: 196, g: 18, b: 32), brightness: 86, power: true, effectId: nil, effectSpeed: nil),
        .init(id: "white", name: "White", color: RGB(r: 255, g: 252, b: 245), brightness: 100, power: true, effectId: nil, effectSpeed: nil),
        .init(id: "violet", name: "Violet", color: RGB(r: 150, g: 40, b: 255), brightness: 78, power: true, effectId: nil, effectSpeed: nil),
        .init(id: "ice", name: "Ice", color: RGB(r: 40, g: 210, b: 255), brightness: 72, power: true, effectId: nil, effectSpeed: nil),
        .init(id: "amber", name: "Amber", color: RGB(r: 255, g: 150, b: 30), brightness: 68, power: true, effectId: nil, effectSpeed: nil),
    ]

    private static let storageKey = "shinno-garage-v1"
    private static let garageByCarKey = "shinno-garage-by-car-v1"
    private static let settingsKey = "shinno-settings-v1"
    private var bag = Set<AnyCancellable>()
    private var reconnectTimer: Timer?
    /// Kits the owner disconnected by hand. Auto-reconnect leaves these alone until Connect.
    private var heldDisconnected: Set<UUID> = []
    private var lastAutoConnect = true
    private var linking: Set<UUID> = []

    init() {
        loadSettings()
        load()
        hub.onReady = { [weak self] in
            self?.resumeAutoConnect()
        }
        hub.onConnected = { [weak self] id in
            guard let self, let index = self.controllers.firstIndex(where: { $0.id == id }) else { return }
            guard !self.controllers[index].connected else { return }
            self.controllers[index].connected = true
            self.pushLastLook(id)
        }
        hub.onDisconnected = { [weak self] id in
            guard let self, let index = self.controllers.firstIndex(where: { $0.id == id }) else { return }
            self.controllers[index].connected = false
            if self.settings.autoConnect, !self.heldDisconnected.contains(id) {
                self.restoreConnections()
            }
        }
        // Forward hub BLE publishes so Scan/Devices refresh even when adopt
        // does not change the controllers array.
        hub.objectWillChange
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.objectWillChange.send()
            }
            .store(in: &bag)
        hub.$discovered
            .receive(on: DispatchQueue.main)
            .sink { [weak self] list in
                guard let self else { return }
                Task { await self.adopt(list) }
                if self.settings.autoConnect {
                    self.restoreConnections()
                }
            }
            .store(in: &bag)
        // Published emits before the property changes, so save the emitted value.
        $controllers
            .dropFirst()
            .sink { [weak self] controllers in
                guard let self else { return }
                self.persistDevices(controllers, using: self.settings)
            }
            .store(in: &bag)
        $settings
            .dropFirst()
            .sink { [weak self] settings in
                guard let self else { return }
                self.saveSettings(settings)
                guard settings.autoConnect != self.lastAutoConnect else { return }
                self.lastAutoConnect = settings.autoConnect
                self.hub.setAutoReconnect(settings.autoConnect)
                if settings.autoConnect {
                    self.heldDisconnected.removeAll()
                    DispatchQueue.main.async { [weak self] in
                        self?.restoreConnections()
                    }
                }
            }
            .store(in: &bag)
        lastAutoConnect = settings.autoConnect
        hub.setAutoReconnect(settings.autoConnect)
        startReconnectWatch()
        resumeAutoConnect()
    }

    /// Use the saved Auto-reconnect setting on launch and whenever the app returns to the foreground.
    func resumeAutoConnect() {
        hub.setAutoReconnect(settings.autoConnect)
        hub.startScan()
        guard settings.autoConnect, !controllers.isEmpty else { return }
        restoreConnections()
    }

    private func startReconnectWatch() {
        reconnectTimer?.invalidate()
        let timer = Timer(timeInterval: 3, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.settings.autoConnect, !self.controllers.isEmpty else { return }
                self.hub.startScan()
                self.restoreConnections()
                self.markReadyConnections()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        reconnectTimer = timer
    }

    func persist() {
        persistDevices(controllers, using: settings)
    }

    private func persistDevices(_ controllers: [PairedController], using settings: AppSettings) {
        guard settings.rememberDevices else {
            UserDefaults.standard.removeObject(forKey: Self.storageKey)
            UserDefaults.standard.removeObject(forKey: Self.garageByCarKey)
            return
        }
        garageByCar[settings.car] = controllers
        let encoded = Dictionary(
            uniqueKeysWithValues: garageByCar.map { car, rows in
                (car.rawValue, rows.map(PersistedController.init))
            }
        )
        if let data = try? JSONEncoder().encode(encoded) {
            UserDefaults.standard.set(data, forKey: Self.garageByCarKey)
        }
        // Keep legacy key in sync for the active car (older builds / migrations).
        let rows = controllers.map(PersistedController.init)
        if let data = try? JSONEncoder().encode(rows) {
            UserDefaults.standard.set(data, forKey: Self.storageKey)
        }
    }

    func persistSettings() {
        saveSettings(settings)
    }

    private func saveSettings(_ value: AppSettings) {
        if let data = try? JSONEncoder().encode(value) {
            UserDefaults.standard.set(data, forKey: Self.settingsKey)
        }
        // When switching cars, the controller list still belongs to the previous car.
        if value.car == settings.car {
            persistDevices(controllers, using: value)
        }
    }

    func pair(_ peripheral: CBPeripheral) async {
        let name = hub.displayName(for: peripheral.identifier)
        guard ElkProtocol.controllable(for: settings.car, name: name) else {
            lastError = "That device is not a Shinno kit this car can control."
            return
        }
        if controllers.contains(where: { $0.id == peripheral.identifier }) {
            do {
                try await hub.connect(peripheral)
                lastError = nil
            } catch {
                lastError = error.localizedDescription
            }
            return
        }
        let used = Set(controllers.map(\.zone))
        let zone = plannedZone(name: name, used: used) ?? Self.guessZone(name, used: used, preferred: settings.car.kitZones)
        let side = plannedSide(for: zone)
        do {
            try await hub.connect(peripheral)
            let model = ElkProtocol.resolve(
                name: name,
                writable: hub.writableUUIDs(for: peripheral.identifier)
            )
            lastError = nil
            controllers.append(
                PairedController(
                    id: peripheral.identifier,
                    name: zone.title,
                    advertisedName: name,
                    zone: zone,
                    side: side,
                    modelId: model.id,
                    power: true,
                    color: RGB(r: 196, g: 18, b: 32),
                    brightness: 80,
                    effectId: nil,
                    effectSpeed: 50,
                    connected: true
                )
            )
            splitPairIfNeeded(zone)
        } catch {
            lastError = error.localizedDescription
        }
    }

    func adopt(_ peripherals: [CBPeripheral]) async {
        // New devices are never auto-paired — users add them from Scan.
        _ = peripherals
    }

    func restoreConnections() {
        guard settings.autoConnect else { return }
        let ids = controllers.map(\.id).filter { !heldDisconnected.contains($0) }
        hub.restore(ids)
        for id in ids {
            Task { await linkSaved(id, reportError: false) }
        }
        markReadyConnections()
    }

    /// Same lookup and connect path as the Devices Connect button.
    private func linkSaved(_ id: UUID, reportError: Bool) async {
        guard !heldDisconnected.contains(id) else { return }
        guard reportError || settings.autoConnect else { return }
        while linking.contains(id) {
            try? await Task.sleep(nanoseconds: 50_000_000)
        }
        guard !heldDisconnected.contains(id), reportError || settings.autoConnect else { return }
        hub.startScan()
        var peripheral = hub.knownPeripheral(id: id) ?? hub.discovered.first(where: { $0.identifier == id })
        if peripheral == nil {
            for _ in 0..<10 {
                try? await Task.sleep(nanoseconds: 400_000_000)
                hub.startScan()
                peripheral = hub.knownPeripheral(id: id) ?? hub.discovered.first(where: { $0.identifier == id })
                if peripheral != nil { break }
            }
        }
        guard let peripheral else {
            if reportError {
                lastError = "That device is not nearby. Power it and wait for Scan to find it."
            }
            return
        }
        if peripheral.state == .connected, !hub.writableUUIDs(for: id).isEmpty {
            if let index = controllers.firstIndex(where: { $0.id == id }) {
                controllers[index].connected = true
            }
            return
        }
        guard !heldDisconnected.contains(id), reportError || settings.autoConnect else { return }
        guard controllers.contains(where: { $0.id == id }) else { return }
        linking.insert(id)
        defer { linking.remove(id) }
        do {
            try await hub.connect(peripheral)
            if let index = controllers.firstIndex(where: { $0.id == id }) {
                controllers[index].connected = true
            }
            if reportError { lastError = nil }
        } catch {
            if reportError { lastError = error.localizedDescription }
        }
    }

    private func linkCurrentTarget() async {
        let ids = controllers.filter { matchesTarget($0) }.map(\.id)
        for id in ids {
            await linkSaved(id, reportError: false)
        }
    }

    /// If Bluetooth already finished discovery, show the kit as connected even when the callback was missed.
    private func markReadyConnections() {
        for index in controllers.indices {
            let id = controllers[index].id
            guard !heldDisconnected.contains(id) else { continue }
            let ready = hub.peripheral(id: id)?.state == .connected && !hub.writableUUIDs(for: id).isEmpty
            if controllers[index].connected != ready {
                controllers[index].connected = ready
            }
        }
    }

    func pushLastLook(_ id: UUID) {
        guard let index = controllers.firstIndex(where: { $0.id == id }),
              let peripheral = hub.peripheral(id: id)
        else { return }
        let controller = controllers[index]
        writeFrames(to: peripheral, advertisedName: controller.advertisedName) { model in
            var frames = [ElkProtocol.power(model, on: controller.power)]
            if controller.power {
                if let effect = controller.effectId {
                    frames.append(ElkProtocol.effect(model, id: effect))
                    frames.append(ElkProtocol.speed(model, percent: controller.effectSpeed))
                } else {
                    // LEDDMX stays in Dreaming until pattern 0 (Off) is written.
                    if ElkProtocol.isLedDmx(model) {
                        frames.append(ElkProtocol.effect(model, id: ElkProtocol.ledDmxPatternOff))
                    }
                    frames.append(ElkProtocol.color(model, rgb: controller.color))
                    frames.append(ElkProtocol.brightness(model, percent: controller.brightness))
                }
            }
            return frames
        }
    }

    /// Resolve the kit dialect from the live GATT map and write. DMX emblems get
    /// both LED-DMX (FFE1) and BLEDDM (FFF3) payloads when both chars exist.
    private func writeFrames(
        to peripheral: CBPeripheral,
        advertisedName: String,
        build: (ModelProfile) -> [Data]
    ) {
        let writable = hub.writableUUIDs(for: peripheral.identifier)
        let model = ElkProtocol.resolve(name: advertisedName, writable: writable)
        hub.write(peripheral, frames: build(model), prefer: model.writeUUID)
        // LEDDMX-00 uses a different framing (7B…BF) than ELK — do not dual-write BLEDDM.
    }

    func connect(_ id: UUID) async {
        heldDisconnected.remove(id)
        await linkSaved(id, reportError: true)
    }

    func disconnect(_ id: UUID) {
        heldDisconnected.insert(id)
        hub.disconnect(id)
        if let index = controllers.firstIndex(where: { $0.id == id }) {
            controllers[index].connected = false
        }
    }

    func forget(_ id: UUID) {
        heldDisconnected.remove(id)
        let zone = controllers.first(where: { $0.id == id })?.zone
        hub.forget(id)
        controllers.removeAll { $0.id == id }
        if let zone { splitPairIfNeeded(zone) }
        persist()
    }

    func forgetAll() {
        heldDisconnected.removeAll()
        for controller in controllers {
            hub.forget(controller.id)
        }
        controllers.removeAll()
        persist()
    }

    func rename(_ id: UUID, _ name: String) {
        guard let index = controllers.firstIndex(where: { $0.id == id }) else { return }
        controllers[index].name = name
    }

    func setZone(_ id: UUID, _ zone: ZoneKind) {
        guard let index = controllers.firstIndex(where: { $0.id == id }) else { return }
        let previous = controllers[index].zone
        controllers[index].zone = zone
        controllers[index].side = KitSide.default(for: zone)
        splitPairIfNeeded(previous)
        splitPairIfNeeded(zone)
        if controllers[index].name == ZoneKind.emblem.title
            || controllers[index].name == ZoneKind.mirrors.title
            || controllers[index].name == ZoneKind.bumper.title
            || controllers[index].name == ZoneKind.custom.title
            || controllers[index].name == ZoneKind.grille.title
        {
            controllers[index].name = zone.title
        }
    }

    func setSide(_ id: UUID, _ side: KitSide) {
        guard let index = controllers.firstIndex(where: { $0.id == id }) else { return }
        let zone = controllers[index].zone
        if zone == .emblem || zone == .custom || zone == .grille {
            controllers[index].side = .center
            return
        }
        let peers = controllers.filter { $0.zone == zone }
        if peers.count < 2 {
            controllers[index].side = .both
            return
        }
        controllers[index].side = side == .center ? .both : side
        if peers.count == 2, side == .left || side == .right {
            let other: KitSide = side == .left ? .right : .left
            if let peerIndex = controllers.firstIndex(where: { $0.zone == zone && $0.id != id }) {
                controllers[peerIndex].side = other
            }
        } else if side == .left || side == .right {
            for peer in peers where peer.id != id && peer.side == side {
                if let peerIndex = controllers.firstIndex(where: { $0.id == peer.id }) {
                    controllers[peerIndex].side = side == .left ? .right : .left
                }
            }
        }
    }

    /// Two mirror or bumper kits start as Left and Right so each side can be controlled.
    private func splitPairIfNeeded(_ zone: ZoneKind) {
        guard zone == .mirrors || zone == .bumper else { return }
        let indexes = controllers.indices.filter { controllers[$0].zone == zone }
        if indexes.count < 2 {
            for index in indexes { controllers[index].side = .both }
            return
        }
        guard indexes.count == 2 else { return }
        let sides = Set(indexes.map { controllers[$0].side })
        guard !(sides.contains(.left) && sides.contains(.right)) else { return }
        controllers[indexes[0]].side = .left
        controllers[indexes[1]].side = .right
    }

    func controllers(in zone: ZoneKind) -> [PairedController] {
        controllers.filter { $0.zone == zone }
    }

    func controllerCountLabel(for zone: ZoneKind) -> String {
        let count = controllers(in: zone).count
        if count <= 1 { return "1 controller" }
        return "\(count) controllers"
    }

    func hasSplitSides(_ zone: ZoneKind) -> Bool {
        let sides = Set(controllers(in: zone).map(\.side))
        return sides.contains(.left) && sides.contains(.right)
    }

    var crossfireReady: Bool {
        hasSplitSides(.mirrors) || hasSplitSides(.bumper)
    }

    func canRunPath(_ path: ZonePath) -> Bool {
        ZonePaths.adapted(path, controllers: controllers) != nil
    }

    func pathAvailabilityNote(_ path: ZonePath) -> String? {
        guard let adapted = ZonePaths.adapted(path, controllers: controllers) else {
            return controllers.isEmpty ? "Add kits on Scan" : "No paired kit for this path"
        }
        return nil
    }

    func effect(named name: String) -> LedEffect? {
        let catalog = EffectsCatalog.effects(for: settings.car)
        if let exact = catalog.first(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) {
            return exact
        }
        let aliases: [String: [String]] = [
            "Red Running": ["Forward Run RD", "Forward Running RD", "Red Running"],
            "7-Color Jump": ["Hop 7 Colors", "Forward Jump 7 Colors", "7-Color Jump"],
            "7-Color Strobe": ["Strobe 7 Colors", "Forward Strobe 7 Colors", "7-Color Strobe"],
        ]
        for alias in aliases[name] ?? [] {
            if let match = catalog.first(where: { $0.name.caseInsensitiveCompare(alias) == .orderedSame }) {
                return match
            }
        }
        return catalog.first { $0.name.localizedCaseInsensitiveContains(name) }
    }

    func applySpeedStep(_ step: SpeedQueueStep?) {
        guard let step else { return }
        if let pathId = step.pathId {
            startPath(pathId)
            return
        }
        if let name = step.effectName, let effect = effect(named: name) {
            setEffect(effect.id)
        }
    }

    func applySpeedBand(_ band: SpeedBand, stepIndex: Int) {
        let config = settings.speedDriveConfig
        let previous = target
        target = .all
        defer { target = previous }
        if config.allows(.pathSpeed) {
            pathSpeed = band.pathSpeed
        }
        let step = band.queue.indices.contains(stepIndex) ? band.queue[stepIndex] : band.queue.first
        let animating = (config.loopsQueues && band.queue.count > 1) || (config.playsAnimations && band.queue.first != nil)
        // Start the animation directly. A solid color write first is what flashed between queue steps.
        if animating {
            if config.allows(.color) {
                rememberColor(band.color)
            }
            if config.loopsQueues, band.queue.count > 1 {
                applySpeedStep(step)
            } else {
                applySpeedStep(band.queue.first)
            }
            setEffectSpeed(band.effectSpeed)
            if config.allows(.brightness) {
                setBrightness(band.brightness)
            }
        } else {
            if config.allows(.color) {
                setColor(band.color)
            }
            if config.allows(.brightness) {
                setBrightness(band.brightness)
            }
        }
    }

    /// Store the band color for the next solid look without writing a solid frame over the animation.
    private func rememberColor(_ rgb: RGB) {
        for index in controllers.indices where matchesTarget(controllers[index]) {
            controllers[index].color = rgb
        }
    }

    func applyDayPeriod(_ period: DayPeriod) {
        let previous = target
        target = .all
        defer { target = previous }
        guard period.power else {
            setPower(false)
            return
        }
        if let name = period.effectName, let effect = effect(named: name) {
            setEffect(effect.id)
            setEffectSpeed(period.effectSpeed)
            setBrightness(period.brightness)
        } else {
            setColor(period.color)
            setBrightness(period.brightness)
        }
    }

    var needsSetup: Bool {
        !settings.setupComplete && controllers.isEmpty && garageByCar.values.allSatisfy(\.isEmpty)
    }

    func finishSetup(car: CarKind, plan: KitPlan) {
        settings.car = car.enabled ? car : .q50
        settings.kitPlan = plan
        settings.setupComplete = true
        controllers = garageByCar[settings.car] ?? []
        persistSettings()
    }

    private func plannedZone(name: String, used: Set<ZoneKind>) -> ZoneKind? {
        let plan = settings.kitPlan
        guard !plan.zones.isEmpty else { return nil }
        let guessed = Self.guessZone(name, used: used, preferred: plan.zones)
        if plan.zones.contains(guessed), controllers.filter({ $0.zone == guessed }).count < plan.expectedCount(for: guessed) {
            return guessed
        }
        return plan.zones.first { zone in
            controllers.filter { $0.zone == zone }.count < plan.expectedCount(for: zone)
        }
    }

    private func plannedSide(for zone: ZoneKind) -> KitSide {
        guard settings.kitPlan.splitZones.contains(zone) else {
            return KitSide.default(for: zone)
        }
        let taken = Set(controllers.filter { $0.zone == zone }.map(\.side))
        if !taken.contains(.left) { return .left }
        if !taken.contains(.right) { return .right }
        return .both
    }

    func setCar(_ car: CarKind) {
        guard car.enabled else { return }
        guard car != settings.car else { return }
        // Park the outgoing car's kits, then load the other car's saved garage.
        garageByCar[settings.car] = controllers
        for controller in controllers {
            hub.disconnect(controller.id)
        }
        stopPath()
        settings.car = car
        controllers = garageByCar[car] ?? []
        splitPairIfNeeded(.mirrors)
        splitPairIfNeeded(.bumper)
        if let zone = target.zone, !car.kitZones.contains(zone), zone != .custom {
            target = .all
        }
        persist()
        if settings.autoConnect {
            restoreConnections()
        }
    }

    func setPower(_ on: Bool) {
        Task {
            await linkCurrentTarget()
            applyPower(on)
        }
    }

    private func applyPower(_ on: Bool) {
        mutate { controller, peripheral, _ in
            controller.power = on
            if !on { controller.effectId = nil }
            writeFrames(to: peripheral, advertisedName: controller.advertisedName) { model in
                ElkProtocol.powerSequence(model, on: on)
            }
        }
    }

    enum ColorDelivery {
        /// Colour-wheel drag: UI + throttled colour-only BLE (no power/pattern spam).
        case live
        /// Swatch / finger-up: full solid-colour sequence once.
        case commit
    }

    func setColor(_ rgb: RGB, delivery: ColorDelivery = .commit) {
        stopPath()
        colorWriteWork?.cancel()
        colorWriteWork = nil

        switch delivery {
        case .live:
            // UI only while dragging. LEDDMX locks up if we stream BLE on every tick;
            // swatches / finger-up use `.commit`.
            for index in controllers.indices where matchesTarget(controllers[index]) {
                controllers[index].color = rgb
                controllers[index].power = true
                controllers[index].effectId = nil
            }
        case .commit:
            Task {
                await linkCurrentTarget()
                commitColor(rgb)
            }
        }
    }

    private func commitColor(_ rgb: RGB) {
            mutate { controller, peripheral, _ in
                // Capture kit state before we clear effectId — re-sending power / pattern
                // Off on every hex release makes G37 flash Dreaming / Flow for a beat.
                let leavingEffect = controller.effectId != nil
                let alreadyPowered = controller.power
                controller.color = rgb
                controller.power = true
                controller.effectId = nil
                let brightness = controller.brightness
                writeFrames(to: peripheral, advertisedName: controller.advertisedName) { model in
                    solidColorFrames(
                        model: model,
                        rgb: rgb,
                        brightness: brightness,
                        alreadyPowered: alreadyPowered,
                        exitPattern: leavingEffect || !alreadyPowered
                    )
                }
            }
    }

    func matchesTarget(_ controller: PairedController) -> Bool {
        switch target {
        case .all:
            return true
        case .zone(let zone):
            return controller.zone == zone
        case .side(let zone, let side):
            guard controller.zone == zone else { return false }
            // One controller wired to both sides cannot be split, so either side still reaches it.
            if controller.side == .both || controller.side == .center { return true }
            return controller.side == side
        }
    }

    func setBrightness(_ percent: Int) {
        Task {
            await linkCurrentTarget()
            applyBrightness(percent)
        }
    }

    private func applyBrightness(_ percent: Int) {
        mutate { controller, peripheral, _ in
            controller.brightness = percent
            let color = controller.color
            let effectId = controller.effectId
            let powered = controller.power
            writeFrames(to: peripheral, advertisedName: controller.advertisedName) { model in
                if effectId == nil {
                    return solidColorFrames(
                        model: model,
                        rgb: color,
                        brightness: percent,
                        alreadyPowered: powered,
                        exitPattern: false
                    )
                }
                return [
                    ElkProtocol.brightness(model, percent: percent),
                ]
            }
        }
    }

    /// Solid colour for LEDDMX.
    /// - Hex / swatch while already solid: colour + brightness only (no power/pattern spam).
    /// - Leaving a mode or first power-on: clear mic + pattern, with colour loaded first so
    ///   the emblem does not flash Flow / Dreaming between pattern-Off and the RGB frame.
    private func solidColorFrames(
        model: ModelProfile,
        rgb: RGB,
        brightness: Int,
        alreadyPowered: Bool = false,
        exitPattern: Bool = true
    ) -> [Data] {
        var frames: [Data] = []
        if !alreadyPowered {
            frames.append(ElkProtocol.power(model, on: true))
        }
        if ElkProtocol.isLedDmx(model), exitPattern {
            frames.append(ElkProtocol.ledDmxMicOff)
            frames.append(ElkProtocol.color(model, rgb: rgb))
            frames.append(ElkProtocol.effect(model, id: ElkProtocol.ledDmxPatternOff))
        } else if ElkProtocol.isLedDmx(model), !alreadyPowered {
            frames.append(ElkProtocol.ledDmxMicOff)
        }
        frames.append(ElkProtocol.color(model, rgb: rgb))
        frames.append(ElkProtocol.brightness(model, percent: brightness))
        return frames
    }

    func setEffect(_ id: Int) {
        Task {
            let previous = target
            if activePathId != nil { target = .all }
            await linkCurrentTarget()
            target = previous
            applyEffect(id)
        }
    }

    private func applyEffect(_ id: Int) {
        // A path owns every kit. Choosing a mode replaces that path on the whole car.
        let replacingPath = activePathId != nil
        let previous = target
        if replacingPath { target = .all }
        stopPath()
        colorWriteWork?.cancel()
        mutate { controller, peripheral, _ in
            controller.effectId = id
            controller.power = true
            let speed = controller.effectSpeed
            writeFrames(to: peripheral, advertisedName: controller.advertisedName) { model in
                var frames: [Data] = [ElkProtocol.power(model, on: true)]
                if ElkProtocol.isLedDmx(model) {
                    frames.append(ElkProtocol.ledDmxMicOff)
                }
                frames.append(ElkProtocol.effect(model, id: id))
                frames.append(ElkProtocol.speed(model, percent: speed))
                return frames
            }
        }
        if replacingPath { target = previous }
    }

    func startPath(_ id: String) {
        guard settings.car.supportsZonePaths else {
            lastError = "Paths need a Q50."
            return
        }
        guard let named = ZonePaths.named(id, for: settings.car) else {
            lastError = "That path is not available."
            return
        }
        guard !controllers.isEmpty else {
            lastError = "Add devices on Scan before running a zone path."
            return
        }
        guard let path = ZonePaths.adapted(named, controllers: controllers) else {
            lastError = "This path needs at least one paired kit it can reach."
            return
        }
        stopPath()
        target = .all
        activePathId = path.id
        pathStepIndex = 0
        applyPathStep(path)
        scheduleNextPathStep()
    }

    func setPathColor(_ rgb: RGB) {
        pathColorOverride = rgb
        if let live = livePath() {
            applyPathStep(live)
        }
    }

    var pathDisplayColor: RGB {
        pathColorOverride
            ?? controllers.first?.color
            ?? RGB(r: 196, g: 18, b: 32)
    }

    private func livePath() -> ZonePath? {
        guard let id = activePathId,
              let named = ZonePaths.named(id, for: settings.car)
        else { return nil }
        return ZonePaths.adapted(named, controllers: controllers)
    }

    private func scheduleNextPathStep() {
        pathTimer?.invalidate()
        let interval = ZonePaths.stepMs(speed: pathSpeed) / 1000
        pathTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: false) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                guard let live = self.livePath(), !live.steps.isEmpty else {
                    self.stopPath()
                    return
                }
                self.pathStepIndex = (self.pathStepIndex + 1) % live.steps.count
                self.applyPathStep(live)
                self.scheduleNextPathStep()
            }
        }
    }

    func stopPath() {
        pathTimer?.invalidate()
        pathTimer = nil
        activePathId = nil
        activePathZones = []
        pathStepIndex = 0
    }

    private func applyPathStep(_ path: ZonePath) {
        guard !path.steps.isEmpty else { return }
        let hot = path.steps[pathStepIndex % path.steps.count]
        activePathZones = hot
        let usesSides = path.sideSteps.contains { !$0.isEmpty }
        let sideHot = usesSides ? path.sideSteps[pathStepIndex % path.sideSteps.count] : []
        for index in controllers.indices {
            let id = controllers[index].id
            guard let peripheral = hub.peripheral(id: id) else { continue }
            let lit: Bool = {
                if usesSides {
                    return sideHot.contains { beat in
                        guard beat.zone == controllers[index].zone else { return false }
                        if beat.side == .center || beat.side == .both { return true }
                        let side = controllers[index].side
                        return side == beat.side || side == .both || side == .center
                    }
                }
                // Zone paths light every kit in the zone, including split Left and Right.
                return hot.contains(controllers[index].zone)
            }()
            let color = pathColorOverride ?? controllers[index].color
            controllers[index].color = color
            let brightness = controllers[index].brightness
            let name = controllers[index].advertisedName
            if lit {
                controllers[index].power = true
                controllers[index].effectId = nil
                writeFrames(to: peripheral, advertisedName: name) { model in
                    solidColorFrames(model: model, rgb: color, brightness: brightness)
                }
            } else if path.restOff {
                controllers[index].power = false
                controllers[index].effectId = nil
                writeFrames(to: peripheral, advertisedName: name) { model in
                    [ElkProtocol.power(model, on: false)]
                }
            } else {
                controllers[index].power = true
                controllers[index].effectId = nil
                writeFrames(to: peripheral, advertisedName: name) { model in
                    solidColorFrames(
                        model: model,
                        rgb: color,
                        brightness: ZonePaths.dimBrightness(brightness)
                    )
                }
            }
        }
    }

    /// Flashes one kit white so the owner can see which physical light it is, then restores the previous look.
    func identifyDevice(_ id: UUID) {
        stopPath()
        let snapshot = controllers
        guard let target = controllers.first(where: { $0.id == id }) else { return }
        for index in controllers.indices where controllers[index].zone == target.zone {
            let kitId = controllers[index].id
            guard let peripheral = hub.peripheral(id: kitId) else { continue }
            let match = kitId == id
            let name = controllers[index].advertisedName
            if match {
                controllers[index].power = true
                controllers[index].effectId = nil
                writeFrames(to: peripheral, advertisedName: name) { model in
                    solidColorFrames(model: model, rgb: RGB(r: 255, g: 255, b: 255), brightness: 100)
                }
            } else {
                controllers[index].power = false
                writeFrames(to: peripheral, advertisedName: name) { model in
                    [ElkProtocol.power(model, on: false)]
                }
            }
        }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_200_000_000)
            for saved in snapshot {
                guard let index = controllers.firstIndex(where: { $0.id == saved.id }),
                      let peripheral = hub.peripheral(id: saved.id)
                else { continue }
                controllers[index].power = saved.power
                controllers[index].color = saved.color
                controllers[index].brightness = saved.brightness
                controllers[index].effectId = saved.effectId
                let name = saved.advertisedName
                if !saved.power {
                    writeFrames(to: peripheral, advertisedName: name) { model in
                        [ElkProtocol.power(model, on: false)]
                    }
                } else if let effect = saved.effectId {
                    writeFrames(to: peripheral, advertisedName: name) { model in
                        [
                            ElkProtocol.power(model, on: true),
                            ElkProtocol.effect(model, id: effect),
                            ElkProtocol.speed(model, percent: saved.effectSpeed),
                        ]
                    }
                } else {
                    writeFrames(to: peripheral, advertisedName: name) { model in
                        solidColorFrames(model: model, rgb: saved.color, brightness: saved.brightness)
                    }
                }
            }
        }
    }

    func setEffectSpeed(_ percent: Int) {
        let clamped = min(100, max(0, percent))
        mutate { controller, peripheral, _ in
            controller.effectSpeed = clamped
            writeFrames(to: peripheral, advertisedName: controller.advertisedName) { model in
                [ElkProtocol.speed(model, percent: clamped)]
            }
        }
    }

    func apply(_ scene: ScenePreset) {
        mutate { controller, peripheral, _ in
            controller.power = scene.power
            controller.color = scene.color
            controller.brightness = scene.brightness
            controller.effectId = scene.effectId
            if let speed = scene.effectSpeed {
                controller.effectSpeed = speed
            }
            let brightness = controller.brightness
            let effectSpeed = controller.effectSpeed
            writeFrames(to: peripheral, advertisedName: controller.advertisedName) { model in
                if scene.power, let effect = scene.effectId {
                    return [
                        ElkProtocol.power(model, on: true),
                        ElkProtocol.effect(model, id: effect),
                        ElkProtocol.speed(model, percent: scene.effectSpeed ?? effectSpeed),
                    ]
                }
                if scene.power {
                    return solidColorFrames(model: model, rgb: scene.color, brightness: brightness)
                }
                return [ElkProtocol.power(model, on: false)]
            }
        }
    }

    private func mutate(_ body: (inout PairedController, CBPeripheral, ModelProfile) -> Void) {
        var wrote = false
        for index in controllers.indices {
            let id = controllers[index].id
            if !matchesTarget(controllers[index]) { continue }
            guard let peripheral = hub.peripheral(id: id) else { continue }
            let model = ElkProtocol.resolve(
                name: controllers[index].advertisedName,
                writable: hub.writableUUIDs(for: id)
            )
            body(&controllers[index], peripheral, model)
            wrote = true
        }
        if !wrote, !controllers.isEmpty {
            lastError = "No linked device for this selection. Open Scan, add the device, then try again."
        }
    }

    static func guessZone(_ name: String, used: Set<ZoneKind>, preferred: [ZoneKind] = [.emblem, .mirrors, .bumper]) -> ZoneKind {
        let upper = name.uppercased()
        let allowed = Set(preferred + [.custom])
        if upper.contains("MR"), allowed.contains(.mirrors) { return .mirrors }
        if upper.contains("BP"), allowed.contains(.bumper) { return .bumper }
        // Grille badge kits often advertise MELK / GB — park until we have a kit to test:
        // if upper.contains("GB") || upper.contains("MELK") { return used.contains(.grille) ? .custom : .grille }
        if upper.contains("EM"), allowed.contains(.emblem) { return .emblem }
        // G37 emblem kits advertise ELK-BLEDDM / LED-DMX — park on Emblem when that zone is offered.
        if (upper.contains("BLEDDM")
            || upper.contains("LED-DMX")
            || upper.contains("LED_DMX")
            || upper.contains("LEDDMX")
            || upper.contains("LED DMX")
            || upper.contains("DMX")),
           allowed.contains(.emblem), !used.contains(.emblem)
        {
            return .emblem
        }
        return (preferred + [/* .grille, */ .custom]).first { allowed.contains($0) && !used.contains($0) } ?? .custom
    }

    private func load() {
        guard settings.rememberDevices else { return }

        if let data = UserDefaults.standard.data(forKey: Self.garageByCarKey),
           let encoded = try? JSONDecoder().decode([String: [PersistedController]].self, from: data)
        {
            var loaded: [CarKind: [PairedController]] = [:]
            for (raw, rows) in encoded {
                guard let car = CarKind(rawValue: raw), car.enabled else { continue }
                loaded[car] = rows.map(\.controller)
            }
            garageByCar = loaded
            controllers = garageByCar[settings.car] ?? []
            splitPairIfNeeded(.mirrors)
            splitPairIfNeeded(.bumper)
            return
        }

        // Legacy single-list garage → park under the active car.
        guard let data = UserDefaults.standard.data(forKey: Self.storageKey),
              let rows = try? JSONDecoder().decode([PersistedController].self, from: data)
        else { return }
        let list = rows.map(\.controller)
        garageByCar[settings.car] = list
        controllers = list
        splitPairIfNeeded(.mirrors)
        splitPairIfNeeded(.bumper)
        persist()
    }

    private func loadSettings() {
        guard let data = UserDefaults.standard.data(forKey: Self.settingsKey),
              let decoded = try? JSONDecoder().decode(AppSettings.self, from: data)
        else { return }
        settings = decoded
        // Feature removed — force off for anyone who still had it enabled.
        settings.autoAdd = false
        if !settings.car.enabled {
            settings.car = .q50
        }
        settings.speedDriveConfig.replaceAutomaticBandsIfNeeded()
        if settings.speedDriveConfig.bands.isEmpty {
            settings.speedDriveConfig.bands = SpeedDriveConfig.standard.bands
        }
        settings.speedDriveConfig.normalizeBandRanges()
        settings.daySchedule.replaceAutomaticPeriodsIfNeeded()
        if settings.daySchedule.periods.isEmpty {
            settings.daySchedule.periods = DaySchedule.standard.periods
        }
    }
}

private struct PersistedController: Codable {
    var id: UUID
    var name: String
    var advertisedName: String
    var zone: ZoneKind
    var side: KitSide?
    var modelId: String
    var power: Bool
    var color: RGB
    var brightness: Int
    var effectId: Int?
    var effectSpeed: Int

    init(_ controller: PairedController) {
        id = controller.id
        name = controller.name
        advertisedName = controller.advertisedName
        zone = controller.zone
        side = controller.side
        modelId = controller.modelId
        power = controller.power
        color = controller.color
        brightness = controller.brightness
        effectId = controller.effectId
        effectSpeed = controller.effectSpeed
    }

    var controller: PairedController {
        PairedController(
            id: id,
            name: name,
            advertisedName: advertisedName,
            zone: zone == .grille ? .custom : zone,
            side: side ?? KitSide.default(for: zone == .grille ? .custom : zone),
            modelId: modelId,
            power: power,
            color: color,
            brightness: brightness,
            effectId: effectId,
            effectSpeed: effectSpeed,
            connected: false
        )
    }
}
