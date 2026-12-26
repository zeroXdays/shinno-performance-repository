import CoreBluetooth
import CoreLocation
import SwiftUI
import UIKit

let shinnoRed = Color(red: 196 / 255, green: 18 / 255, blue: 32 / 255)
private let cardFill = LinearGradient(
    colors: [Color(red: 0.13, green: 0.13, blue: 0.15), Color(red: 0.10, green: 0.10, blue: 0.11)],
    startPoint: .top,
    endPoint: .bottom
)

enum AppTab: Hashable {
    case color, modes, scan, devices
}

enum OverlayScreen: Hashable {
    case garage, settings
}

struct ContentView: View {
    @EnvironmentObject var garage: GarageStore
    @Environment(\.scenePhase) private var scenePhase
    @State private var tab: AppTab = .color
    @State private var overlay: OverlayScreen?

    var body: some View {
        if garage.needsSetup {
            FirstRunSetupView(tab: $tab)
                .environmentObject(garage)
        } else {
            appShell
        }
    }

    private var appShell: some View {
        ZStack(alignment: .bottom) {
            Color.black.ignoresSafeArea()
            VStack(spacing: 0) {
                if garage.hub.bluetoothState == .poweredOff
                    || garage.hub.bluetoothState == .unauthorized
                    || garage.hub.bluetoothState == .unsupported
                    || garage.hub.bluetoothState == .waiting
                {
                    BluetoothBanner(state: garage.hub.bluetoothState) {
                        garage.hub.requestBluetoothAccess()
                    }
                }
                if let error = garage.lastError {
                    Button { garage.lastError = nil } label: {
                        Text(error)
                            .font(.footnote)
                            .foregroundStyle(.white)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 8)
                            .background(shinnoRed.opacity(0.35))
                    }
                    .buttonStyle(.plain)
                }

                Group {
                    switch tab {
                    case .color:
                        ColorScreen(tab: $tab, overlay: $overlay)
                    case .modes:
                        ModesScreen(tab: $tab)
                    case .scan:
                        ScanScreen()
                    case .devices:
                        DevicesScreen(tab: $tab)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .padding(.bottom, 86)

            ShinnoTabBar(tab: $tab)
        }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { dismissKeyboard() }
            }
        }
        .preferredColorScheme(.dark)
        .fullScreenCover(item: $overlay) { screen in
            switch screen {
            case .garage:
                GarageScreen(overlay: $overlay)
                    .environmentObject(garage)
            case .settings:
                SettingsView()
                    .environmentObject(garage)
            }
        }
        .onAppear {
            garage.resumeAutoConnect()
            if case .all = garage.target, garage.settings.car.kitZones.contains(.emblem) {
                garage.target = .zone(.emblem)
            }
            SpeedDriveMonitor.shared.sync(garage: garage)
            DayScheduleMonitor.shared.sync(garage: garage)
        }
        .onChange(of: tab) { _, _ in
            garage.hub.startScan()
        }
        .onChange(of: garage.settings.speedDrive) { _, _ in
            SpeedDriveMonitor.shared.sync(garage: garage)
            DayScheduleMonitor.shared.sync(garage: garage)
        }
        .onChange(of: garage.settings.speedDriveConfig) { _, _ in
            SpeedDriveMonitor.shared.sync(garage: garage)
        }
        .onChange(of: garage.settings.daySchedule) { _, _ in
            DayScheduleMonitor.shared.sync(garage: garage)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                garage.resumeAutoConnect()
                SpeedDriveMonitor.shared.sync(garage: garage)
                DayScheduleMonitor.shared.sync(garage: garage)
            } else {
                SpeedDriveMonitor.shared.continueInBackground(garage: garage)
                DayScheduleMonitor.shared.refresh()
                if garage.settings.autoConnect {
                    garage.restoreConnections()
                }
            }
        }
    }
}

struct TypedNumberField: View {
    var value: Int
    var range: ClosedRange<Int>
    var suffix: String = ""
    var onCommit: (Int) -> Void
    @State private var draft = ""
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 2) {
            TextField("", text: $draft)
                .keyboardType(.numberPad)
                .multilineTextAlignment(.trailing)
                .font(.system(size: 14, weight: .semibold).monospacedDigit())
                .frame(width: 44)
                .focused($focused)
                .onSubmit(commit)
            if !suffix.isEmpty {
                Text(suffix)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.62))
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(Color.white.opacity(0.08), in: Capsule())
        .onAppear { draft = "\(value)" }
        .onChange(of: value) { _, next in
            if !focused { draft = "\(next)" }
        }
        .onChange(of: focused) { _, isFocused in
            if !isFocused { commit() }
        }
    }

    private func commit() {
        let parsed = Int(draft.filter(\.isNumber)) ?? value
        let clamped = min(range.upperBound, max(range.lowerBound, parsed))
        draft = "\(clamped)"
        if clamped != value { onCommit(clamped) }
    }
}

private func dismissKeyboard() {
    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
}

@MainActor
private func noteManualLightChange() {
    SpeedDriveMonitor.shared.noteManualChange()
    DayScheduleMonitor.shared.noteManualChange()
}

struct LightTargetPicker: View {
    @EnvironmentObject var garage: GarageStore

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Changing")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.55))
                Spacer()
                Text(garage.target.title)
                    .font(.system(size: 12, weight: .semibold))
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    targetChip("All", selected: garage.target == .all) { garage.target = .all }
                    ForEach(garage.settings.car.kitZones) { zone in
                        targetChip(zone.title, selected: garage.target.zone == zone) {
                            garage.target = .zone(zone)
                        }
                    }
                }
            }
            if let zone = garage.target.zone, zone == .mirrors || zone == .bumper {
                if garage.hasSplitSides(zone) {
                    HStack(spacing: 6) {
                        targetChip("Both sides", selected: garage.target == .zone(zone)) {
                            garage.target = .zone(zone)
                        }
                        targetChip("Left", selected: garage.target == .side(zone, .left)) {
                            garage.target = .side(zone, .left)
                        }
                        targetChip("Right", selected: garage.target == .side(zone, .right)) {
                            garage.target = .side(zone, .right)
                        }
                    }
                } else {
                    Text("One kit runs both sides.")
                        .font(.system(size: 12))
                        .foregroundStyle(Color.white.opacity(0.5))
                }
            }
        }
    }

    private func targetChip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .foregroundStyle(selected ? Color.white : Color.white.opacity(0.65))
                .background(selected ? shinnoRed : Color.white.opacity(0.08), in: Capsule())
        }
        .buttonStyle(.plain)
    }
}

extension OverlayScreen: Identifiable {
    var id: String {
        switch self {
        case .garage: return "garage"
        case .settings: return "settings"
        }
    }
}

