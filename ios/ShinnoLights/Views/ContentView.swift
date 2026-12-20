import CoreBluetooth
import CoreLocation
import SwiftUI
import UIKit

let shinnoRed = Color(red: 196 / 255, green: 18 / 255, blue: 32 / 255)

struct ContentView: View {
    @EnvironmentObject var garage: GarageStore
    @State private var tab: AppTab = .color
    @State private var showSettings = false

    var body: some View {
        // Header sits in the main stack (not safeAreaInset) so Color/Modes
        // stage tiles can never draw underneath the logo bar.
        VStack(spacing: 0) {
            VStack(spacing: 0) {
                ShinnoHeader(showSettings: $showSettings)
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
                    Button {
                        garage.lastError = nil
                    } label: {
                        Text(error)
                            .font(.footnote)
                            .foregroundStyle(.white)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 8)
                            .background(Color.red.opacity(0.35))
                    }
                    .buttonStyle(.plain)
                }
            }
            .background(Color.black)

            TabView(selection: $tab) {
                ColorScreen(tab: $tab)
                    .tabItem { Label("Color", systemImage: "paintpalette.fill") }
                    .tag(AppTab.color)
                ModesScreen(tab: $tab)
                    .tabItem { Label("Modes", systemImage: "sparkles") }
                    .tag(AppTab.modes)
                ScanScreen()
                    .tabItem { Label("Scan", systemImage: "dot.radiowaves.left.and.right") }
                    .tag(AppTab.scan)
                DevicesScreen(tab: $tab)
                    .tabItem { Label("Devices", systemImage: "cpu") }
                    .tag(AppTab.devices)
            }
            .tint(shinnoRed)
        }
        .background(Color.black.ignoresSafeArea())
        .sheet(isPresented: $showSettings) {
            SettingsView()
                .environmentObject(garage)
        }
        .onAppear {
            garage.hub.startScan()
            SpeedDriveMonitor.shared.sync(garage: garage)
        }
        .onChange(of: tab) { _, _ in
            garage.hub.startScan()
        }
        .onChange(of: garage.settings.speedDrive) { _, _ in
            SpeedDriveMonitor.shared.sync(garage: garage)
        }
    }
}

enum AppTab: Hashable {
    case color, modes, scan, devices
}

struct ShinnoHeader: View {
    @EnvironmentObject var garage: GarageStore
    @Binding var showSettings: Bool

