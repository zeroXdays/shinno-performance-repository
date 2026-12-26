import Foundation

struct PathSideStep: Equatable {
    let zone: ZoneKind
    let side: KitSide
}

struct ZonePath: Identifiable, Equatable {
    let id: String
    let name: String
    let blurb: String
    let steps: [[ZoneKind]]
    let restOff: Bool
    let swatch: RGB
    /// Side-aware chase. Empty for paths that light both sides of a zone together.
    var sideSteps: [[PathSideStep]] = []
    var requiresSplitSides: Bool = false
}

enum ZonePaths {
    static let all: [ZonePath] = [
        .init(
            id: "around",
            name: "Around",
            blurb: "Mirrors → emblem → bumper → emblem → mirrors",
            steps: [[.mirrors], [.emblem], [.bumper], [.emblem], [.mirrors]],
            restOff: true,
            swatch: RGB(r: 196, g: 18, b: 32)
        ),
        .init(
            id: "emblem-bumper",
            name: "Emblem–bumper",
            blurb: "Emblem ↔ front bumper",
            steps: [[.emblem], [.bumper], [.emblem], [.bumper]],
            restOff: false,
            swatch: RGB(r: 40, g: 210, b: 255)
        ),
        .init(
            id: "wings",
            name: "Wings",
            blurb: "Mirrors flare, then the rest of the car",
            steps: [[.mirrors], [.mirrors, .emblem], [.emblem, .bumper], [.bumper]],
            restOff: true,
            swatch: RGB(r: 150, g: 40, b: 255)
        ),
        .init(
            id: "pulse",
            name: "Pulse",
            blurb: "All paired zones breathe together",
            steps: [[.emblem, .mirrors, .bumper], []],
            restOff: true,
            swatch: RGB(r: 255, g: 150, b: 30)
        ),
        .init(
            id: "sweep",
            name: "Sweep",
            blurb: "One zone at a time across the garage",
            steps: [[.mirrors], [.emblem], [.bumper]],
            restOff: false,
            swatch: RGB(r: 80, g: 255, b: 90)
        ),
        .init(
            id: "crossfire",
            name: "Crossfire",
            blurb: "Left side, then right side",
            steps: [[.mirrors, .bumper], [.mirrors, .bumper]],
            restOff: true,
            swatch: RGB(r: 255, g: 80, b: 160),
            sideSteps: [
                [
                    PathSideStep(zone: .mirrors, side: .left),
                    PathSideStep(zone: .bumper, side: .left),
                ],
                [
                    PathSideStep(zone: .mirrors, side: .right),
                    PathSideStep(zone: .bumper, side: .right),
                ],
            ],
            requiresSplitSides: true
        ),
        .init(
            id: "left-to-right",
            name: "Left to right",
            blurb: "Starts on the left and runs across to the right",
            steps: [[.mirrors], [.bumper], [.bumper], [.mirrors]],
            restOff: true,
            swatch: RGB(r: 40, g: 210, b: 255),
            sideSteps: [
                [PathSideStep(zone: .mirrors, side: .left)],
                [PathSideStep(zone: .bumper, side: .left)],
                [PathSideStep(zone: .bumper, side: .right)],
                [PathSideStep(zone: .mirrors, side: .right)],
            ],
            requiresSplitSides: true
        ),
        .init(
            id: "right-to-left",
            name: "Right to left",
            blurb: "Starts on the right and runs across to the left",
            steps: [[.mirrors], [.bumper], [.bumper], [.mirrors]],
            restOff: true,
            swatch: RGB(r: 255, g: 150, b: 30),
            sideSteps: [
                [PathSideStep(zone: .mirrors, side: .right)],
                [PathSideStep(zone: .bumper, side: .right)],
                [PathSideStep(zone: .bumper, side: .left)],
                [PathSideStep(zone: .mirrors, side: .left)],
            ],
            requiresSplitSides: true
        ),
        .init(
            id: "mirror-pass",
            name: "Mirror pass",
            blurb: "Left mirror, then right mirror",
            steps: [[.mirrors], [.mirrors]],
            restOff: true,
            swatch: RGB(r: 150, g: 40, b: 255),
            sideSteps: [
                [PathSideStep(zone: .mirrors, side: .left)],
                [PathSideStep(zone: .mirrors, side: .right)],
            ],
            requiresSplitSides: true
        ),
        .init(
            id: "across",
            name: "Across",
            blurb: "Left mirror, emblem, then right mirror",
            steps: [[.mirrors], [.emblem], [.mirrors]],
            restOff: true,
            swatch: RGB(r: 80, g: 255, b: 90),
            sideSteps: [
                [PathSideStep(zone: .mirrors, side: .left)],
                [PathSideStep(zone: .emblem, side: .center)],
                [PathSideStep(zone: .mirrors, side: .right)],
            ],
            requiresSplitSides: true
        ),
        .init(
            id: "crisscross",
            name: "Crisscross",
            blurb: "Left mirror with right bumper, then the opposite corners",
            steps: [[.mirrors, .bumper], [.mirrors, .bumper]],
            restOff: true,
            swatch: RGB(r: 255, g: 80, b: 160),
            sideSteps: [
                [
                    PathSideStep(zone: .mirrors, side: .left),
                    PathSideStep(zone: .bumper, side: .right),
                ],
                [
                    PathSideStep(zone: .mirrors, side: .right),
                    PathSideStep(zone: .bumper, side: .left),
                ],
            ],
            requiresSplitSides: true
        ),
        .init(
            id: "zipper",
            name: "Zipper",
            blurb: "Alternating corners around the car",
            steps: [[.mirrors], [.bumper], [.mirrors], [.bumper]],
            restOff: true,
            swatch: RGB(r: 40, g: 210, b: 255),
            sideSteps: [
                [PathSideStep(zone: .mirrors, side: .left)],
                [PathSideStep(zone: .bumper, side: .right)],
                [PathSideStep(zone: .mirrors, side: .right)],
                [PathSideStep(zone: .bumper, side: .left)],
            ],
            requiresSplitSides: true
        ),
        .init(
            id: "orbit",
            name: "Orbit",
            blurb: "A chase around both sides and the emblem",
            steps: [[.mirrors], [.emblem], [.mirrors], [.bumper], [.emblem], [.bumper]],
            restOff: true,
            swatch: RGB(r: 255, g: 150, b: 30),
            sideSteps: [
                [PathSideStep(zone: .mirrors, side: .left)],
                [PathSideStep(zone: .emblem, side: .center)],
                [PathSideStep(zone: .mirrors, side: .right)],
                [PathSideStep(zone: .bumper, side: .right)],
                [PathSideStep(zone: .emblem, side: .center)],
                [PathSideStep(zone: .bumper, side: .left)],
            ],
            requiresSplitSides: true
        ),
        .init(
            id: "meet",
            name: "Meet",
            blurb: "Both outer sides, then both inner sides, then the emblem",
            steps: [[.mirrors], [.bumper], [.emblem]],
            restOff: true,
            swatch: RGB(r: 150, g: 40, b: 255),
            sideSteps: [
                [
                    PathSideStep(zone: .mirrors, side: .left),
                    PathSideStep(zone: .mirrors, side: .right),
                ],
                [
                    PathSideStep(zone: .bumper, side: .left),
                    PathSideStep(zone: .bumper, side: .right),
                ],
                [PathSideStep(zone: .emblem, side: .center)],
            ],
            requiresSplitSides: true
        ),
        .init(
            id: "blink-pass",
            name: "Blink pass",
            blurb: "Left side flashes, then right side flashes",
            steps: [[.mirrors, .bumper], [.mirrors, .bumper], [.mirrors, .bumper], [.mirrors, .bumper]],
            restOff: true,
            swatch: RGB(r: 255, g: 252, b: 245),
            sideSteps: [
                [
                    PathSideStep(zone: .mirrors, side: .left),
                    PathSideStep(zone: .bumper, side: .left),
                ],
                [],
                [
                    PathSideStep(zone: .mirrors, side: .right),
                    PathSideStep(zone: .bumper, side: .right),
                ],
                [],
            ],
            requiresSplitSides: true
        ),
    ]