struct ShinnoHeader: View {
    @EnvironmentObject var garage: GarageStore
    var subtitle: String
    var trailing: HeaderTrailing = .none
    var onCar: (() -> Void)?
    var onSettings: (() -> Void)?

    enum HeaderTrailing {
        case none
        case carAndSettings
        case connected
        case activeCar
    }

    var body: some View {
        HStack(spacing: 10) {
            HStack(spacing: 10) {
                Image("ShinnoLogo")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 28, height: 28)
                    .padding(4)
                    .background(
                        LinearGradient(colors: [Color(white: 0.18), Color(white: 0.07)], startPoint: .top, endPoint: .bottom),
                        in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(Color.white.opacity(0.14), lineWidth: 1)
                    )
                VStack(alignment: .leading, spacing: 1) {
                    Text("SHINNO")
                        .font(.system(size: 17, weight: .heavy))
                        .tracking(1)
                    Text(subtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(Color.white.opacity(0.62))
                }
            }
            Spacer(minLength: 8)
            switch trailing {
            case .none:
                EmptyView()
            case .carAndSettings:
                Button { onCar?() } label: {
                    Text("\(garage.settings.car.title) ›")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.78))
                        .padding(.horizontal, 11)
                        .padding(.vertical, 7)
                        .background(Color(white: 0.12), in: Capsule())
                        .overlay(Capsule().stroke(Color.white.opacity(0.08), lineWidth: 1))
                }
                .buttonStyle(.plain)
                Button { onSettings?() } label: {
                    Image(systemName: "gearshape")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(.white)
                        .frame(width: 36, height: 36)
                        .background(Color(white: 0.12), in: Circle())
                        .overlay(Circle().stroke(Color.white.opacity(0.08), lineWidth: 1))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Settings")
            case .connected:
                HStack(spacing: 6) {
                    Circle()
                        .fill(garage.controllers.contains(where: \.connected) ? Color(red: 0.20, green: 0.78, blue: 0.35) : Color.white.opacity(0.3))
                        .frame(width: 7, height: 7)
                    Text(garage.controllers.contains(where: \.connected) ? "Connected" : "Not connected")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.7))
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 7)
                .background(Color(white: 0.12), in: Capsule())
            case .activeCar:
                Text("Active · \(garage.settings.car.title)")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.7))
                    .padding(.horizontal, 11)
                    .padding(.vertical, 7)
                    .background(Color(white: 0.12), in: Capsule())
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 6)
        .padding(.bottom, 12)
    }
}

private struct ShinnoTabBar: View {
    @Binding var tab: AppTab

    var body: some View {
        HStack(spacing: 0) {
            tabButton(.color, "Color", "smallcircle.filled.circle")
            tabButton(.modes, "Modes", "eye")
            tabButton(.scan, "Scan", "dot.radiowaves.left.and.right")
            tabButton(.devices, "Devices", "square.grid.2x2")
        }
        .padding(.horizontal, 8)
        .padding(.top, 8)
        .padding(.bottom, 10)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .stroke(Color.white.opacity(0.08), lineWidth: 1)
        )
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
    }

    private func tabButton(_ value: AppTab, _ title: String, _ icon: String) -> some View {
        let on = tab == value
        return Button { tab = value } label: {
            VStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .semibold))
                    .frame(width: 36, height: 28)
                    .background(on ? Color.white.opacity(0.16) : Color.clear, in: Capsule())
                Text(title)
                    .font(.system(size: 10, weight: .semibold))
            }
            .foregroundStyle(on ? Color.white : Color.white.opacity(0.45))
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
    }
}

struct BluetoothBanner: View {
    var state: BluetoothState
    var onAllow: (() -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(state.title)
                .font(.subheadline.weight(.semibold))
            Text(state.detail)
                .font(.footnote)
                .foregroundStyle(.secondary)
            if state == .waiting {
                Button("Allow Bluetooth") { onAllow?() }
                    .buttonStyle(.borderedProminent)
                    .tint(shinnoRed)
            } else if state == .poweredOff || state == .unauthorized {
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(shinnoRed)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Color.white.opacity(0.08))
    }
}

struct ColorScreen: View {
    @EnvironmentObject var garage: GarageStore
    @ObservedObject private var speedDrive = SpeedDriveMonitor.shared
    @ObservedObject private var daySchedule = DayScheduleMonitor.shared
    @Binding var tab: AppTab
    @Binding var overlay: OverlayScreen?

