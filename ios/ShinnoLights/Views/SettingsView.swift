import SwiftUI
import UIKit

struct SettingsView: View {
    @EnvironmentObject var garage: GarageStore
    @Environment(\.dismiss) private var dismiss
    @State private var feedback = ""
    @State private var editingBandId: String?

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 12) {
                        Button { dismiss() } label: {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 15, weight: .semibold))
                                .frame(width: 36, height: 36)
                                .background(Color(white: 0.12), in: Circle())
                        }
                        .buttonStyle(.plain)
                        Text("Settings")
                            .font(.system(size: 22, weight: .bold))
                        Spacer()
                    }

                    sectionLabel("Speed Drive")
                    VStack(spacing: 0) {
                        toggleRow(
                            "Use phone speed",
                            "Keeps following speed if you leave the app during a drive.",
                            isOn: $garage.settings.speedDrive
                        )
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Can change")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(Color.white.opacity(0.55))
                            FlowLeverRow(config: $garage.settings.speedDriveConfig)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)

                        VStack(alignment: .leading, spacing: 8) {
                            Text("Speed bands")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(Color.white.opacity(0.55))
                            ForEach(garage.settings.speedDriveConfig.bands) { band in
                                HStack(alignment: .top, spacing: 8) {
                                    Button {
                                        editingBandId = band.id
                                    } label: {
                                        bandCard(band)
                                    }
                                    .buttonStyle(.plain)
                                    if garage.settings.speedDriveConfig.bands.count > 1 {
                                        Button("Remove") {
                                            garage.settings.speedDriveConfig.removeBand(id: band.id)
                                        }
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(Color.white.opacity(0.7))
                                    }
                                }
                            }
                            Button("Add speed") {
                                garage.settings.speedDriveConfig.addBand()
                            }
                            .font(.system(size: 13, weight: .semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(Color.white.opacity(0.08), in: Capsule())
                            .buttonStyle(.plain)
                        }
                        .padding(14)
                    }
                    .background(cardBackground)
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))

                    sectionLabel("Day schedule")
                    VStack(alignment: .leading, spacing: 0) {
                        toggleRow(
                            "Change with the time of day",
                            "Edit the example, then add more times.",
                            isOn: $garage.settings.daySchedule.enabled
                        )
                        ForEach(garage.settings.daySchedule.periods) { period in
                            VStack(alignment: .leading, spacing: 0) {
                                DayPeriodEditor(period: periodBinding(id: period.id))
                                if garage.settings.daySchedule.periods.count > 1 {
                                    Button("Remove time") {
                                        garage.settings.daySchedule.removePeriod(id: period.id)
                                    }
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(Color.white.opacity(0.7))
                                    .padding(.horizontal, 14)
                                    .padding(.bottom, 12)
                                }
                            }
                        }
                        Button("Add time") {
                            garage.settings.daySchedule.addPeriod()
                        }
                        .font(.system(size: 13, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .padding(.horizontal, 14)
                        .padding(.bottom, 14)
                        .buttonStyle(.plain)
                    }
                    .background(cardBackground)
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))

                    sectionLabel("Bluetooth")
                    VStack(spacing: 0) {
                        toggleRow(
                            "Auto-reconnect",
                            "On launch, find saved kits and connect them.",
                            isOn: $garage.settings.autoConnect
                        )
                        toggleRow(
                            "Remember devices",
                            "Keep saved kits for next time.",
                            isOn: $garage.settings.rememberDevices
                        )
                    }
                    .background(cardBackground)
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))

                    sectionLabel("Appearance")
                    VStack(spacing: 0) {
                        valueRow("Theme", "Night")
                        valueRow("Language", "English")
                    }
                    .background(cardBackground)
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))

                    if PurchaseLicense.isUnlocked {
                        sectionLabel("Purchase")
                        VStack(alignment: .leading, spacing: 8) {
                            Text(PurchaseLicense.orderName)
                            Text(PurchaseLicense.email)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                            Button("Unlink this purchase", role: .destructive) {
                                PurchaseLicense.clear()
                                dismiss()
                            }
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(cardBackground)
                        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                    }

                    VStack(spacing: 10) {
                        Text("Help")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Color.white.opacity(0.55))
                        VStack(spacing: 0) {
                            helpLink(LegalCopy.howToTitle) {
                                LegalDocumentView(title: LegalCopy.howToTitle, bodyText: LegalCopy.howToBody)
                            }
                            helpLink(LegalCopy.privacyTitle) {
                                LegalDocumentView(title: LegalCopy.privacyTitle, bodyText: LegalCopy.privacyBody)
                            }
                            helpLink(LegalCopy.termsTitle) {
                                LegalDocumentView(title: LegalCopy.termsTitle, bodyText: LegalCopy.termsBody)
                            }
                            helpLink(LegalCopy.updatesTitle) {
                                LegalDocumentView(title: LegalCopy.updatesTitle, bodyText: LegalCopy.updatesBody)
                            }
                            helpLink("Feedback") {
                                FeedbackView(message: $feedback)
                            }
                            Link("Website", destination: LegalCopy.siteURL)
                                .font(.system(size: 14, weight: .semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                            Link("Email support", destination: LegalCopy.supportMailto)
                                .font(.system(size: 14, weight: .semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                        }
                        .foregroundStyle(.white)
                        .background(cardBackground)
                        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                        Text("\(LegalCopy.legalName)\n\(LegalCopy.version) (\(LegalCopy.build))")
                            .font(.footnote)
                            .multilineTextAlignment(.center)
                            .foregroundStyle(Color.white.opacity(0.45))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 8)
                    .padding(.bottom, 28)
                }
                .padding(16)
            }
            .background(Color.black.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(isPresented: Binding(
                get: { editingBandId != nil },
                set: { if !$0 { editingBandId = nil } }
            )) {
                if let editingBandId {
                    SpeedBandEditor(bandId: editingBandId)
                        .environmentObject(garage)
                }
            }
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") {
                        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                    }
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private var cardBackground: some View {
        Color(white: 0.11)
    }

    /// Look up the time by id so Remove time cannot leave a dead array binding behind.
    private func periodBinding(id: String) -> Binding<DayPeriod> {
        Binding(
            get: {
                garage.settings.daySchedule.periods.first { $0.id == id }
                    ?? garage.settings.daySchedule.periods.first
                    ?? DaySchedule.standard.periods[0]
            },
            set: { updated in
                guard let index = garage.settings.daySchedule.periods.firstIndex(where: { $0.id == id }) else { return }
                var periods = garage.settings.daySchedule.periods
                periods[index] = updated
                periods.sort {
                    if $0.startMinute == $1.startMinute { return $0.id < $1.id }
                    return $0.startMinute < $1.startMinute
                }
                garage.settings.daySchedule.periods = periods
            }
        )
    }

    private func sectionLabel(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(Color.white.opacity(0.55))
    }

    private func toggleRow(_ title: String, _ hint: String?, isOn: Binding<Bool>) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 15, weight: .semibold))
                if let hint {
                    Text(hint)
                        .font(.system(size: 12))
                        .foregroundStyle(Color.white.opacity(0.55))
                }
            }
            Spacer()
            Toggle("", isOn: isOn)
                .labelsHidden()
                .tint(shinnoRed)
        }
        .padding(14)
    }

    private func helpLink<Destination: View>(_ title: String, @ViewBuilder destination: () -> Destination) -> some View {
        NavigationLink(destination: destination) {
            Text(title)
                .font(.system(size: 14, weight: .semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
        }
    }

    private func valueRow(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 15, weight: .semibold))
            Spacer()
            Text(value)
                .foregroundStyle(Color.white.opacity(0.55))
        }
        .padding(14)
    }

    private func bandCard(_ band: SpeedBand) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(band.name)
                    .font(.system(size: 15, weight: .semibold))
                Spacer()
                Text(band.rangeLabel)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.5))
            }
            HStack {
                Text("Color \(band.colorName)")
                Spacer()
                Text("Bright \(band.brightness)%")
            }
            .font(.system(size: 12))
            .foregroundStyle(Color.white.opacity(0.7))
            HStack {
                Text(band.playbackLabel(config: garage.settings.speedDriveConfig))
                Spacer()
                Text("Path \(band.pathSpeed)")
            }
            .font(.system(size: 12))
            .foregroundStyle(Color.white.opacity(0.7))
            if !band.queue.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(Array(band.queue.enumerated()), id: \.element.id) { index, step in
                            Text("\(index + 1) \(step.title) · \(step.seconds)s")
                                .font(.system(size: 10, weight: .semibold))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(index == 0 ? shinnoRed.opacity(0.35) : Color.white.opacity(0.08), in: Capsule())
                        }
                    }
                }
            }
        }
        .padding(12)
        .background(Color.black.opacity(0.28), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color.white.opacity(0.06), lineWidth: 1)
        )
    }
}

