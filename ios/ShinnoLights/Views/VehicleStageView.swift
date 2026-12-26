import SwiftUI

/// Q50 stage is Mirrors | Emblem | Bumper. G37 is one large emblem.
struct VehicleStageView: View {
    @EnvironmentObject var garage: GarageStore

    private var car: CarKind { garage.settings.car }

    var body: some View {
        Group {
            if car == .g37 {
                zoneTile(.emblem, emblemScale: 1.35)
                    .frame(minHeight: 168)
            } else {
                HStack(alignment: .center, spacing: 8) {
                    zoneTile(.mirrors, emblemScale: 1)
                    zoneTile(.emblem, emblemScale: 1)
                        .frame(maxWidth: .infinity)
                    zoneTile(.bumper, emblemScale: 1)
                }
            }
        }
    }

    private func zoneTile(_ zone: ZoneKind, emblemScale: CGFloat) -> some View {
        let kits = garage.controllers(in: zone)
        let selected = garage.target.zone == zone
        let hot = garage.activePathZones.contains(zone)

        return VStack(spacing: 8) {
            Button {
                if garage.target == .zone(zone) {
                    garage.target = .all
                } else {
                    garage.target = .zone(zone)
                }
            } label: {
                VStack(spacing: 8) {
                    if zone == .emblem {
                        EmblemRing(kits: kits, car: car, scale: emblemScale)
                    } else if zone == .mirrors {
                        KitPairGlyph(kind: .mirrors, kits: kits)
                    } else {
                        KitPairGlyph(kind: .bumper, kits: kits)
                    }
                    Text(zone.title)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(selected || hot ? Color.white : Color.white.opacity(0.72))
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(zone.title)
            if zone != .emblem {
                sideDots(zone: zone, kits: kits)
            }
        }
            .padding(.horizontal, 8)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: car == .g37 ? 168 : 124)
            .background(
                LinearGradient(
                    colors: [Color(white: 0.13), Color(white: 0.08)],
                    startPoint: .top,
                    endPoint: .bottom
                ),
                in: RoundedRectangle(cornerRadius: 22, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(
                        selected || hot ? shinnoRed.opacity(0.7) : Color.white.opacity(0.08),
                        lineWidth: selected || hot ? 1.5 : 1
                    )
            )
            .shadow(color: selected || hot ? shinnoRed.opacity(0.22) : .clear, radius: 12)
    }

    private func sideDots(zone: ZoneKind, kits: [PairedController]) -> some View {
        let split = garage.hasSplitSides(zone)
        return HStack(spacing: 4) {
            sideDot("L", zone: zone, side: .left, kits: kits, split: split)
            sideDot("R", zone: zone, side: .right, kits: kits, split: split)
        }
    }

    private func sideDot(_ title: String, zone: ZoneKind, side: KitSide, kits: [PairedController], split: Bool) -> some View {
        let present = kits.contains { $0.side == side || $0.side == .both }
        let chosen = garage.target == .side(zone, side) || garage.target == .zone(zone)
        return Button {
            guard split else {
                garage.target = .zone(zone)
                return
            }
            garage.target = garage.target == .side(zone, side) ? .zone(zone) : .side(zone, side)
        } label: {
            Text(title)
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(present ? Color.white : Color.white.opacity(0.35))
                .frame(maxWidth: 36)
                .frame(height: 22)
                .background(chosen && present ? shinnoRed.opacity(0.45) : Color.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(chosen && present ? shinnoRed.opacity(0.9) : Color.white.opacity(0.1), style: StrokeStyle(lineWidth: 1, dash: kits.isEmpty ? [3, 2] : []))
                )
        }
        .buttonStyle(.plain)
        .disabled(kits.isEmpty)
        .accessibilityLabel("\(zone.title) \(side.title)")
    }
}

private struct EmblemRing: View {
    var kits: [PairedController]
    var car: CarKind
    var scale: CGFloat

    var body: some View {
        let kit = kits.first
        let on = kit?.power == true
        let effect = kit.flatMap { controller in
            EffectsCatalog.effects(for: car).first { $0.id == controller.effectId }
        }
        let width: CGFloat = (car == .g37 ? 150 : 78) * scale
        let height: CGFloat = (car == .g37 ? 78 : 42) * scale

        TimelineView(.animation(minimumInterval: on && effect != nil ? 1 / 18 : 60)) { timeline in
            Canvas { context, size in
                let cx = size.width / 2
                let cy = size.height / 2
                let rx = width / 2
                let ry = height / 2
                let oval = Path(ellipseIn: CGRect(x: cx - rx, y: cy - ry, width: rx * 2, height: ry * 2))
                context.fill(oval, with: .color(Color(white: 0.1)))
                context.stroke(oval, with: .color(Color.white.opacity(0.45)), lineWidth: 1.2)

                let count = car == .g37 ? 36 : 28
                let elapsed = timeline.date.timeIntervalSinceReferenceDate * 1000
                for index in 0..<count {
                    let angle = -Double.pi / 2 + (Double(index) / Double(count)) * Double.pi * 2
                    let x = cx + cos(angle) * (rx + 8)
                    let y = cy + sin(angle) * (ry + 7)
                    let rgb: RGB = {
                        guard on, let kit else { return RGB(r: 70, g: 70, b: 74) }
                        if let effect {
                            return EffectPreview.sampleLed(
                                effect: effect,
                                index: index,
                                count: count,
                                elapsedMs: elapsed,
                                speed: kit.effectSpeed
                            )
                        }
                        return kit.color
                    }()
                    let rect = CGRect(x: x - 2.4, y: y - 2.4, width: 4.8, height: 4.8)
                    context.fill(
                        Path(ellipseIn: rect),
                        with: .color(Color(red: Double(rgb.r) / 255, green: Double(rgb.g) / 255, blue: Double(rgb.b) / 255))
                    )
                }
            }
        }
        .frame(width: width + 24, height: height + 22)
    }
}

private struct KitPairGlyph: View {
    enum Kind { case mirrors, bumper }
    var kind: Kind
    var kits: [PairedController]

    var body: some View {
        let left = kits.first { $0.side == .left } ?? kits.first { $0.side == .both } ?? kits.first
        let right = kits.first { $0.side == .right } ?? kits.first { $0.side == .both } ?? kits.dropFirst().first ?? kits.first
        HStack(spacing: 8) {
            housing(kit: left, mirrored: false)
            housing(kit: right, mirrored: true)
        }
        .frame(height: 42)
    }

    private func housing(kit: PairedController?, mirrored: Bool) -> some View {
        let on = kit?.power == true
        let color = on ? (kit?.color.color ?? shinnoRed) : Color.white.opacity(0.28)
        return ZStack {
            RoundedRectangle(cornerRadius: kind == .mirrors ? 10 : 6, style: .continuous)
                .fill(Color(white: 0.08))
                .overlay(
                    RoundedRectangle(cornerRadius: kind == .mirrors ? 10 : 6, style: .continuous)
                        .stroke(Color.white.opacity(0.28), lineWidth: 1)
                )
            HStack(spacing: 3) {
                ForEach(0..<(kind == .mirrors ? 4 : 3), id: \.self) { _ in
                    if kind == .mirrors {
                        RoundedRectangle(cornerRadius: 1)
                            .fill(color)
                            .frame(width: 4, height: 10)
                    } else {
                        Circle()
                            .fill(color)
                            .frame(width: 5, height: 5)
                    }
                }
            }
        }
        .frame(width: 36, height: 28)
        .scaleEffect(x: mirrored ? -1 : 1, y: 1)
    }
}