    private var live: PairedController? { garage.selected.first ?? garage.controllers.first }
    private var powerOn: Bool { garage.selected.isEmpty ? false : garage.selected.allSatisfy(\.power) }
    private var zoneTitle: String { garage.target.title }
    private var zoneMeta: String {
        let car = garage.settings.car.title
        if garage.settings.car == .g37 { return "\(car) · emblem only" }
        let count = garage.selected.count
        if count <= 1 { return "\(car) · 1 controller" }
        return "\(car) · \(count) controllers"
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 12) {
                ShinnoHeader(
                    subtitle: "Sync",
                    trailing: .carAndSettings,
                    onCar: { overlay = .garage },
                    onSettings: { overlay = .settings }
                )

                if garage.settings.speedDrive {
                    HStack {
                        Text(speedDrive.statusLine)
                            .font(.system(size: 13, weight: .semibold))
                            .lineLimit(1)
                        Spacer(minLength: 8)
                        Text(speedDrive.mphLabel)
                            .font(.system(size: 13, weight: .bold).monospacedDigit())
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .background(shinnoRed.opacity(0.16), in: Capsule())
                    .overlay(Capsule().stroke(shinnoRed.opacity(0.55), lineWidth: 1))
                    .padding(.horizontal, 16)
                }

                if garage.settings.daySchedule.enabled, !daySchedule.statusLine.isEmpty {
                    Text(daySchedule.statusLine)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.75))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 16)
                }

                VehicleStageView()
                    .environmentObject(garage)
                    .padding(.horizontal, 16)

                LightTargetPicker()
                    .environmentObject(garage)
                    .padding(.horizontal, 16)

                if garage.controllers.isEmpty {
                    Button { tab = .scan } label: {
                        Text("Add kits on Scan to control the lights.")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, 16)
                }

                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text(zoneTitle)
                            .font(.system(size: 15, weight: .semibold))
                        Spacer()
                        Text(zoneMeta)
                            .font(.system(size: 12))
                            .foregroundStyle(Color.white.opacity(0.62))
                    }
                    Button {
                        noteManualLightChange()
                        garage.setPower(!powerOn)
                    } label: {
                        Image(systemName: "power")
                            .font(.system(size: 22, weight: .semibold))
                            .foregroundStyle(powerOn ? Color(red: 1, green: 0.42, blue: 0.46) : Color.white.opacity(0.45))
                            .frame(width: 64, height: 64)
                            .background(
                                RadialGradient(colors: [Color(red: 0.23, green: 0.08, blue: 0.09), Color(red: 0.08, green: 0.03, blue: 0.04)], center: .top, startRadius: 4, endRadius: 40),
                                in: Circle()
                            )
                            .overlay(Circle().stroke(shinnoRed.opacity(powerOn ? 0.7 : 0.25), lineWidth: 1))
                            .shadow(color: powerOn ? shinnoRed.opacity(0.35) : .clear, radius: 16)
                    }
                    .buttonStyle(.plain)
                    .frame(maxWidth: .infinity)
                    .disabled(garage.controllers.isEmpty)
                    .accessibilityLabel(powerOn ? "Turn off" : "Turn on")

                    HStack {
                        Text("Brightness")
                            .font(.system(size: 14, weight: .semibold))
                        Spacer()
                        TypedNumberField(value: live?.brightness ?? 50, range: 1...100, suffix: "%") { value in
                            noteManualLightChange()
                            garage.setBrightness(value)
                        }
                    }
                    Slider(
                        value: Binding(
                            get: { Double(live?.brightness ?? 50) },
                            set: {
                                noteManualLightChange()
                                garage.setBrightness(Int($0.rounded()))
                            }
                        ),
                        in: 1...100
                    )
                    .tint(.white)
                    .disabled(garage.controllers.isEmpty)

                    HStack(spacing: 8) {
                        preset(25, "Night")
                        preset(50, "City")
                        preset(75, "Cruise")
                        preset(100, "Max")
                    }
                }
                .padding(16)
                .background(cardFill, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).stroke(Color.white.opacity(0.08), lineWidth: 1))
                .padding(.horizontal, 16)

                VStack(alignment: .leading, spacing: 12) {
                    Text("Color")
                        .font(.system(size: 15, weight: .semibold))
                    ColorWheelView(
                        color: live?.color ?? RGB(r: 196, g: 18, b: 32),
                        onChange: {
                            noteManualLightChange()
                            garage.setColor($0, delivery: .live)
                        },
                        onCommit: {
                            noteManualLightChange()
                            garage.setColor($0, delivery: .commit)
                        }
                    )
                    .disabled(garage.controllers.isEmpty)
                    .opacity(garage.controllers.isEmpty ? 0.45 : 1)
                    Text("Drag to preview · release to set on the kit")
                        .font(.system(size: 11))
                        .foregroundStyle(Color.white.opacity(0.4))
                        .frame(maxWidth: .infinity)
                    HStack(spacing: 8) {
                        ForEach(Self.swatches, id: \.hex) { swatch in
                            Button {
                                noteManualLightChange()
                                garage.setColor(swatch.rgb)
                            } label: {
                                Circle()
                                    .fill(swatch.rgb.color)
                                    .overlay(
                                        Circle().stroke(live?.color == swatch.rgb ? Color.white : Color.white.opacity(0.12), lineWidth: live?.color == swatch.rgb ? 2 : 1)
                                    )
                            }
                            .buttonStyle(.plain)
                            .aspectRatio(1, contentMode: .fit)
                            .accessibilityLabel(swatch.name)
                        }
                    }
                    HexColorField(
                        color: live?.color ?? RGB(r: 196, g: 18, b: 32),
                        onCommit: {
                            noteManualLightChange()
                            garage.setColor($0)
                        }
                    )
                }
                .padding(16)
                .background(cardFill, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).stroke(Color.white.opacity(0.08), lineWidth: 1))
                .padding(.horizontal, 16)
                .padding(.bottom, 12)
            }
        }
        .background(Color.black)
    }

    private func preset(_ percent: Int, _ label: String) -> some View {
        let on = live?.brightness == percent
        return Button {
            noteManualLightChange()
            garage.setBrightness(percent)
        } label: {
            VStack(spacing: 2) {
                Text("\(percent)%")
                    .font(.system(size: 12, weight: .semibold))
                Text(label)
                    .font(.system(size: 9, weight: .medium))
                    .opacity(0.75)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .foregroundStyle(on ? Color.black : Color.white.opacity(0.7))
            .background(on ? Color.white : Color(white: 0.16), in: Capsule())
        }
        .buttonStyle(.plain)
        .disabled(garage.controllers.isEmpty)
    }

    private static let swatches: [(name: String, hex: String, rgb: RGB)] = [
        ("Shinno red", "#C41220", RGB(r: 196, g: 18, b: 32)),
        ("Warm white", "#FFF8F0", RGB(r: 255, g: 248, b: 240)),
        ("Ice", "#28D2FF", RGB(r: 40, g: 210, b: 255)),
        ("Amber", "#FF961E", RGB(r: 255, g: 150, b: 30)),
        ("Violet", "#9628FF", RGB(r: 150, g: 40, b: 255)),
        ("Green", "#2ECC71", RGB(r: 46, g: 204, b: 113)),
        ("Pink", "#FF4FA3", RGB(r: 255, g: 79, b: 163)),
        ("Blue", "#2F6BFF", RGB(r: 47, g: 107, b: 255)),
    ]
}

private enum ModesBrowser: Hashable {
    case paths
    case group(EffectGroup)
}

struct ModesScreen: View {
    @EnvironmentObject var garage: GarageStore
    @Binding var tab: AppTab
    @State private var browser: ModesBrowser = .group(.run)
    @State private var query = ""

    private static let pathColors: [(name: String, hex: String, rgb: RGB)] = [
        ("Shinno red", "#C41220", RGB(r: 196, g: 18, b: 32)),
        ("Warm white", "#FFF8F0", RGB(r: 255, g: 248, b: 240)),
        ("Ice", "#28D2FF", RGB(r: 40, g: 210, b: 255)),
        ("Amber", "#FF961E", RGB(r: 255, g: 150, b: 30)),
        ("Violet", "#9628FF", RGB(r: 150, g: 40, b: 255)),
        ("Green", "#2ECC71", RGB(r: 46, g: 204, b: 113)),
    ]

    private var effectCar: CarKind {
        if garage.controllers.contains(where: { ElkProtocol.isLeddmxName($0.advertisedName) }) {
            return .g37
        }
        return garage.settings.car
    }

    private var pathsEnabled: Bool { garage.settings.car.supportsZonePaths }

    private var items: [LedEffect] {
        let catalog = EffectsCatalog.effects(for: effectCar)
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !q.isEmpty { return catalog.filter { $0.name.lowercased().contains(q) } }
        if case .group(let group) = browser { return EffectsCatalog.inGroup(group, car: effectCar) }
        return []
    }