private struct FlowLeverRow: View {
    @Binding var config: SpeedDriveConfig

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    leverChip(.brightness)
                    leverChip(.color)
                    leverChip(.animations)
                }
                HStack(spacing: 6) {
                    leverChip(.queues)
                    leverChip(.pathSpeed)
                }
            }
        }
    }

    private func leverChip(_ lever: SpeedLever) -> some View {
        let on = config.levers.contains(lever)
        return Button {
            var next = config
            next.setLever(lever, on: !on)
            config = next
        } label: {
            Text(lever.title)
                .font(.system(size: 12, weight: .semibold))
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .foregroundStyle(on ? Color.white : Color.white.opacity(0.55))
                .background(on ? shinnoRed.opacity(0.85) : Color.white.opacity(0.08), in: Capsule())
        }
        .buttonStyle(.plain)
    }
}

struct SpeedBandEditor: View {
    @EnvironmentObject var garage: GarageStore
    @Environment(\.dismiss) private var dismiss
    var bandId: String
    @State private var pickingEffect = false
    @State private var pickingPath = false

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    Button { dismiss() } label: {
                        Image(systemName: "chevron.left")
                            .frame(width: 36, height: 36)
                            .background(Color(white: 0.12), in: Circle())
                    }
                    .buttonStyle(.plain)
                    TextField("Speed name", text: Binding(
                        get: { band.name },
                        set: { name in update { $0.name = name } }
                    ))
                    .font(.system(size: 22, weight: .bold))
                }
                Text(band.playbackLabel(config: garage.settings.speedDriveConfig))
                    .font(.system(size: 13))
                    .foregroundStyle(Color.white.opacity(0.55))

                editorCard("Look") {
                    HStack {
                        Text("Brightness")
                        Spacer()
                        TypedNumberField(value: band.brightness, range: 1...100, suffix: "%") { value in
                            update { $0.brightness = value }
                        }
                    }
                    .font(.system(size: 14, weight: .semibold))
                    Slider(
                        value: Binding(
                            get: { Double(band.brightness) },
                            set: { value in update { $0.brightness = Int(value.rounded()) } }
                        ),
                        in: 1...100
                    )
                    .tint(.white)
                    Text("Color \(band.colorName)")
                        .font(.system(size: 14, weight: .semibold))
                    HStack(spacing: 8) {
                        ForEach(Self.colors, id: \.name) { item in
                            Button {
                                update {
                                    $0.color = item.rgb
                                    $0.colorName = item.name
                                }
                            } label: {
                                Circle()
                                    .fill(item.rgb.color)
                                    .frame(width: 28, height: 28)
                                    .overlay(Circle().stroke(band.colorName == item.name ? Color.white : Color.clear, lineWidth: 2))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    HexColorField(
                        color: band.color,
                        onCommit: { rgb in
                            update {
                                $0.color = rgb
                                $0.colorName = rgb.hex
                            }
                        }
                    )
                    HStack {
                        Text("Path speed")
                        Spacer()
                        TypedNumberField(value: band.pathSpeed, range: 0...100) { value in
                            update { $0.pathSpeed = value }
                        }
                    }
                    .font(.system(size: 14, weight: .semibold))
                    Slider(
                        value: Binding(
                            get: { Double(band.pathSpeed) },
                            set: { value in update { $0.pathSpeed = Int(value.rounded()) } }
                        ),
                        in: 0...100
                    )
                    .tint(.white)
                    HStack {
                        Text("Animation speed")
                        Spacer()
                        TypedNumberField(value: band.effectSpeed, range: 0...100) { value in
                            update { $0.effectSpeed = value }
                        }
                    }
                    .font(.system(size: 14, weight: .semibold))
                    Slider(
                        value: Binding(
                            get: { Double(band.effectSpeed) },
                            set: { value in update { $0.effectSpeed = Int(value.rounded()) } }
                        ),
                        in: 0...100
                    )
                    .tint(.white)
                }

                editorCard("Speed range") {
                    HStack {
                        Text("From")
                        Spacer()
                        TypedNumberField(value: Int(band.minMph), range: 0...120, suffix: "mph") { value in
                            setBandStart(Double(value))
                        }
                    }
                    .font(.system(size: 14, weight: .semibold))
                    HStack {
                        Text("Until")
                        Spacer()
                        TypedNumberField(value: Int(band.maxMph ?? 160), range: 1...160, suffix: "mph") { value in
                            setBandEnd(Double(value))
                        }
                    }
                    .font(.system(size: 14, weight: .semibold))
                    if band.maxMph == nil {
                        Text("\(Int(band.minMph)) mph and above")
                            .font(.system(size: 12))
                            .foregroundStyle(Color.white.opacity(0.45))
                    }
                }

                editorCard("Animation queue") {
                    Text(queueHint)
                        .font(.system(size: 13))
                        .foregroundStyle(Color.white.opacity(0.55))
                    HStack(spacing: 8) {
                        choice("Solid", selected: band.queue.isEmpty) {
                            update { $0.queue = [] }
                        }
                        choice("Hold one", selected: band.queue.count == 1) {
                            if band.queue.isEmpty {
                                pickingEffect = true
                            } else if band.queue.count > 1 {
                                update { $0.queue = Array($0.queue.prefix(1)) }
                            }
                        }
                        choice("Loop", selected: band.queue.count > 1) {
                            if band.queue.count < 2 { pickingEffect = true }
                        }
                    }
                    ForEach(Array(band.queue.enumerated()), id: \.element.id) { index, step in
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(spacing: 10) {
                                Text("\(index + 1)")
                                    .font(.system(size: 12, weight: .bold))
                                    .frame(width: 22, height: 22)
                                    .background(Color.white.opacity(0.08), in: Circle())
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(step.title)
                                        .font(.system(size: 14, weight: .semibold))
                                    Text(step.pathId == nil ? "Animation" : "Path")
                                        .font(.system(size: 11))
                                        .foregroundStyle(Color.white.opacity(0.5))
                                }
                                Spacer()
                                TypedNumberField(value: step.seconds, range: 3...60, suffix: "s") { value in
                                    update { band in
                                        guard let stepIndex = band.queue.firstIndex(where: { $0.id == step.id }) else { return }
                                        band.queue[stepIndex].seconds = value
                                    }
                                }
                                Stepper("", value: Binding(
                                    get: { step.seconds },
                                    set: { value in
                                        update { band in
                                            guard let stepIndex = band.queue.firstIndex(where: { $0.id == step.id }) else { return }
                                            band.queue[stepIndex].seconds = min(60, max(3, value))
                                        }
                                    }
                                ), in: 3...60)
                                .labelsHidden()
                            }
                            HStack(spacing: 8) {
                                Button("Up") { moveStep(step.id, by: -1) }
                                    .disabled(index == 0)
                                Button("Down") { moveStep(step.id, by: 1) }
                                    .disabled(index == band.queue.count - 1)
                                Spacer()
                                Button("Remove") {
                                    update { $0.queue.removeAll { $0.id == step.id } }
                                }
                            }
                            .font(.system(size: 12, weight: .semibold))
                            .buttonStyle(.plain)
                            .foregroundStyle(Color.white.opacity(0.8))
                        }
                        .padding(12)
                        .background(Color.black.opacity(0.28), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    HStack(spacing: 8) {
                        Button("Add animation") { pickingEffect = true }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(Color.white.opacity(0.08), in: Capsule())
                        Button("Add path") { pickingPath = true }
                            .disabled(!garage.settings.car.supportsZonePaths)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(Color.white.opacity(0.08), in: Capsule())
                    }
                    .font(.system(size: 13, weight: .semibold))
                    .buttonStyle(.plain)
                }

                editorCard("On speed change") {
                    HStack(spacing: 8) {
                        choice("Switch band now", selected: !garage.settings.speedDriveConfig.finishStepFirst) {
                            garage.settings.speedDriveConfig.finishStepFirst = false
                        }
                        choice("Finish step first", selected: garage.settings.speedDriveConfig.finishStepFirst) {
                            garage.settings.speedDriveConfig.finishStepFirst = true
                        }
                    }
                }
            }
            .padding(16)
        }
        .background(Color.black.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $pickingEffect) {
            NavigationStack {
                List(EffectsCatalog.effects(for: garage.settings.car)) { effect in
                    Button(effect.name) {
                        update {
                            $0.queue.append(
                                SpeedQueueStep(
                                    id: UUID().uuidString,
                                    title: effect.name,
                                    effectName: effect.name,
                                    pathId: nil,
                                    seconds: 6
                                )
                            )
                        }
                        pickingEffect = false
                    }
                }
                .navigationTitle("Add animation")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Close") { pickingEffect = false }
                    }
                }
            }
            .preferredColorScheme(.dark)
        }
        .sheet(isPresented: $pickingPath) {
            NavigationStack {
                List(ZonePaths.forCar(garage.settings.car)) { path in
                    Button(path.name) {
                        update {
                            $0.queue.append(
                                SpeedQueueStep(
                                    id: UUID().uuidString,
                                    title: path.name,
                                    effectName: nil,
                                    pathId: path.id,
                                    seconds: 6
                                )
                            )
                        }
                        pickingPath = false
                    }
                }
                .navigationTitle("Add path")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Close") { pickingPath = false }
                    }
                }
            }
            .preferredColorScheme(.dark)
        }
    }

    private var band: SpeedBand {
        garage.settings.speedDriveConfig.bands.first { $0.id == bandId }
            ?? SpeedDriveConfig.standard.bands[0]
    }

    private var bandIndex: Int {
        garage.settings.speedDriveConfig.bands.firstIndex { $0.id == bandId } ?? 0
    }

    private var queueHint: String {
        if !garage.settings.speedDriveConfig.playsAnimations {
            return "Solid color"
        }
        if band.queue.isEmpty {
            return "Solid color"
        }
        if band.queue.count == 1 {
            return "Holds this step"
        }
        if garage.settings.speedDriveConfig.loopsQueues {
            let total = band.queue.reduce(0) { $0 + $1.seconds }
            return "Loops \(band.queue.count) steps · \(total)s"
        }
        return "Holds the first step"
    }

    private func update(_ body: (inout SpeedBand) -> Void) {
        guard let index = garage.settings.speedDriveConfig.bands.firstIndex(where: { $0.id == bandId }) else { return }
        body(&garage.settings.speedDriveConfig.bands[index])
    }

    private func setBandStart(_ value: Double) {
        guard garage.settings.speedDriveConfig.bands.contains(where: { $0.id == bandId }) else { return }
        let index = bandIndex
        var config = garage.settings.speedDriveConfig
        guard config.bands.indices.contains(index) else { return }
        if config.bands.count == 1 {
            config.bands[0].minMph = max(0, value)
            config.normalizeBandRanges()
            garage.settings.speedDriveConfig = config
            return
        }
        guard index > 0, config.bands.indices.contains(index - 1) else { return }
        let floor = config.bands[index - 1].minMph + 1
        let ceiling = (config.bands[index].maxMph ?? 160) - 1
        let edge = min(max(value, floor), max(floor, ceiling))
        config.bands[index - 1].maxMph = edge
        config.bands[index].minMph = edge
        garage.settings.speedDriveConfig = config
    }

    private func setBandEnd(_ value: Double) {
        guard garage.settings.speedDriveConfig.bands.contains(where: { $0.id == bandId }) else { return }
        let index = bandIndex
        var config = garage.settings.speedDriveConfig
        guard config.bands.indices.contains(index) else { return }
        if config.bands.count == 1 {
            config.bands[0].maxMph = max(config.bands[0].minMph + 1, value)
            garage.settings.speedDriveConfig = config
            return
        }
        guard index < config.bands.count - 1, config.bands.indices.contains(index + 1) else { return }
        let floor = config.bands[index].minMph + 1
        let nextMax = config.bands[index + 1].maxMph ?? (config.bands[index + 1].minMph + 80)
        let ceiling = max(floor, nextMax - 1)
        let edge = min(max(value, floor), ceiling)
        config.bands[index].maxMph = edge
        config.bands[index + 1].minMph = edge
        garage.settings.speedDriveConfig = config
    }

    private func moveStep(_ id: String, by offset: Int) {
        update { band in
            guard let index = band.queue.firstIndex(where: { $0.id == id }) else { return }
            let next = index + offset
            guard band.queue.indices.contains(next) else { return }
            band.queue.swapAt(index, next)
        }
    }

    private func editorCard<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.system(size: 15, weight: .semibold))
            content()
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(white: 0.11), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private func choice(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .font(.system(size: 12, weight: .semibold))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .foregroundStyle(selected ? Color.white : Color.white.opacity(0.65))
            .background(selected ? shinnoRed : Color.white.opacity(0.08), in: Capsule())
            .buttonStyle(.plain)
    }

    private static let colors: [(name: String, rgb: RGB)] = [
        ("Red", RGB(r: 196, g: 18, b: 32)),
        ("White", RGB(r: 255, g: 252, b: 245)),
        ("Ice", RGB(r: 40, g: 210, b: 255)),
        ("Amber", RGB(r: 255, g: 150, b: 30)),
        ("Violet", RGB(r: 150, g: 40, b: 255)),
        ("Green", RGB(r: 46, g: 204, b: 113)),
        ("Pink", RGB(r: 255, g: 79, b: 163)),
        ("Blue", RGB(r: 47, g: 107, b: 255)),
    ]
}