    static func named(_ id: String) -> ZonePath? {
        all.first { $0.id == id }
    }

    /// Drop zones this car does not have. An empty step is an off beat and stays in the chase.
    private static func clipSteps(_ steps: [[ZoneKind]], keeping zones: Set<ZoneKind>) -> [[ZoneKind]] {
        steps.compactMap { step in
            if step.isEmpty { return [] }
            let kept = step.filter { zones.contains($0) }
            return kept.isEmpty ? nil : kept
        }
    }

    /// A zone chase that no longer changes which kits are lit still needs a second beat.
    private static func keepChaseMoving(_ steps: [[ZoneKind]]) -> [[ZoneKind]] {
        let lit = Set(steps.filter { !$0.isEmpty }.map { Set($0) })
        guard lit.count <= 1, steps.last?.isEmpty != true else { return steps }
        return steps + [[]]
    }

    /// Paths whose steps only use kit zones for this car.
    /// Returns none when the car does not support Paths yet (G37 emblem-only).
    static func forCar(_ car: CarKind) -> [ZonePath] {
        guard car.supportsZonePaths else { return [] }
        let allowed = Set(car.kitZones)
        return all.compactMap { path in
            let steps = clipSteps(path.steps, keeping: allowed)
            guard steps.contains(where: { !$0.isEmpty }) else { return nil }
            let sideSteps = path.sideSteps
                .map { step in step.filter { allowed.contains($0.zone) } }
            return ZonePath(
                id: path.id,
                name: path.name,
                blurb: path.blurb,
                steps: steps,
                restOff: path.restOff,
                swatch: path.swatch,
                sideSteps: sideSteps,
                requiresSplitSides: path.requiresSplitSides && sideSteps.contains { !$0.isEmpty }
            )
        }
    }