    private var live: PairedController? { garage.selected.first ?? garage.controllers.first }
    private var activePath: ZonePath? {
        guard pathsEnabled else { return nil }
        return ZonePaths.named(garage.activePathId ?? "", for: garage.settings.car)
    }
    private var speed: Int {
        garage.activePathId == nil ? (live?.effectSpeed ?? 50) : garage.pathSpeed
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 12) {
                ShinnoHeader(subtitle: "Modes", trailing: .connected)

                LightTargetPicker()
                    .environmentObject(garage)
                    .padding(.horizontal, 16)

                nowPlaying
                    .padding(.horizontal, 16)

                TextField("Search modes", text: $query)
                    .textInputAutocapitalization(.never)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 11)
                    .background(Color(white: 0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color.white.opacity(0.08), lineWidth: 1))
                    .padding(.horizontal, 16)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        if pathsEnabled {
                            chip("Paths", selected: query.isEmpty && browser == .paths) {
                                browser = .paths
                                query = ""
                            }
                        }
                        ForEach(EffectGroup.allCases) { group in
                            chip(group.title, selected: query.isEmpty && browser == .group(group)) {
                                browser = .group(group)
                                query = ""
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                }

                if pathsEnabled && browser == .paths && query.isEmpty {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                        ForEach(ZonePaths.forCar(garage.settings.car)) { path in
                            pathTile(path)
                        }
                    }
                    .padding(.horizontal, 16)
                } else if items.isEmpty {
                    Text("No modes match that search.")
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 24)
                } else {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                        ForEach(items) { effect in
                            modeTile(effect)
                        }
                    }
                    .padding(.horizontal, 16)
                }
            }
            .padding(.bottom, 16)
        }
        .background(Color.black)
        .onAppear { syncBrowser() }
        .onChange(of: garage.settings.car) { _, _ in syncBrowser() }
    }

    private var nowPlaying: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Group {
                    if let path = activePath {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(Color.black)
                            .overlay(
                                VStack(spacing: 4) {
                                    ForEach(0..<3, id: \.self) { _ in
                                        Capsule().fill(shinnoRed).frame(height: 4)
                                    }
                                }
                                .padding(14)
                            )
                            .accessibilityLabel(path.name)
                    } else if let effect = currentEffect {
                        ModeGlyphView(effect: effect, speed: speed, animate: true, active: true, showsLegend: true, compact: true)
                            .padding(8)
                            .background(Color.black, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    } else {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(Color.black)
                            .overlay(Text("Pick a mode").font(.caption2).foregroundStyle(.secondary))
                    }
                }
                .frame(width: 72, height: 72)
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Color.white.opacity(0.08), lineWidth: 1))

                VStack(alignment: .leading, spacing: 3) {
                    Text(activePath?.name ?? currentEffect?.name ?? "No mode selected")
                        .font(.system(size: 14, weight: .semibold))
                    Text(garage.activePathId == nil ? "Changing \(garage.target.title)" : "Path runs across the car")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.55))
                    Text(activePath?.blurb ?? currentEffect.map { EffectsCatalog.summary(for: $0) } ?? "Choose a mode below")
                        .font(.system(size: 12))
                        .foregroundStyle(Color.white.opacity(0.62))
                        .lineLimit(2)
                }
                Spacer(minLength: 0)
            }

            if activePath != nil || browser == .paths {
                HStack(spacing: 8) {
                    ForEach(Self.pathColors, id: \.hex) { swatch in
                        Button {
                            noteManualLightChange()
                            garage.setPathColor(swatch.rgb)
                        } label: {
                            Circle()
                                .fill(swatch.rgb.color)
                                .frame(width: 22, height: 22)
                                .overlay(Circle().stroke(garage.pathDisplayColor == swatch.rgb ? Color.white : Color.clear, lineWidth: 2))
                        }
                        .buttonStyle(.plain)
                    }
                }
                HexColorField(color: garage.pathDisplayColor) { rgb in
                    noteManualLightChange()
                    garage.setPathColor(rgb)
                }
            }

            if activePath != nil {
                HStack(spacing: 6) {
                    ForEach(garage.settings.car.kitZones) { zone in
                        Text(zone.title.uppercased())
                            .font(.system(size: 10, weight: .bold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .foregroundStyle(garage.activePathZones.contains(zone) ? Color.white : Color.white.opacity(0.4))
                            .background(garage.activePathZones.contains(zone) ? shinnoRed.opacity(0.35) : Color.white.opacity(0.06), in: Capsule())
                    }
                }
            }

            HStack {
                Text("Speed")
                    .font(.system(size: 14, weight: .semibold))
                Spacer()
                TypedNumberField(value: speed, range: 0...100) { value in
                    noteManualLightChange()
                    if garage.activePathId != nil || browser == .paths {
                        garage.pathSpeed = value
                    } else {
                        garage.setEffectSpeed(value)
                    }
                }
            }
            Slider(
                value: Binding(
                    get: { Double(speed) },
                    set: { value in
                        noteManualLightChange()
                        if garage.activePathId != nil || browser == .paths {
                            garage.pathSpeed = Int(value.rounded())
                        } else {
                            garage.setEffectSpeed(Int(value.rounded()))
                        }
                    }
                ),
                in: 0...100
            )
            .tint(.white)
            HStack {
                Text("SLOW")
                Spacer()
                Text("Type a speed from 0 to 100")
                Spacer()
                Text("FAST")
            }
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(Color.white.opacity(0.4))
        }
        .padding(16)
        .background(cardFill, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).stroke(Color.white.opacity(0.08), lineWidth: 1))
    }

    private var currentEffect: LedEffect? {
        guard garage.activePathId == nil, let id = live?.effectId else { return nil }
        return EffectsCatalog.effects(for: effectCar).first { $0.id == id }
    }

    private func modeTile(_ effect: LedEffect) -> some View {
        let selected = live?.effectId == effect.id && garage.activePathId == nil
        return Button {
            guard !garage.controllers.isEmpty else {
                tab = .scan
                return
            }
            noteManualLightChange()
            garage.setEffect(effect.id)
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                ModeGlyphView(effect: effect, speed: speed, animate: true, active: selected, showsLegend: true, compact: true)
                    .frame(maxWidth: .infinity)
                    .frame(height: 54)
                Text(effect.name)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Text(EffectsCatalog.summary(for: effect))
                    .font(.system(size: 10))
                    .foregroundStyle(Color.white.opacity(0.55))
                    .lineLimit(2)
            }
            .padding(8)
            .frame(maxWidth: .infinity, minHeight: 118, alignment: .topLeading)
            .background(Color(white: 0.09), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(selected ? shinnoRed : Color.white.opacity(0.08), lineWidth: selected ? 1.5 : 1)
            )
        }
        .buttonStyle(.plain)
    }

    private func pathTile(_ path: ZonePath) -> some View {
        let locked = !garage.controllers.isEmpty && !garage.canRunPath(path)
        let note = garage.pathAvailabilityNote(path)
        let selected = garage.activePathId == path.id
        return Button {
            guard !locked else { return }
            guard !garage.controllers.isEmpty else {
                tab = .scan
                return
            }
            noteManualLightChange()
            if garage.activePathId == path.id {
                garage.stopPath()
            } else {
                garage.startPath(path.id)
            }
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                Text(path.name)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
                Text(path.blurb)
                    .font(.system(size: 11))
                    .foregroundStyle(Color.white.opacity(0.58))
                    .lineLimit(2)
                if let note {
                    Text(note)
                        .font(.system(size: 10, weight: .semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.white.opacity(0.08), in: Capsule())
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, minHeight: 92, alignment: .topLeading)
            .background(Color(white: 0.09), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(selected ? shinnoRed : Color.white.opacity(0.08), lineWidth: selected ? 1.5 : 1)
            )
            .opacity(locked ? 0.55 : 1)
        }
        .buttonStyle(.plain)
        .disabled(locked)
    }

    private func chip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .foregroundStyle(selected ? Color.white : Color.white.opacity(0.62))
                .background(selected ? shinnoRed : Color(white: 0.16), in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private func syncBrowser() {
        if !pathsEnabled, browser == .paths {
            browser = .group(.run)
            query = ""
            garage.stopPath()
        }
    }
}

struct FirstRunSetupView: View {
    @EnvironmentObject var garage: GarageStore
    @Binding var tab: AppTab
    @State private var step = 0
    @State private var car: CarKind = .q50
    @State private var zones: Set<ZoneKind> = [.emblem, .mirrors, .bumper]
    @State private var splitZones: Set<ZoneKind> = []

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("SHINNO")
                .font(.system(size: 13, weight: .heavy))
                .tracking(1.4)
                .foregroundStyle(Color.white.opacity(0.55))
            Text(step == 0 ? "Which car is this?" : "Which kits do you have?")
                .font(.system(size: 28, weight: .bold))
            Text(step == 0 ? "Scan uses this car’s kits." : "Scan looks for the kits you pick.")
                .font(.system(size: 14))
                .foregroundStyle(Color.white.opacity(0.6))

            if step == 0 {
                ForEach(CarKind.allCases) { option in
                    Button {
                        guard option.enabled else { return }
                        car = option
                        zones = option == .g37 ? [.emblem] : [.emblem, .mirrors, .bumper]
                        splitZones = []
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(option.title)
                                    .font(.system(size: 16, weight: .semibold))
                                Text(option.enabled ? carDetail(option) : "Coming soon")
                                    .font(.system(size: 12))
                                    .foregroundStyle(Color.white.opacity(0.55))
                            }
                            Spacer()
                            if car == option {
                                Image(systemName: "checkmark")
                            }
                        }
                        .padding(14)
                        .background(Color(white: 0.11), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .stroke(car == option ? shinnoRed.opacity(0.8) : Color.clear, lineWidth: 1)
                        )
                        .opacity(option.enabled ? 1 : 0.45)
                    }
                    .buttonStyle(.plain)
                    .disabled(!option.enabled)
                }
            } else {
                ForEach(car.kitZones) { zone in
                    VStack(alignment: .leading, spacing: 8) {
                        Button {
                            if zones.contains(zone) {
                                zones.remove(zone)
                                splitZones.remove(zone)
                            } else {
                                zones.insert(zone)
                            }
                        } label: {
                            HStack {
                                Text(zone.title)
                                    .font(.system(size: 16, weight: .semibold))
                                Spacer()
                                Image(systemName: zones.contains(zone) ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(zones.contains(zone) ? shinnoRed : Color.white.opacity(0.35))
                            }
                        }
                        .buttonStyle(.plain)
                        if zones.contains(zone), zone == .mirrors || zone == .bumper {
                            HStack(spacing: 8) {
                                splitChip("One kit, both sides", on: !splitZones.contains(zone)) {
                                    splitZones.remove(zone)
                                }
                                splitChip("Left and Right", on: splitZones.contains(zone)) {
                                    splitZones.insert(zone)
                                }
                            }
                        }
                    }
                    .padding(14)
                    .background(Color(white: 0.11), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
            }

            Spacer()
            Button(step == 0 ? "Continue" : "Scan for these kits") {
                if step == 0 {
                    step = 1
                } else {
                    let plan = KitPlan(
                        zones: car.kitZones.filter { zones.contains($0) },
                        splitZones: car.kitZones.filter { splitZones.contains($0) && zones.contains($0) }
                    )
                    garage.finishSetup(car: car, plan: plan)
                    tab = .scan
                    Task { @MainActor in
                        garage.hub.requestBluetoothAccess()
                        garage.hub.startScan()
                    }
                }
            }
            .font(.system(size: 16, weight: .bold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(canContinue ? shinnoRed : Color.white.opacity(0.12), in: Capsule())
            .disabled(!canContinue)
            HStack {
                if step == 1 {
                    Button("Back") { step = 0 }
                        .font(.system(size: 14, weight: .semibold))
                        .frame(maxWidth: .infinity)
                }
                Button("Skip") {
                    garage.finishSetup(car: car, plan: KitPlan())
                    tab = .scan
                    Task { @MainActor in
                        garage.hub.requestBluetoothAccess()
                        garage.hub.startScan()
                    }
                }
                .font(.system(size: 14, weight: .semibold))
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.plain)
            .foregroundStyle(Color.white.opacity(0.7))
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color.black.ignoresSafeArea())
        .preferredColorScheme(.dark)
    }

    private var canContinue: Bool {
        step == 0 ? car.enabled : !zones.isEmpty
    }

    private func carDetail(_ car: CarKind) -> String {
        car == .g37 ? "Emblem kit" : "Emblem, mirrors, and bumper"
    }

    private func splitChip(_ title: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .font(.system(size: 12, weight: .semibold))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .foregroundStyle(on ? Color.white : Color.white.opacity(0.65))
            .background(on ? shinnoRed : Color.white.opacity(0.08), in: Capsule())
            .buttonStyle(.plain)
    }
}

struct ScanScreen: View {
    @EnvironmentObject var garage: GarageStore

    private var unpaired: [CBPeripheralLite] {
        garage.hub.discovered
            .filter { peripheral in
                let name = garage.hub.displayName(for: peripheral.identifier)
                guard ElkProtocol.controllable(for: garage.settings.car, name: name) else { return false }
                return !garage.controllers.contains { $0.id == peripheral.identifier }
            }
            .map { CBPeripheralLite(id: $0.identifier, name: garage.hub.displayName(for: $0.identifier)) }
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 12) {
                ShinnoHeader(subtitle: "Scan · \(garage.settings.car.title)")
                Button {
                    garage.hub.requestBluetoothAccess()
                    garage.hub.startScan()
                } label: {
                    Text("Add a device")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(shinnoRed, in: Capsule())
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 16)

                HStack(spacing: 8) {
                    Circle()
                        .fill(garage.hub.scanning ? Color(red: 0.20, green: 0.78, blue: 0.35) : Color.white.opacity(0.3))
                        .frame(width: 7, height: 7)
                    Text(garage.hub.scanning
                         ? garage.settings.kitPlan.scanHint(for: garage.settings.car)
                         : "Bluetooth must be on. Nearby Shinno kits will appear below.")
                        .font(.system(size: 12))
                        .foregroundStyle(Color.white.opacity(0.55))
                }
                .padding(.horizontal, 16)

                VStack(spacing: 0) {
                    if unpaired.isEmpty {
                        Text(garage.hub.bluetoothState == .poweredOn
                             ? garage.settings.kitPlan.scanHint(for: garage.settings.car)
                             : garage.hub.bluetoothState.detail)
                            .font(.system(size: 13))
                            .foregroundStyle(Color.white.opacity(0.6))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(16)
                    }
                    ForEach(unpaired) { item in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.name)
                                    .font(.system(size: 14, weight: .semibold))
                                Text("Nearby · \(garage.settings.car.title)")
                                    .font(.system(size: 12))
                                    .foregroundStyle(Color.white.opacity(0.55))
                            }
                            Spacer()
                            Button("Add") {
                                if let peripheral = garage.hub.discovered.first(where: { $0.identifier == item.id }) {
                                    Task { await garage.pair(peripheral) }
                                }
                            }
                            .font(.system(size: 13, weight: .semibold))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 7)
                            .background(Color.white, in: Capsule())
                            .foregroundStyle(.black)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                    }
                    ForEach(garage.controllers) { controller in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(controller.name)
                                    .font(.system(size: 14, weight: .semibold))
                                Text(controller.advertisedName)
                                    .font(.system(size: 12))
                                    .foregroundStyle(Color.white.opacity(0.55))
                            }
                            Spacer()
                            Text(controller.connected ? "Added" : "Saved")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(Color.white.opacity(0.45))
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                    }
                }
                .background(cardFill, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).stroke(Color.white.opacity(0.08), lineWidth: 1))
                .padding(.horizontal, 16)
            }
        }
        .background(Color.black)
        .onAppear {
            garage.hub.requestBluetoothAccess()
            garage.hub.startScan()
        }
        .task {
            while !Task.isCancelled {
                // startScan leaves a live scan alone and only resumes one that iOS stopped.
                if garage.hub.bluetoothState == .poweredOn {
                    garage.hub.startScan()
                }
                garage.hub.pruneStaleDiscoveries()
                try? await Task.sleep(nanoseconds: 2_000_000_000)
            }
        }
    }
}

