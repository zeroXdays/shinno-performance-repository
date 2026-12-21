import SwiftUI
import UIKit

struct SettingsView: View {
    @EnvironmentObject var garage: GarageStore
    @Environment(\.dismiss) private var dismiss
    @State private var feedback = ""
    @State private var editingBandId: String?
    @State private var selectedBandId = "city"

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
                            "Changes lights from phone GPS speed. Touching Color or Modes takes over.",
                            isOn: $garage.settings.speedDrive
                        )
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Can change")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(Color.white.opacity(0.55))
                            FlowLeverRow(levers: $garage.settings.speedDriveConfig.levers)
                        }
                        .padding(14)

                        VStack(alignment: .leading, spacing: 8) {
                            Text("Speed bands")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(Color.white.opacity(0.55))
                            ForEach(garage.settings.speedDriveConfig.bands) { band in
                                Button {
                                    selectedBandId = band.id
                                    editingBandId = band.id
                                } label: {
                                    bandCard(band)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(14)

                        Button {
                            editingBandId = garage.settings.speedDriveConfig.bands.first(where: { $0.id == selectedBandId })?.id
                                ?? garage.settings.speedDriveConfig.bands.first?.id
                        } label: {
                            HStack {
                                Text("Edit selected band")
                                Spacer()
                                Text("\(selectedBandName) ›")
                                    .foregroundStyle(Color.white.opacity(0.55))
                            }
                            .font(.system(size: 14, weight: .semibold))
                            .padding(14)
                        }
                        .buttonStyle(.plain)
                    }
                    .background(cardBackground)
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))

                    sectionLabel("Bluetooth")
                    VStack(spacing: 0) {
                        toggleRow(
                            "Auto-reconnect",
                            "When a saved device powers on, link again and restore the last color and mode.",
                            isOn: $garage.settings.autoConnect
                        )
                        toggleRow(
                            "Remember devices",
                            "Keep names and colors, and reconnect those devices the next time they are on.",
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

                    sectionLabel("Help")
                    VStack(spacing: 0) {
                        NavigationLink(LegalCopy.howToTitle) {
                            LegalDocumentView(title: LegalCopy.howToTitle, bodyText: LegalCopy.howToBody)
                        }
                        .padding(14)
                        NavigationLink(LegalCopy.privacyTitle) {
                            LegalDocumentView(title: LegalCopy.privacyTitle, bodyText: LegalCopy.privacyBody)
                        }
                        .padding(14)
                        NavigationLink(LegalCopy.termsTitle) {
                            LegalDocumentView(title: LegalCopy.termsTitle, bodyText: LegalCopy.termsBody)
                        }
                        .padding(14)
                        NavigationLink(LegalCopy.updatesTitle) {
                            LegalDocumentView(title: LegalCopy.updatesTitle, bodyText: LegalCopy.updatesBody)
                        }
                        .padding(14)
                        NavigationLink("Feedback") {
                            FeedbackView(message: $feedback)
                        }
                        .padding(14)
                        Link("Website", destination: LegalCopy.siteURL)
                            .padding(14)
                        Link("Email support", destination: LegalCopy.supportMailto)
                            .padding(14)
                    }
                    .foregroundStyle(.white)
                    .background(cardBackground)
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))

                    Text("\(LegalCopy.legalName) · \(LegalCopy.version) (\(LegalCopy.build))")
                        .font(.footnote)
                        .foregroundStyle(Color.white.opacity(0.45))
                        .padding(.bottom, 24)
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
        }
        .preferredColorScheme(.dark)
    }

    private var selectedBandName: String {
        garage.settings.speedDriveConfig.bands.first(where: { $0.id == selectedBandId })?.name ?? "City"
    }

    private var cardBackground: some View {
        Color(white: 0.11)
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
                Text("Mode \(band.modeLabel)")
                Spacer()
                Text(band.queue.isEmpty ? "Queue Off" : "Path \(band.pathSpeed)")
            }
            .font(.system(size: 12))
            .foregroundStyle(Color.white.opacity(0.7))
            if !band.queue.isEmpty {
                HStack(spacing: 6) {
                    ForEach(Array(band.queue.enumerated()), id: \.element.id) { index, step in
                        Text("\(index + 1) \(step.title)")
                            .font(.system(size: 10, weight: .semibold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(index == 0 ? shinnoRed.opacity(0.35) : Color.white.opacity(0.08), in: Capsule())
                    }
                }
            }
        }
        .padding(12)
        .background(Color.black.opacity(0.28), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(band.id == selectedBandId ? shinnoRed.opacity(0.55) : Color.white.opacity(0.06), lineWidth: 1)
        )
    }
}