private struct DayPeriodEditor: View {
    @EnvironmentObject var garage: GarageStore
    @Binding var period: DayPeriod

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                TextField("Time name", text: $period.name)
                    .font(.system(size: 15, weight: .semibold))
                    .submitLabel(.done)
                Spacer()
                DatePicker("Starts", selection: timeBinding, displayedComponents: .hourAndMinute)
                    .labelsHidden()
            }
            Toggle("Lights on", isOn: $period.power)
                .font(.system(size: 14, weight: .semibold))
                .tint(shinnoRed)
            if period.power {
                HStack {
                    Text("Brightness")
                    Spacer()
                    TypedNumberField(value: period.brightness, range: 1...100, suffix: "%") { value in
                        period.brightness = value
                    }
                }
                .font(.system(size: 13, weight: .semibold))
                Slider(
                    value: Binding(
                        get: { Double(period.brightness) },
                        set: { period.brightness = Int($0.rounded()) }
                    ),
                    in: 1...100
                )
                .tint(.white)
                HStack(spacing: 8) {
                    ForEach(Self.colors, id: \.name) { item in
                        Button {
                            period.color = item.rgb
                            period.colorName = item.name
                        } label: {
                            Circle()
                                .fill(item.rgb.color)
                                .frame(width: 24, height: 24)
                                .overlay(Circle().stroke(period.colorName == item.name ? Color.white : Color.clear, lineWidth: 2))
                        }
                        .buttonStyle(.plain)
                    }
                }
                HexColorField(
                    color: period.color,
                    onCommit: { rgb in
                        period.color = rgb
                        period.colorName = rgb.hex
                    }
                )
                Picker("Look", selection: Binding(
                    get: { period.effectName ?? "" },
                    set: { period.effectName = $0.isEmpty ? nil : $0 }
                )) {
                    Text("Solid color").tag("")
                    ForEach(EffectsCatalog.effects(for: garage.settings.car)) { effect in
                        Text(effect.name).tag(effect.name)
                    }
                }
                .pickerStyle(.menu)
                .tint(.white)
                HStack {
                    Text("Animation speed")
                    Spacer()
                    TypedNumberField(value: period.effectSpeed, range: 0...100) { value in
                        period.effectSpeed = value
                    }
                }
                .font(.system(size: 13, weight: .semibold))
                Slider(
                    value: Binding(
                        get: { Double(period.effectSpeed) },
                        set: { period.effectSpeed = Int($0.rounded()) }
                    ),
                    in: 0...100
                )
                .tint(.white)
            }
        }
        .padding(14)
    }

    private var timeBinding: Binding<Date> {
        Binding(
            get: {
                Calendar.current.date(
                    bySettingHour: period.startMinute / 60,
                    minute: period.startMinute % 60,
                    second: 0,
                    of: Date()
                ) ?? Date()
            },
            set: { date in
                let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
                var minute = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
                let taken = Set(garage.settings.daySchedule.periods.filter { $0.id != period.id }.map(\.startMinute))
                while taken.contains(minute) {
                    minute = (minute + 1) % (24 * 60)
                }
                period.startMinute = minute
            }
        )
    }

    private static let colors: [(name: String, rgb: RGB)] = [
        ("Red", RGB(r: 196, g: 18, b: 32)),
        ("White", RGB(r: 255, g: 252, b: 245)),
        ("Ice", RGB(r: 40, g: 210, b: 255)),
        ("Amber", RGB(r: 255, g: 150, b: 30)),
        ("Violet", RGB(r: 150, g: 40, b: 255)),
        ("Green", RGB(r: 46, g: 204, b: 113)),
    ]
}

struct LegalDocumentView: View {
    let title: String
    let bodyText: String

    var body: some View {
        ScrollView {
            Text(bodyText)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
                .textSelection(.enabled)
        }
        .background(Color.black)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct FeedbackView: View {
    @Binding var message: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("What should we fix or add?")
                .foregroundStyle(.secondary)
            TextEditor(text: $message)
                .frame(minHeight: 140)
                .padding(8)
                .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
            Button("Send email") {
                let body = message.trimmingCharacters(in: .whitespacesAndNewlines)
                let text = body.isEmpty ? "What should we fix or add?" : body
                var comps = URLComponents()
                comps.scheme = "mailto"
                comps.path = LegalCopy.supportEmail
                comps.queryItems = [
                    URLQueryItem(name: "subject", value: LegalCopy.feedbackSubject),
                    URLQueryItem(name: "body", value: text),
                ]
                if let url = comps.url {
                    UIApplication.shared.open(url)
                }
                dismiss()
            }
            .buttonStyle(.borderedProminent)
            .tint(shinnoRed)
            Spacer()
        }
        .padding()
        .navigationTitle("Feedback")
        .navigationBarTitleDisplayMode(.inline)
    }
}