struct CBPeripheralLite: Identifiable {
    let id: UUID
    let name: String
}

struct DevicesScreen: View {
    @EnvironmentObject var garage: GarageStore
    @Binding var tab: AppTab

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 12) {
                ShinnoHeader(subtitle: "Devices", trailing: .activeCar)
                Text(topology)
                    .font(.system(size: 12))
                    .foregroundStyle(Color.white.opacity(0.55))
                    .padding(.horizontal, 16)

                HStack(spacing: 8) {
                    setupChip("1 controller", selected: !anyDual)
                    setupChip("2 controllers", selected: anyDual)
                }
                .padding(.horizontal, 16)

                HStack(spacing: 8) {
                    Button("Go to Scan") { tab = .scan }
                        .frame(maxWidth: .infinity)
                    Button("Clear all", role: .destructive) { garage.forgetAll() }
                        .frame(maxWidth: .infinity)
                        .disabled(garage.controllers.isEmpty)
                }
                .font(.system(size: 13, weight: .semibold))
                .buttonStyle(.plain)
                .padding(.vertical, 11)
                .background(Color.white.opacity(0.06), in: Capsule())
                .padding(.horizontal, 16)

                if garage.controllers.isEmpty {
                    Text("Scan to add the lighting devices on your car.")
                        .font(.system(size: 13))
                        .foregroundStyle(Color.white.opacity(0.6))
                        .padding(.horizontal, 16)
                }

                ForEach(garage.controllers) { controller in
                    deviceCard(controller)
                        .padding(.horizontal, 16)
                }
            }
            .padding(.bottom, 16)
        }
        .background(Color.black)
    }

    private var anyDual: Bool {
        garage.settings.car.kitZones.contains { garage.controllers(in: $0).count >= 2 }
    }

    private var topology: String {
        garage.settings.car.kitZones.map { zone in
            let kits = garage.controllers(in: zone)
            if zone == .emblem {
                return "Emblem: \(kits.isEmpty ? "none" : garage.controllerCountLabel(for: zone))"
            }
            if kits.count >= 2 {
                return "\(zone.title): 2 controllers (Left + Right)"
            }
            return "\(zone.title): \(kits.isEmpty ? "none" : "1 controller (both sides)")"
        }.joined(separator: " · ")
    }

    private func setupChip(_ title: String, selected: Bool) -> some View {
        Text(title)
            .font(.system(size: 13, weight: .semibold))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .foregroundStyle(selected ? Color.black : Color.white.opacity(0.7))
            .background(selected ? Color.white : Color(white: 0.14), in: Capsule())
    }

    private func deviceCard(_ controller: PairedController) -> some View {
        let peers = garage.controllers(in: controller.zone)
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Circle()
                    .fill(controller.connected ? Color(red: 0.20, green: 0.78, blue: 0.35) : Color.white.opacity(0.25))
                    .frame(width: 8, height: 8)
                Text(controller.name)
                    .font(.system(size: 15, weight: .semibold))
                Spacer()
                Text(garage.controllerCountLabel(for: controller.zone))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.55))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.white.opacity(0.06), in: Capsule())
            }
            TextField("Name", text: Binding(
                get: { controller.name },
                set: { garage.rename(controller.id, $0) }
            ))
            .padding(10)
            .background(Color.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

            HStack(spacing: 6) {
                ForEach(ZoneKind.assignable(for: garage.settings.car)) { zone in
                    Button(zone.title) { garage.setZone(controller.id, zone) }
                        .font(.system(size: 12, weight: .semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .foregroundStyle(controller.zone == zone ? Color.white : Color.white.opacity(0.65))
                        .background(controller.zone == zone ? shinnoRed : Color.white.opacity(0.08), in: Capsule())
                }
            }
            .buttonStyle(.plain)

            if controller.zone == .emblem {
                Text("Center only")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.7))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(Color.black.opacity(0.28), in: Capsule())
            } else if controller.zone == .mirrors || controller.zone == .bumper {
                Text("Side")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.55))
                HStack(spacing: 6) {
                    sideButton(controller, .left, enabled: peers.count >= 2)
                    sideButton(controller, .right, enabled: peers.count >= 2)
                    sideButton(controller, .both, enabled: true)
                }
                Text(sideHelp(controller, peers: peers.count))
                    .font(.system(size: 12))
                    .foregroundStyle(Color.white.opacity(0.55))
            }

            if peers.count >= 2, controller.zone == .mirrors || controller.zone == .bumper {
                Button("Test device") { garage.identifyDevice(controller.id) }
                    .font(.system(size: 12, weight: .semibold))
                    .buttonStyle(.plain)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(Color.white.opacity(0.06), in: Capsule())
            }

            HStack(spacing: 8) {
                Button(controller.connected ? "Disconnect" : "Connect") {
                    if controller.connected {
                        garage.disconnect(controller.id)
                    } else {
                        Task { await garage.connect(controller.id) }
                    }
                }
                .frame(maxWidth: .infinity)
                Button("Remove", role: .destructive) { garage.forget(controller.id) }
                    .frame(maxWidth: .infinity)
            }
            .font(.system(size: 13, weight: .semibold))
            .buttonStyle(.plain)
            .padding(.vertical, 10)
            .background(Color.white.opacity(0.06), in: Capsule())
        }
        .padding(16)
        .background(cardFill, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).stroke(Color.white.opacity(0.08), lineWidth: 1))
    }

    private func sideButton(_ controller: PairedController, _ side: KitSide, enabled: Bool) -> some View {
        let on = controller.side == side || (side == .both && controller.side == .both)
        return Button(side.title) {
            guard enabled else { return }
            garage.setSide(controller.id, side)
        }
        .font(.system(size: 12, weight: .semibold))
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .foregroundStyle(!enabled ? Color.white.opacity(0.28) : (on ? Color.white : Color.white.opacity(0.7)))
        .background(on && enabled ? shinnoRed : Color.white.opacity(0.08), in: Capsule())
        .buttonStyle(.plain)
        .disabled(!enabled)
    }

    private func sideHelp(_ controller: PairedController, peers: Int) -> String {
        if peers < 2 {
            return "One kit runs both sides."
        }
        if controller.side == .left { return "Left" }
        if controller.side == .right { return "Right" }
        return "Both sides"
    }
}