    var body: some View {
        HStack(spacing: 12) {
            HStack(spacing: 8) {
                Image("ShinnoLogo")
                    .resizable()
                    .scaledToFit()
                    // Cap width so a mis-scaled asset can never blow past the header on first paint.
                    .frame(height: 28)
                    .frame(maxWidth: 160)
                Text("SYNC")
                    .font(.caption.weight(.semibold))
                    .tracking(2)
                    .foregroundStyle(.white.opacity(0.6))
            }
            Spacer()
            Menu {
                ForEach(CarKind.allCases) { car in
                    let count = garage.deviceCount(for: car)
                    let detail: String = {
                        if !car.enabled { return car.pickerLabel }
                        if count == 0 { return "\(car.title) · empty" }
                        return "\(car.title) · \(count)"
                    }()
                    Button {
                        garage.setCar(car)
                    } label: {
                        HStack {
                            Text(detail)
                            if car == garage.settings.car {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                    .disabled(!car.enabled)
                }
            } label: {
                Label(garage.settings.car.title, systemImage: "car.side.fill")
                    .font(.subheadline)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(.white.opacity(0.08), in: Capsule())
            }
            .accessibilityLabel("Garage · \(garage.settings.car.title)")
            .accessibilityHint("Switch vehicles. Each car keeps its own paired kits.")
            Button {
                showSettings = true
            } label: {
                Image(systemName: "gearshape.fill")
                    .font(.body)
                    .padding(8)
            }
            .accessibilityLabel("Settings")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(Color.black.opacity(0.9))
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
                Button("Allow Bluetooth") {
                    onAllow?()
                }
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

struct EmptyGarageCard: View {
    @Binding var tab: AppTab
    var title: String
    var detail: String

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "dot.radiowaves.left.and.right")
                .font(.largeTitle)
                .foregroundStyle(shinnoRed)
            Text(title)
                .font(.headline)
            Text(detail)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button("Go to Scan") { tab = .scan }
                .buttonStyle(.borderedProminent)
                .tint(shinnoRed)
        }
        .frame(maxWidth: .infinity)
        .padding(24)
    }
}

struct ColorScreen: View {
    @EnvironmentObject var garage: GarageStore
    @ObservedObject private var speedDrive = SpeedDriveMonitor.shared
    @Binding var tab: AppTab

    var live: PairedController? { garage.selected.first }
    var powerOn: Bool {
        garage.selected.isEmpty ? false : garage.selected.allSatisfy(\.power)
    }

    var body: some View {
        VStack(spacing: 0) {
            if garage.settings.speedDrive {
                HStack {
                    Text("Speed Drive")
                        .font(.caption.weight(.semibold))
                    Spacer()
                    Text(speedDrive.label)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(shinnoRed.opacity(0.16), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .padding(.horizontal, 16)
                .padding(.top, 10)
            }

            VehicleStageView()
                .environmentObject(garage)
                .padding(.horizontal, 16)
                .padding(.top, 16)
                .padding(.bottom, 4)

            if garage.controllers.isEmpty {
                EmptyGarageCard(
                    tab: $tab,
                    title: "No devices yet",
                    detail: "Scan to add the lighting devices on your car, then set color here."
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, 16)
            } else {
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 20) {
                        HStack {
                            Menu {
                                Button("All lights") { garage.target = .all }
                                ForEach(ZoneKind.assignable(for: garage.settings.car)) { zone in
                                    Button(zone.title) { garage.target = .zone(zone) }
                                }
                            } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(garage.target.title)
                                        .foregroundStyle(.secondary)
                                    Text("Color")
                                        .font(.title.bold())
                                }
                            }
                            Spacer()
                            Toggle("Power", isOn: Binding(
                                get: { powerOn },
                                set: { garage.setPower($0) }
                            ))
                            .labelsHidden()
                            .tint(shinnoRed)
                            .accessibilityLabel(powerOn ? "Turn off" : "Turn on")
                        }
                        ColorWheelView(
                            color: live?.color ?? RGB(r: 196, g: 18, b: 32),
                            onChange: { garage.setColor($0, delivery: .live) },
                            onCommit: { garage.setColor($0, delivery: .commit) }
                        )
                        // Brightness for solid colours — sits directly under the hex wheel.
                        if live?.effectId == nil {
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Text("Brightness")
                                        .font(.subheadline.weight(.medium))
                                    Spacer()
                                    Text("\(live?.brightness ?? 80)%")
                                        .monospacedDigit()
                                        .foregroundStyle(.secondary)
                                }
                                Slider(
                                    value: Binding(
                                        get: { Double(live?.brightness ?? 80) },
                                        set: {
                                            SpeedDriveMonitor.shared.noteManualChange()
                                            garage.setBrightness(Int($0))
                                        }
                                    ),
                                    in: 1...100
                                )
                                .tint(shinnoRed)
                                HStack(spacing: 8) {
                                    ForEach([25, 50, 75, 100], id: \.self) { preset in
                                        Button {
                                            SpeedDriveMonitor.shared.noteManualChange()
                                            garage.setBrightness(preset)
                                        } label: {
                                            Text("\(preset)%")
                                                .font(.caption.weight(.semibold))
                                                .frame(maxWidth: .infinity)
                                                .padding(.vertical, 8)
                                                .background(
                                                    (live?.brightness == preset ? Color.white : Color.white.opacity(0.08)),
                                                    in: Capsule()
                                                )
                                                .foregroundStyle(live?.brightness == preset ? Color.black : Color.white.opacity(0.8))
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                            .padding(.horizontal, 4)
                        }
                        HexColorField(
                            color: live?.color ?? RGB(r: 196, g: 18, b: 32),
                            onCommit: { garage.setColor($0) }
                        )
                        Text("Drag to preview · release to set on the kit")
                            .font(.caption2)
                            .foregroundStyle(Color.white.opacity(0.4))
                            .frame(maxWidth: .infinity, alignment: .center)
                        HStack(spacing: 8) {
                            ForEach(Self.swatches, id: \.self) { swatch in
                                Button { garage.setColor(swatch) } label: {
                                    Circle()
                                        .fill(swatch.color)
                                        .frame(width: 28, height: 28)
                                        .overlay(
                                            Circle()
                                                .stroke(.white.opacity(live?.color == swatch ? 0.95 : 0.22), lineWidth: live?.color == swatch ? 2 : 1)
                                        )
                                        .shadow(color: live?.color == swatch ? swatch.color.opacity(0.7) : .clear, radius: 6)
                                }
                                .accessibilityLabel("Color swatch")
                            }
                        }
                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                            ForEach(GarageStore.scenes) { scene in
                                Button {
                                    garage.apply(scene)
                                } label: {
                                    VStack(spacing: 6) {
                                        HexCell()
                                            .fill(scene.color.r + scene.color.g + scene.color.b == 0 ? Color.white.opacity(0.12) : scene.color.color)
                                            .frame(width: 22, height: 22)
                                            .overlay(HexCell().stroke(.white.opacity(0.28), lineWidth: 1))
                                        Text(scene.name)
                                            .font(.caption)
                                            .foregroundStyle(.white.opacity(0.85))
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                    .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .stroke(.white.opacity(0.1), lineWidth: 1)
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .padding(16)
                }
            }
        }
        .background(Color.black.ignoresSafeArea())
    }

    private static let swatches: [RGB] = [
        RGB(r: 196, g: 18, b: 32),
        RGB(r: 255, g: 252, b: 245),
        RGB(r: 40, g: 210, b: 255),
        RGB(r: 255, g: 150, b: 30),
        RGB(r: 150, g: 40, b: 255),
        RGB(r: 80, g: 255, b: 90),
        RGB(r: 255, g: 80, b: 160),
        RGB(r: 20, g: 80, b: 255),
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

    /// Prefer the dialect of a linked kit so G37/LEDDMX never shows Lotus ids.
    private var effectCar: CarKind {
        if garage.controllers.contains(where: { ElkProtocol.isLeddmxName($0.advertisedName) }) {
            return .g37
        }
        return garage.settings.car
    }

    private var pathsEnabled: Bool { garage.settings.car.supportsZonePaths }

    var items: [LedEffect] {
        let catalog = EffectsCatalog.effects(for: effectCar)
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !q.isEmpty { return catalog.filter { $0.name.lowercased().contains(q) } }
        if case .group(let group) = browser { return EffectsCatalog.inGroup(group, car: effectCar) }
        return []
    }

    var live: PairedController? { garage.selected.first }
    var activePath: ZonePath? {
        guard pathsEnabled else { return nil }
        return ZonePaths.named(garage.activePathId ?? "", for: garage.settings.car)
    }
    var speed: Int {
        garage.activePathId == nil ? (live?.effectSpeed ?? 50) : garage.pathSpeed
    }
    var hasDevices: Bool { !garage.controllers.isEmpty }

    private func ensureBrowserMatchesCar() {
        if !pathsEnabled, browser == .paths {
            browser = .group(.run)
            query = ""
            garage.stopPath()
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            // Compact stage + now-playing so the mode grid stays above the fold.
            VStack(spacing: 8) {
                VehicleStageView(compact: true)
                    .environmentObject(garage)

                if !hasDevices {
                    HStack(spacing: 8) {
                        Text("Add kits on Scan to run modes.")
                            .font(.caption2)
                            .foregroundStyle(Color.white.opacity(0.55))
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Button("Scan") { tab = .scan }
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(shinnoRed, in: Capsule())
                            .foregroundStyle(.white)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(Color(white: 0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }

                if let path = activePath {
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Zone path · \(path.name)")
                                .font(.caption.weight(.semibold))
                            Text(path.blurb)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 0)
                        Button("Stop") { garage.stopPath() }
                            .font(.caption2.weight(.semibold))
                            .buttonStyle(.bordered)
                    }
                    .padding(10)
                    .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                } else if let effect = EffectsCatalog.effects(for: effectCar).first(where: { $0.id == live?.effectId }),
                          live?.power == true {
                    // Only show now-playing when a mode is actually running — empty box wasted the fold.
                    ModePlayingBar(effect: effect, speed: speed, powered: true)
                }

                HStack(spacing: 10) {
                    Text(garage.activePathId == nil ? "Speed" : "Path")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Color.white.opacity(0.55))
                    Slider(
                        value: Binding(
                            get: { Double(speed) },
                            set: {
                                if pathsEnabled && (garage.activePathId != nil || browser == .paths) {
                                    garage.pathSpeed = Int($0)
                                } else if hasDevices {
                                    garage.setEffectSpeed(Int($0))
                                } else if pathsEnabled {
                                    garage.pathSpeed = Int($0)
                                }
                            }
                        ),
                        in: 0...100
                    )
                    .tint(shinnoRed)
                    .disabled(!hasDevices && garage.activePathId == nil)
                    Text("\(speed)")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(width: 28, alignment: .trailing)
                }

                HStack(spacing: 8) {
                    if browser != .paths {
                        TextField("Search…", text: $query)
                            .textFieldStyle(.roundedBorder)
                            .textInputAutocapitalization(.never)
                            .font(.caption)
                    }
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            if pathsEnabled {
                                modeChip("Paths", selected: query.isEmpty && browser == .paths) {
                                    browser = .paths
                                    query = ""
                                }
                            }
                            ForEach(EffectGroup.allCases) { item in
                                modeChip(item.title, selected: query.isEmpty && browser == .group(item)) {
                                    browser = .group(item)
                                    query = ""
                                }
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 8)
            .padding(.bottom, 4)

            // Mode / path grid fills the remaining viewport.
            Group {
                if pathsEnabled && browser == .paths && query.isEmpty {
                    ScrollView(showsIndicators: false) {
                        LazyVGrid(
                            columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)],
                            spacing: 8
                        ) {
                            ForEach(ZonePaths.forCar(garage.settings.car)) { path in
                                Button {
                                    guard hasDevices else {
                                        tab = .scan
                                        return
                                    }
                                    if garage.activePathId == path.id {
                                        garage.stopPath()
                                    } else {
                                        garage.startPath(path.id)
                                    }
                                } label: {
                                    VStack(alignment: .leading, spacing: 6) {
                                        HexCell()
                                            .fill(path.swatch.color)
                                            .frame(width: 18, height: 18)
                                            .overlay(HexCell().stroke(.white.opacity(0.4), lineWidth: 1))
                                        Text(path.name)
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(.white)
                                            .lineLimit(1)
                                        Text(path.blurb)
                                            .font(.caption2)
                                            .foregroundStyle(Color.white.opacity(0.68))
                                            .multilineTextAlignment(.leading)
                                            .lineLimit(2)
                                    }
                                    .frame(maxWidth: .infinity, minHeight: 88, alignment: .topLeading)
                                    .padding(10)
                                    .background(Color(white: 0.09), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .stroke(
                                                garage.activePathId == path.id ? shinnoRed : Color.white.opacity(0.2),
                                                lineWidth: 1
                                            )
                                    )
                                    .opacity(hasDevices ? 1 : 0.72)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.bottom, 10)
                    }
                } else if items.isEmpty {
                    Text("No modes match.")
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView(showsIndicators: false) {
                        LazyVGrid(
                            columns: [
                                GridItem(.flexible(), spacing: 7),
                                GridItem(.flexible(), spacing: 7),
                                GridItem(.flexible(), spacing: 7),
                            ],
                            spacing: 7
                        ) {
                            ForEach(items) { effect in
                                Button {
                                    guard hasDevices else {
                                        tab = .scan
                                        return
                                    }
                                    garage.setEffect(effect.id)
                                } label: {
                                    VStack(spacing: 5) {
                                        ModeGlyphView(
                                            effect: effect,
                                            speed: speed,
                                            animate: true,
                                            active: hasDevices && live?.power == true && live?.effectId == effect.id,
                                            showsLegend: true,
                                            compact: true
                                        )
                                        .frame(maxWidth: .infinity)
                                        .opacity(hasDevices && live?.effectId != nil && live?.effectId != effect.id ? 0.78 : 1)
                                        Text(effect.name)
                                            .font(.system(size: 10, weight: .medium))
                                            .foregroundStyle(Color.white.opacity(0.78))
                                            .multilineTextAlignment(.center)
                                            .lineLimit(2)
                                            .minimumScaleFactor(0.75)
                                            .frame(minHeight: 24, alignment: .top)
                                    }
                                    .padding(.vertical, 8)
                                    .padding(.horizontal, 4)
                                    .frame(maxWidth: .infinity)
                                    .background(Color(white: 0.08), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                                            .stroke(
                                                live?.effectId == effect.id && garage.activePathId == nil
                                                    ? shinnoRed.opacity(0.85)
                                                    : Color.white.opacity(0.08),
                                                lineWidth: 1.5
                                            )
                                    )
                                    .opacity(hasDevices ? 1 : 0.72)
                                }
                                .buttonStyle(.plain)
                                .id("mode-tile-\(effect.id)")
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.bottom, 10)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .background(Color.black.ignoresSafeArea())
        .onAppear { ensureBrowserMatchesCar() }
        .onChange(of: garage.settings.car) { _, _ in ensureBrowserMatchesCar() }
    }

    private func modeChip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption.weight(selected ? .semibold : .regular))
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(selected ? shinnoRed : Color.white.opacity(0.1), in: Capsule())
                .overlay(
                    Capsule().stroke(selected ? shinnoRed : Color.white.opacity(0.18), lineWidth: 1)
                )
                .foregroundStyle(.white)
        }
        .buttonStyle(.plain)
    }
}

/// Slim now-playing strip — keeps the glyph readable without eating the mode grid.
private struct ModePlayingBar: View {
    var effect: LedEffect?
    var speed: Int
    var powered: Bool

    var body: some View {
        HStack(spacing: 10) {
            if let effect, powered {
                ModeGlyphView(effect: effect, speed: speed, showsLegend: true, compact: true)
                    .frame(width: 72, height: 64)
            } else {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.white.opacity(0.04))
                    .frame(width: 72, height: 64)
                    .overlay(
                        Text(effect == nil ? "Pick a mode" : "Power off")
                            .font(.caption2)
                            .foregroundStyle(Color.white.opacity(0.35))
                            .multilineTextAlignment(.center)
                            .padding(4)
                    )
            }
            VStack(alignment: .leading, spacing: 3) {
                Text("Now playing")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(shinnoRed)
                Text(effect?.name ?? "Pick a lighting mode")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Color.white.opacity(0.85))
                    .lineLimit(2)
                if powered, effect != nil {
                    Text("Speed \(speed)")
                        .font(.caption2)
                        .foregroundStyle(Color.white.opacity(0.4))
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(Color(white: 0.04), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color.white.opacity(0.08), lineWidth: 1)
        )
    }
}

struct ScanScreen: View {
    @EnvironmentObject var garage: GarageStore

    var unpaired: [CBPeripheralLite] {
        garage.hub.discovered
            .filter { peripheral in
                let name = garage.hub.displayName(for: peripheral.identifier)
                guard ElkProtocol.allowed(for: garage.settings.car, name: name) else { return false }
                return !garage.controllers.contains { $0.id == peripheral.identifier }
            }
            .map {
                CBPeripheralLite(
                    id: $0.identifier,
                    name: garage.hub.displayName(for: $0.identifier)
                )
            }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text(garage.hub.status)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    if garage.hub.bluetoothState == .poweredOn {
                        HStack {
                            Label(
                                garage.hub.scanning ? "Looking for kits" : "Scan paused",
                                systemImage: "antenna.radiowaves.left.and.right"
                            )
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            Spacer()
                            Button("Rescan") {
                                garage.hub.startScan()
                            }
                            .font(.footnote.weight(.semibold))
                            .tint(shinnoRed)
                        }
                    }
                }

                if garage.hub.bluetoothState != .poweredOn {
                    Section {
                        VStack(alignment: .leading, spacing: 10) {
                            Text(garage.hub.bluetoothState.title)
                                .font(.headline)
                            Text(garage.hub.bluetoothState.detail)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            if garage.hub.bluetoothState == .waiting {
                                Button("Allow Bluetooth") {
                                    garage.hub.requestBluetoothAccess()
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(shinnoRed)
                            } else if garage.hub.bluetoothState == .poweredOff || garage.hub.bluetoothState == .unauthorized {
                                Button("Open Settings") {
                                    if let url = URL(string: UIApplication.openSettingsURLString) {
                                        UIApplication.shared.open(url)
                                    }
                                }
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }

                Section("Nearby") {
                    if unpaired.isEmpty, garage.hub.bluetoothState == .poweredOn {
                        Text("No kits yet. Power the Shinno products, stand near the car, then tap Rescan.")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(unpaired) { item in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.name)
                                Text(modelHint(item.name))
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button("Add") {
                                if let peripheral = garage.hub.discovered.first(where: { $0.identifier == item.id }) {
                                    Task { await garage.pair(peripheral) }
                                }
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(shinnoRed)
                        }
                    }
                    ForEach(garage.controllers) { controller in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(controller.name)
                                Text(controller.advertisedName)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(controller.connected ? "Connected" : "Added")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .navigationTitle("Scan")
            .onAppear {
                garage.hub.requestBluetoothAccess()
                garage.hub.startScan()
            }
        }
    }

    private func modelHint(_ name: String) -> String {
        "Bluetooth · tap Add to pair"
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
        NavigationStack {
            Group {
                if garage.controllers.isEmpty {
                    ContentUnavailableView {
                        Label("No devices", systemImage: "cpu")
                    } description: {
                        Text("Scan to add the lighting devices on your car. Assign Emblem, Mirrors, or Bumper after they join.")
                    } actions: {
                        Button("Go to Scan") { tab = .scan }
                            .buttonStyle(.borderedProminent)
                            .tint(shinnoRed)
                    }
                } else {
                    List {
                        ForEach(garage.controllers) { controller in
                            VStack(alignment: .leading, spacing: 10) {
                                HStack {
                                    Circle()
                                        .fill(controller.connected ? (controller.power ? controller.color.color : .gray) : Color.white.opacity(0.25))
                                        .frame(width: 10, height: 10)
                                    TextField("Name", text: Binding(
                                        get: { controller.name },
                                        set: { garage.rename(controller.id, $0) }
                                    ))
                                    Button("Remove", role: .destructive) {
                                        garage.forget(controller.id)
                                    }
                                }
                                Picker("Zone", selection: Binding(
                                    get: { controller.zone },
                                    set: { garage.setZone(controller.id, $0) }
                                )) {
                                    ForEach(ZoneKind.assignable(for: garage.settings.car)) { zone in
                                        Text(zone.title).tag(zone)
                                    }
                                }
                                sidePicker(for: controller)
                                HStack {
                                    Text(controller.advertisedName)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    Spacer()
                                    Text(controller.connected ? "Connected" : "Disconnected")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                HStack {
                                    Button(controller.connected ? "Disconnect" : "Connect") {
                                        if controller.connected {
                                            garage.disconnect(controller.id)
                                        } else {
                                            Task { await garage.connect(controller.id) }
                                        }
                                    }
                                    .buttonStyle(.bordered)
                                    Spacer()
                                }
                            }
                            .padding(.vertical, 4)
                        }
                        .onDelete { indexSet in
                            let ids = indexSet.map { garage.controllers[$0].id }
                            ids.forEach { garage.forget($0) }
                        }
                        Button("Clear all", role: .destructive) {
                            garage.forgetAll()
                        }
                    }
                }
            }
            .navigationTitle("Devices")
        }
    }

    @ViewBuilder
    private func sidePicker(for controller: PairedController) -> some View {
        let peers = garage.controllers(in: controller.zone)
        if controller.zone == .emblem {
            Text("Center only")
                .font(.caption)
                .foregroundStyle(.secondary)
        } else if controller.zone == .mirrors || controller.zone == .bumper {
            if peers.count < 2 {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Both sides")
                        .font(.subheadline.weight(.semibold))
                    Text("One controller runs both sides. Add a second controller to pick Left or Right.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } else {
                Picker("Side", selection: Binding(
                    get: { controller.side },
                    set: { garage.setSide(controller.id, $0) }
                )) {
                    Text("Left").tag(KitSide.left)
                    Text("Right").tag(KitSide.right)
                    Text("Both sides").tag(KitSide.both)
                }
                .pickerStyle(.segmented)
            }
        }
    }
}

@MainActor
final class SpeedDriveMonitor: NSObject, ObservableObject, CLLocationManagerDelegate {
    static let shared = SpeedDriveMonitor()
    @Published var label = "Waiting for speed"
    private let manager = CLLocationManager()
    private weak var garage: GarageStore?
    private var lastBand = ""
    private var manualHold = false

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
    }

    func noteManualChange() {
        manualHold = true
    }

    func sync(garage: GarageStore) {
        self.garage = garage
        if garage.settings.speedDrive {
            manager.requestWhenInUseAuthorization()
            manager.startUpdatingLocation()
        } else {
            manager.stopUpdatingLocation()
            label = "Off"
            lastBand = ""
            manualHold = false
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let speed = locations.last?.speed, speed >= 0 else { return }
        let mph = speed * 2.23694
        Task { @MainActor in
            self.apply(mph: mph)
        }
    }

    private func apply(mph: Double) {
        guard let garage, garage.settings.speedDrive else { return }
        let band: String
        let brightness: Int
        if mph < 5 {
            band = "Parked"
            brightness = 25
        } else if mph < 40 {
            band = "City"
            brightness = 50
        } else {
            band = "Highway"
            brightness = 100
        }
        label = "\(band) · \(Int(mph.rounded())) mph"
        if band != lastBand {
            lastBand = band
            manualHold = false
        }
        if !manualHold {
            garage.setBrightness(brightness)
        }
    }
}

private struct HexColorField: View {
    var color: RGB
    var onCommit: (RGB) -> Void
    @State private var draft = ""

    var body: some View {
        HStack(spacing: 10) {
            Text("Hex")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            TextField("#C41220", text: $draft)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
                .font(.system(.body, design: .monospaced))
                .onSubmit { commit() }
            Circle()
                .fill(color.color)
                .frame(width: 22, height: 22)
        }
        .padding(10)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .onAppear { draft = color.hex }
        .onChange(of: color) { _, next in
            draft = next.hex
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

private extension RGB {
    var hex: String { String(format: "#%02X%02X%02X", r, g, b) }

    static func parse(hex raw: String) -> RGB? {
        var value = raw.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if value.hasPrefix("#") { value.removeFirst() }
        if value.count == 3 {
            value = value.map { "\($0)\($0)" }.joined()
        }
        guard value.count == 6, let int = Int(value, radix: 16) else { return nil }
        return RGB(r: (int >> 16) & 0xFF, g: (int >> 8) & 0xFF, b: int & 0xFF)
    }
}