private struct FlowLeverRow: View {
    @Binding var levers: [SpeedLever]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 92), spacing: 6)], alignment: .leading, spacing: 6) {
                ForEach(SpeedLever.allCases) { lever in
                    let on = levers.contains(lever)
                    Button {
                        if on {
                            levers.removeAll { $0 == lever }
                        } else {
                            levers.append(lever)
                        }
                    } label: {
                        Text(lever.title)
                            .font(.system(size: 11, weight: .semibold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .foregroundStyle(on ? Color.white : Color.white.opacity(0.55))
                            .background(on ? shinnoRed.opacity(0.85) : Color.white.opacity(0.08), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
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
                    Text("\(band.name) band")
                        .font(.system(size: 22, weight: .bold))
                }
                Text("When phone speed hits this band, apply color and brightness, then run the animation queue in loop until speed changes.")
                    .font(.system(size: 13))
                    .foregroundStyle(Color.white.opacity(0.55))

                editorCard("Look") {
                    HStack {
                        Text("Brightness")
                        Spacer()
                        Text("\(band.brightness)%")
                            .foregroundStyle(Color.white.opacity(0.55))
                    }
                    .font(.system(size: 14, weight: .semibold))
                    HStack(spacing: 8) {
                        ForEach([25, 50, 75, 100], id: \.self) { preset in
                            Button("\(preset)%") { update { $0.brightness = preset } }
                                .font(.system(size: 12, weight: .semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                                .foregroundStyle(band.brightness == preset ? .black : .white)
                                .background(band.brightness == preset ? Color.white : Color.white.opacity(0.08), in: Capsule())
                        }
                    }
                    .buttonStyle(.plain)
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
                        Text("\(band.pathSpeed)")
                            .foregroundStyle(Color.white.opacity(0.55))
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
                }

                editorCard("Speed range") {
                    Stepper("From \(Int(band.minMph)) mph", value: Binding(
                        get: { band.minMph },
                        set: { value in update { $0.minMph = max(0, value) } }
                    ), in: 0.0...120.0, step: 1)
                    .font(.system(size: 14, weight: .semibold))
                    if band.maxMph != nil {
                        Stepper("Until \(Int(band.maxMph ?? 0)) mph", value: Binding(
                            get: { band.maxMph ?? band.minMph + 1 },
                            set: { value in update { $0.maxMph = max($0.minMph + 1, value) } }
                        ), in: 1.0...160.0, step: 1)
                        .font(.system(size: 14, weight: .semibold))
                    } else {
                        Text("This band stays active above \(Int(band.minMph)) mph.")
                            .font(.system(size: 13))
                            .foregroundStyle(Color.white.opacity(0.55))
                    }
                }

                editorCard("Animation queue") {
                    if band.queue.isEmpty {
                        Text("Solid color only")
                            .font(.system(size: 13))
                            .foregroundStyle(Color.white.opacity(0.55))
                    }
                    ForEach(Array(band.queue.enumerated()), id: \.element.id) { index, step in
                        HStack {
                            Text("\(index + 1)")
                                .font(.system(size: 12, weight: .bold))
                                .frame(width: 22, height: 22)
                                .background(Color.white.opacity(0.08), in: Circle())
                            VStack(alignment: .leading, spacing: 2) {
                                Text(step.title)
                                    .font(.system(size: 14, weight: .semibold))
                                Text(step.pathId == nil ? "Mode · \(step.seconds)s" : "Path · \(step.seconds)s")
                                    .font(.system(size: 11))
                                    .foregroundStyle(Color.white.opacity(0.5))
                            }
                            Spacer()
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
                            .frame(width: 94)
                            Button("Up") { moveStep(step.id, by: -1) }
                                .disabled(index == 0)
                            Button("Down") { moveStep(step.id, by: 1) }
                                .disabled(index == band.queue.count - 1)
                            Button("Remove") {
                                update { $0.queue.removeAll { $0.id == step.id } }
                            }
                            .font(.system(size: 12, weight: .semibold))
                        }
                        .padding(10)
                        .background(Color.black.opacity(0.28), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    HStack(spacing: 8) {
                        Button("Add animation") { pickingEffect = true }
                        Button("Add path") { pickingPath = true }
                            .disabled(!garage.settings.car.supportsZonePaths)
                    }
                    .font(.system(size: 13, weight: .semibold))
                    .buttonStyle(.plain)
                    .frame(maxWidth: .infinity)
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

    private func update(_ body: (inout SpeedBand) -> Void) {
        guard let index = garage.settings.speedDriveConfig.bands.firstIndex(where: { $0.id == bandId }) else { return }
        body(&garage.settings.speedDriveConfig.bands[index])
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