struct GarageScreen: View {
    @EnvironmentObject var garage: GarageStore
    @Binding var overlay: OverlayScreen?

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button { overlay = nil } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 15, weight: .semibold))
                        .frame(width: 36, height: 36)
                        .background(Color(white: 0.12), in: Circle())
                }
                .buttonStyle(.plain)
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            ShinnoHeader(subtitle: "Garage")
            Text("Pick the car you’re working on. Kits stay with that car.")
                .font(.system(size: 13))
                .foregroundStyle(Color.white.opacity(0.55))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
                .padding(.bottom, 12)

            VStack(spacing: 8) {
                ForEach(CarKind.allCases) { car in
                    Button {
                        garage.setCar(car)
                        overlay = nil
                    } label: {
                        HStack(spacing: 12) {
                            Ellipse()
                                .stroke(Color.white.opacity(0.4), lineWidth: 1)
                                .frame(width: 42, height: 24)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(car.title)
                                    .font(.system(size: 15, weight: .semibold))
                                Text(carDetail(car))
                                    .font(.system(size: 12))
                                    .foregroundStyle(Color.white.opacity(0.55))
                            }
                            Spacer()
                            Text(car.enabled ? "\(garage.deviceCount(for: car))" : "—")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(Color.white.opacity(0.6))
                        }
                        .padding(12)
                        .background(Color.black.opacity(0.25), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .stroke(car == garage.settings.car ? shinnoRed.opacity(0.7) : Color.clear, lineWidth: 1)
                        )
                        .opacity(car.enabled ? 1 : 0.5)
                    }
                    .buttonStyle(.plain)
                    .disabled(!car.enabled)
                }
            }
            .padding(12)
            .background(cardFill, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
            .padding(.horizontal, 16)
            Spacer()
        }
        .foregroundStyle(.white)
        .background(Color.black.ignoresSafeArea())
    }

    private func carDetail(_ car: CarKind) -> String {
        if !car.enabled { return "Coming soon" }
        if car == .g37 { return "Emblem only" }
        return "Emblem, mirrors, bumper"
    }
}