    /// Keep only the kits that are actually paired. A missing zone is skipped, and a side chase
    /// falls back to the zones that are present when Left and Right are not split.
    static func adapted(_ path: ZonePath, controllers: [PairedController]) -> ZonePath? {
        let zones = Set(controllers.map(\.zone))
        guard !zones.isEmpty else { return nil }
        var zoneSteps = clipSteps(path.steps, keeping: zones)

        let splitZones = Set(zones.filter { zone in
            let sides = Set(controllers.filter { $0.zone == zone }.map(\.side))
            return sides.contains(.left) && sides.contains(.right)
        })
        let sideSteps = path.sideSteps.map { step in
            step.filter { beat in
                guard zones.contains(beat.zone) else { return false }
                if beat.side == .left || beat.side == .right {
                    return splitZones.contains(beat.zone)
                }
                return true
            }
        }
        let litSideBeats = sideSteps.filter { !$0.isEmpty }.count

        let useSides = path.requiresSplitSides && litSideBeats >= 1 && !splitZones.isEmpty
        if !useSides, path.sideSteps.isEmpty {
            zoneSteps = keepChaseMoving(zoneSteps)
        }
        let steps = useSides ? sideSteps.map { beat in Array(Set(beat.map(\.zone))) } : zoneSteps
        guard steps.contains(where: { !$0.isEmpty }) else { return nil }
        return ZonePath(
            id: path.id,
            name: path.name,
            blurb: path.blurb,
            steps: steps,
            restOff: path.restOff,
            swatch: path.swatch,
            sideSteps: useSides ? sideSteps : [],
            requiresSplitSides: false
        )
    }

    static func named(_ id: String, for car: CarKind) -> ZonePath? {
        forCar(car).first { $0.id == id }
    }

    static func stepMs(speed: Int) -> Double {
        let t = 1 - Double(min(100, max(0, speed))) / 100
        return 220 + t * 780
    }

    static func dimBrightness(_ brightness: Int) -> Int {
        max(4, Int((Double(brightness) * 0.12).rounded()))
    }
}