@MainActor
final class SpeedDriveMonitor: NSObject, ObservableObject, CLLocationManagerDelegate {
    static let shared = SpeedDriveMonitor()
    @Published var statusLine = "Speed Drive"
    @Published var mphLabel = "— mph"
    private let manager = CLLocationManager()
    private weak var garage: GarageStore?
    private var lastBand = ""
    private var manualHold = false
    private var queueIndex = 0
    private var queueTask: Task<Void, Never>?
    private var lastMph: Double = 0
    private var recentMph: [Double] = []

    /// Schedule changes wait while Speed Drive is actively driving the lights.
    var movingUnderSpeedDrive: Bool {
        garage?.settings.speedDrive == true && lastMph >= 5
    }

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
        manager.activityType = .automotiveNavigation
        manager.pausesLocationUpdatesAutomatically = false
        manager.distanceFilter = kCLDistanceFilterNone
    }

    func noteManualChange() {
        manualHold = true
        queueTask?.cancel()
        queueTask = nil
        statusLine = "Speed Drive · manual"
    }

    /// Resume speed updates without restarting the current band.
    func continueInBackground(garage: GarageStore) {
        self.garage = garage
        guard garage.settings.speedDrive else { return }
        startDriveUpdates()
    }

    func sync(garage: GarageStore) {
        self.garage = garage
        if garage.settings.speedDrive {
            manager.requestWhenInUseAuthorization()
            startDriveUpdates()
            if manualHold {
                statusLine = "Speed Drive · manual"
            } else if lastBand.isEmpty {
                statusLine = "Speed Drive · waiting for speed"
            } else {
                // Band edits should reach the lights without waiting for the next speed sample.
                let band = garage.settings.speedDriveConfig.band(forMph: lastMph, holding: lastBand)
                lastBand = band.id
                queueIndex = min(queueIndex, max(band.queue.count - 1, 0))
                startBand(band)
            }
        } else {
            manager.allowsBackgroundLocationUpdates = false
            manager.showsBackgroundLocationIndicator = false
            manager.stopUpdatingLocation()
            queueTask?.cancel()
            queueTask = nil
            statusLine = "Speed Drive"
            mphLabel = "— mph"
            lastBand = ""
            manualHold = false
            recentMph = []
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in
            guard self.garage?.settings.speedDrive == true else { return }
            self.startDriveUpdates()
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let speed = locations.last?.speed, speed >= 0 else { return }
        let mph = speed * 2.23694
        Task { @MainActor in
            self.apply(mph: mph)
            DayScheduleMonitor.shared.refresh()
        }
    }

    /// Keeps speed updates coming after the app leaves the screen, so a drive can continue with the phone locked.
    private func startDriveUpdates() {
        let status = manager.authorizationStatus
        guard status == .authorizedWhenInUse || status == .authorizedAlways else { return }
        manager.allowsBackgroundLocationUpdates = true
        manager.showsBackgroundLocationIndicator = true
        manager.startUpdatingLocation()
    }

    private func apply(mph: Double) {
        guard let garage, garage.settings.speedDrive else { return }
        recentMph.append(mph)
        if recentMph.count > 3 { recentMph.removeFirst() }
        let smoothed = recentMph.reduce(0, +) / Double(recentMph.count)
        lastMph = smoothed
        let nextMph = "\(Int(smoothed.rounded())) mph"
        if mphLabel != nextMph { mphLabel = nextMph }

        let config = garage.settings.speedDriveConfig
        let band = config.band(forMph: smoothed, holding: lastBand)
        if manualHold, band.id == lastBand || lastBand.isEmpty {
            if statusLine != "Speed Drive · manual" { statusLine = "Speed Drive · manual" }
            return
        }
        let nextStatus = Self.status(for: band, stepIndex: queueIndex, config: config)
        if statusLine != nextStatus { statusLine = nextStatus }
        if band.id != lastBand {
            if config.finishStepFirst, !lastBand.isEmpty, queueTask != nil {
                return
            }
            lastBand = band.id
            manualHold = false
            queueIndex = 0
            startBand(band)
        }
    }

    private static func status(for band: SpeedBand, stepIndex: Int, config: SpeedDriveConfig) -> String {
        if config.loopsQueues, band.queue.count > 1 {
            let step = band.queue[stepIndex % band.queue.count]
            return "Speed Drive · \(band.name) · \(step.title)"
        }
        if config.playsAnimations, let step = band.queue.first {
            return "Speed Drive · \(band.name) · \(step.title)"
        }
        if config.allows(.color) {
            return "Speed Drive · \(band.name) · \(band.colorName)"
        }
        return "Speed Drive · \(band.name)"
    }

    private func startBand(_ band: SpeedBand) {
        guard let garage, !manualHold else { return }
        garage.applySpeedBand(band, stepIndex: queueIndex)
        queueTask?.cancel()
        queueTask = nil
        let looping = garage.settings.speedDriveConfig.loopsQueues && band.queue.count > 1
        guard looping, band.queue.indices.contains(queueIndex) else { return }
        let seconds = max(3, band.queue[queueIndex].seconds)
        queueTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(seconds) * 1_000_000_000)
            guard let self, !Task.isCancelled, let garage = self.garage, !self.manualHold else { return }
            let config = garage.settings.speedDriveConfig
            let live = config.band(forMph: self.lastMph, holding: self.lastBand)
            if live.id != self.lastBand {
                self.lastBand = live.id
                self.manualHold = false
                self.queueIndex = 0
                self.startBand(live)
                return
            }
            guard config.loopsQueues, live.queue.count > 1 else { return }
            self.queueIndex = (self.queueIndex + 1) % live.queue.count
            self.statusLine = Self.status(for: live, stepIndex: self.queueIndex, config: config)
            self.startBand(live)
        }
    }
}

struct HexColorField: View {
    var color: RGB
    var onCommit: (RGB) -> Void
    @State private var draft = ""
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 10) {
            Text("Hex")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Color.white.opacity(0.62))
            TextField("#C41220", text: $draft)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
                .font(.system(size: 14, weight: .semibold, design: .monospaced))
                .focused($focused)
                .onSubmit { commit() }
                .onChange(of: draft) { _, next in
                    guard focused else { return }
                    let compact = next.trimmingCharacters(in: .whitespacesAndNewlines)
                    if compact.count == 6 || compact.count == 7, let parsed = RGB.parse(hex: compact) {
                        onCommit(parsed)
                    }
                }
            Circle()
                .fill(color.color)
                .frame(width: 32, height: 32)
                .overlay(Circle().stroke(Color.white.opacity(0.16), lineWidth: 1))
        }
        .onAppear { draft = color.hex }
        .onChange(of: color) { _, next in
            if RGB.parse(hex: draft) != next {
                draft = next.hex
            }
        }
    }

    private func commit() {
        if let parsed = RGB.parse(hex: draft) {
            onCommit(parsed)
            draft = parsed.hex
        } else {
            draft = color.hex
        }
    }
}

@MainActor
final class DayScheduleMonitor: ObservableObject {
    static let shared = DayScheduleMonitor()
    @Published var statusLine = ""
    private weak var garage: GarageStore?
    private var timer: Timer?
    private var activeId = ""
    private var appliedKey = ""
    private var manualHold = false

    func noteManualChange() {
        guard garage?.settings.daySchedule.enabled == true else { return }
        manualHold = true
        statusLine = "Schedule · manual until the next time change"
    }

    func sync(garage: GarageStore) {
        self.garage = garage
        timer?.invalidate()
        timer = nil
        appliedKey = ""
        guard garage.settings.daySchedule.enabled else {
            statusLine = ""
            activeId = ""
            manualHold = false
            return
        }
        applyIfNeeded()
        timer = Timer.scheduledTimer(withTimeInterval: 20, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.applyIfNeeded()
            }
        }
    }

    func refresh() {
        applyIfNeeded()
    }

    private func applyIfNeeded() {
        guard let garage, garage.settings.daySchedule.enabled else { return }
        if SpeedDriveMonitor.shared.movingUnderSpeedDrive {
            statusLine = "Schedule waits while Speed Drive is moving"
            return
        }
        guard let period = garage.settings.daySchedule.period(at: Date()) else { return }
        if period.id != activeId {
            activeId = period.id
            manualHold = false
            appliedKey = ""
        }
        if manualHold {
            statusLine = "Schedule · manual until the next time change"
            return
        }
        let key = "\(period.id)-\(period.startMinute)-\(period.power)-\(period.brightness)-\(period.colorName)-\(period.effectName ?? "solid")-\(period.effectSpeed)"
        statusLine = "Schedule · \(period.name) · \(period.startLabel)"
        guard key != appliedKey, !garage.controllers.isEmpty else { return }
        appliedKey = key
        garage.applyDayPeriod(period)
    }
}
