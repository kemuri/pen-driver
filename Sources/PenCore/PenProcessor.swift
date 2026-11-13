import CoreGraphics

/// One decoded pen report, device-independent.
public struct PenSample: Equatable, Sendable {
    /// Position across the whole tablet surface, 0...1, in the tablet's native orientation.
    public var x: Double
    public var y: Double
    /// 0...1, or -1 if the device reports no pressure.
    public var pressure: Double
    public var tipSwitch: Bool
    /// The device reports a tip switch, so `tipSwitch == false` reliably means the nib is up.
    public var hasTipSwitch: Bool
    public var inRange: Bool
    /// Lower side button.
    public var barrel: Bool
    /// Upper side button.
    public var secondaryBarrel: Bool
    /// The eraser end is the one near the tablet.
    public var eraser: Bool
    /// How far the pen leans, in degrees, in the tablet's native orientation: positive X leans
    /// right, positive Y leans toward the user. 0 if the device doesn't report tilt.
    public var tiltX: Double
    public var tiltY: Double

    public init(x: Double, y: Double, pressure: Double = 0, tipSwitch: Bool = false, hasTipSwitch: Bool = false,
                inRange: Bool = true, barrel: Bool = false, secondaryBarrel: Bool = false, eraser: Bool = false,
                tiltX: Double = 0, tiltY: Double = 0) {
        self.x = x; self.y = y; self.pressure = pressure; self.tipSwitch = tipSwitch; self.hasTipSwitch = hasTipSwitch
        self.inRange = inRange
        self.barrel = barrel; self.secondaryBarrel = secondaryBarrel; self.eraser = eraser
        self.tiltX = tiltX; self.tiltY = tiltY
    }
}

public enum ButtonAction: String, Codable, CaseIterable, Identifiable, Sendable {
    case nothing, leftClick, rightClick, middleClick, back, forward

    public var id: Self { self }

    public var title: String {
        switch self {
        case .nothing: "Nothing"
        case .leftClick: "Left click"
        case .rightClick: "Right click"
        case .middleClick: "Middle click"
        case .back: "Back"
        case .forward: "Forward"
        }
    }

    /// CGEvent mouse button number.
    public var mouseButton: Int? {
        switch self {
        case .nothing: nil
        case .leftClick: 0
        case .rightClick: 1
        case .middleClick: 2
        case .back: 3
        case .forward: 4
        }
    }
}

/// A display as placed in the tablet's arrangement, and where it really is on screen.
/// The two differ when the user arranges displays differently for the tablet than in macOS.
public struct DisplaySegment: Equatable, Sendable {
    public var layout: CGRect
    public var screen: CGRect

    public init(layout: CGRect, screen: CGRect) {
        self.layout = layout
        self.screen = screen
    }
}

public struct PenConfig: Equatable, Sendable {
    /// Active part of the tablet, normalized 0...1, in the orientation the user sees.
    public var area = CGRect(x: 0, y: 0, width: 1, height: 1)
    /// Tablet used upside down: rotate input 180°.
    public var leftHanded = false
    /// What the area maps onto: the bounding box of `segments` in layout space, or, without
    /// segments, a rectangle in global display coordinates (points, top-left origin).
    public var target = CGRect(x: 0, y: 0, width: 1920, height: 1080)
    /// Mapped displays. Points falling between displays go to the nearest one.
    public var segments: [DisplaySegment] = []
    /// Pressure (0...1) needed to press the tip.
    public var tipThreshold = 0.10
    /// Click guard: how far (millimetres on the tablet) the pen may wobble after touching down before it
    /// becomes a drag. Measured on the tablet so it holds however small the area or large the screens. 0 = off.
    public var tapRadius = 0.2
    /// Physical size of the whole tablet surface, to turn pointer movement back into millimetres.
    public var tabletMM = CGSize(width: 224, height: 148)
    /// Right after touchdown the pen wobbles most, so the radius is larger for this long.
    public var tapGraceNs: UInt64 = 150_000_000
    public var doubleClickNs: UInt64 = 500_000_000
    /// Past a screen edge the pointer rests on it; sideways hover jitter under this (mm) is ignored.
    public var edgeRestMM = 0.5
    /// Where the area ends at the rim of the tablet there'd be nothing past its edge, so this much
    /// of the rim (mm) counts as past it: the pen can get the pointer to rest on the screen edge.
    public var edgeBandMM = 2.0
    public var upper: ButtonAction = .rightClick
    public var lower: ButtonAction = .middleClick
    public var eraser: ButtonAction = .leftClick
    /// Tablet mode: pointer events also carry pressure and tilt, and the pen announces itself
    /// (pen or eraser end) as it comes near and leaves. Off, apps only see a mouse.
    public var tabletEvents = false

    public init() {}
}

public enum PenEvent: Equatable, Sendable {
    /// `held` is a bitmask of mouse buttons currently down (bit n = button n).
    case move(CGPoint, held: UInt8)
    case down(button: Int, at: CGPoint, clicks: Int, held: UInt8)
    case up(button: Int, at: CGPoint, clicks: Int, held: UInt8)

    public var held: UInt8 {
        switch self {
        case let .move(_, held), let .down(_, _, _, held), let .up(_, _, _, held): held
        }
    }
}

/// Turns pen samples into pointer events: area mapping, tip threshold with hysteresis,
/// click guard (tap stability), side buttons and click counting.
/// Allocation-free per sample; meant to run on the real-time HID thread.
public struct PenProcessor {
    private enum Source: UInt8 { case tip = 1, eraser = 2, lower = 4, upper = 8 }
    private struct ClickRecord { var time: UInt64 = 0; var point = CGPoint.zero; var count = 0 }

    private var contact: Source?
    private var contactAction: ButtonAction = .nothing
    private var pinned = false
    /// Where the pointer is held while pinned: the touchdown, or the first tap of a double-click.
    private var anchor = CGPoint.zero
    /// Where the pen really came down; wobble is measured from here, not from a snapped `anchor`.
    private var touchdown = CGPoint.zero
    private var downTime: UInt64 = 0
    private var lowerAction: ButtonAction?
    private var upperAction: ButtonAction?
    /// Which sources hold each mouse button down.
    private var sources = SIMD8<UInt8>()
    private var held: UInt8 = 0
    private var clicks = ContiguousArray(repeating: ClickRecord(), count: 5)
    /// Something was emitted for the current sample.
    private var emitted = false
    /// Pressure and tilt that went out with the last event, for tablet mode.
    private var lastPressure = 0.0, lastTiltX = 0.0, lastTiltY = 0.0

    public private(set) var cursor: CGPoint?
    public var isTouching: Bool { contact != nil }
    public var isErasing: Bool { contact == .eraser }

    public init() {}

    /// Screen point for a sample, in global display coordinates.
    public static func map(_ s: PenSample, _ c: PenConfig) -> CGPoint {
        let (u, v) = oriented(s, c)
        return toScreen(layoutPoint(u: u, v: v, c), c)
    }

    private static func oriented(_ s: PenSample, _ c: PenConfig) -> (Double, Double) {
        c.leftHanded ? (1 - s.x, 1 - s.y) : (s.x, s.y)
    }

    /// The part of the tablet that maps onto the target: the area, drawn in from the rim by what's
    /// missing of `edgeBandMM` past each of its edges.
    public static func reach(_ c: PenConfig) -> CGRect {
        let bandX = c.edgeBandMM / max(c.tabletMM.width, 1), bandY = c.edgeBandMM / max(c.tabletMM.height, 1)
        let a = c.area
        let left = max(bandX - a.minX, 0), right = max(bandX - (1 - a.maxX), 0)
        let top = max(bandY - a.minY, 0), bottom = max(bandY - (1 - a.maxY), 0)
        return CGRect(x: a.minX + left, y: a.minY + top, width: a.width - left - right, height: a.height - top - bottom)
    }

    /// Point in layout space for a tablet position that is already oriented (left-handed applied).
    /// Unclamped, positions outside the area map past the edges of the target.
    public static func layoutPoint(u: Double, v: Double, _ c: PenConfig, clamped: Bool = true) -> CGPoint {
        let a = reach(c)
        var sx = (u - a.minX) / max(a.width, 1e-6)
        var sy = (v - a.minY) / max(a.height, 1e-6)
        if clamped {
            sx = min(max(sx, 0), 1)
            sy = min(max(sy, 0), 1)
        }
        return CGPoint(x: c.target.minX + sx * max(c.target.width - 1, 0),
                       y: c.target.minY + sy * max(c.target.height - 1, 0))
    }

    /// Layout space → global display coordinates, via the nearest display.
    public static func toScreen(_ p: CGPoint, _ c: PenConfig) -> CGPoint {
        place(p, c).point
    }

    /// The screen point for a layout point, and the layout → screen offset of the display it landed on.
    private static func place(_ p: CGPoint, _ c: PenConfig) -> (point: CGPoint, offset: CGVector) {
        guard !c.segments.isEmpty else { return (p, .zero) }
        var best = (point: p, offset: CGVector.zero), bestDistance = Double.infinity
        for seg in c.segments {
            let x = min(max(p.x, seg.layout.minX), seg.layout.maxX - 1)
            let y = min(max(p.y, seg.layout.minY), seg.layout.maxY - 1)
            let d = (x - p.x) * (x - p.x) + (y - p.y) * (y - p.y)
            if d < bestDistance {
                bestDistance = d
                let offset = CGVector(dx: seg.screen.minX - seg.layout.minX, dy: seg.screen.minY - seg.layout.minY)
                best = (CGPoint(x: x + offset.dx, y: y + offset.dy), offset)
                if d == 0 { break }
            }
        }
        return best
    }

    public mutating func process(_ s: PenSample, config c: PenConfig, now: UInt64, emit: (PenEvent) -> Void) {
        guard s.inRange else { releaseAll(emit: emit); return }
        emitted = false
        defer { if c.tabletEvents { carryPressureAndTilt(s, emit) } }
        let (u, v) = Self.oriented(s, c)
        let (p, offset) = Self.place(Self.layoutPoint(u: u, v: v, c), c)
        // Where the pen points on screen, past the edge when it's beyond the area or a display.
        let raw = Self.layoutPoint(u: u, v: v, c, clamped: false)
        let beyond = CGPoint(x: raw.x + offset.dx, y: raw.y + offset.dy)
        let k = Self.pointsPerMM(c)

        let pressed: Bool
        if s.pressure >= 0 {
            // Hysteresis so pressure hovering around the threshold doesn't chatter. A worn nib can
            // keep reporting some pressure after it lifts; the tablet's own tip switch still says it's up.
            pressed = s.pressure >= (contact == nil ? c.tipThreshold : max(c.tipThreshold * 0.75, 0.002))
                && (s.tipSwitch || !s.hasTipSwitch)
        } else {
            pressed = s.tipSwitch
        }

        // Lift.
        if let src = contact, !pressed {
            if !pinned { moveTo(p, emit) }
            if let mb = contactAction.mouseButton { release(src, mb, emit) }
            contact = nil
            pinned = false
        }

        // Movement. While pinned, the pointer stays at the touchdown point until the pen
        // clearly moves away; a tap with some wobble stays a clean click.
        if contact != nil {
            if pinned {
                let radius = now &- downTime < c.tapGraceNs ? c.tapRadius * 2.5 : c.tapRadius
                if Self.mm(p, touchdown, k) > radius { pinned = false }
            }
            if pinned { moveTo(anchor, emit) } else { follow(p, beyond: beyond, c, emit) }
        } else if !pressed {
            follow(p, beyond: beyond, c, emit)
        }

        // Touchdown.
        if contact == nil, pressed {
            let src: Source = s.eraser ? .eraser : .tip
            let action = src == .eraser ? c.eraser : .leftClick
            var point = p
            // Second tap of a double-click lands exactly on the first one.
            let snap = c.tapRadius * 2.5
            if snap > 0, let mb = action.mouseButton {
                let last = clicks[mb]
                if last.count > 0, now &- last.time <= c.doubleClickNs, Self.mm(p, last.point, k) <= snap { point = last.point }
            }
            moveTo(point, emit)
            contact = src
            contactAction = action
            pinned = c.tapRadius > 0
            anchor = point
            touchdown = p
            downTime = now
            if let mb = action.mouseButton { press(src, mb, c, now, emit) }
        }

        // Side buttons (ignored while the eraser end is in use).
        var lower = lowerAction, upper = upperAction
        side(.lower, isDown: s.barrel && !s.eraser, action: c.lower, state: &lower, c, now, emit)
        side(.upper, isDown: s.secondaryBarrel && !s.eraser, action: c.upper, state: &upper, c, now, emit)
        lowerAction = lower
        upperAction = upper
    }

    /// Tablet mode: pressure and tilt only reach apps on pointer events, and a pen holding still
    /// (or pinned by the click guard) makes none. When they change on the surface with nothing else
    /// to carry them, a move to where the pointer already is does. Not while hovering: tilt jitter
    /// would keep the pointer from ever resting, which edge-triggered UI like the Dock waits for.
    private mutating func carryPressureAndTilt(_ s: PenSample, _ emit: (PenEvent) -> Void) {
        let changed = s.pressure != lastPressure || s.tiltX != lastTiltX || s.tiltY != lastTiltY
        lastPressure = s.pressure; lastTiltX = s.tiltX; lastTiltY = s.tiltY
        guard changed, !emitted, contact != nil, let cur = cursor else { return }
        emit(.move(cur, held: held))
    }

    /// Lets go of everything, e.g. when the pen leaves the tablet or the driver is disabled.
    public mutating func releaseAll(emit: (PenEvent) -> Void) {
        if let src = contact, let mb = contactAction.mouseButton { release(src, mb, emit) }
        if let a = lowerAction, let mb = a.mouseButton { release(.lower, mb, emit) }
        if let a = upperAction, let mb = a.mouseButton { release(.upper, mb, emit) }
        contact = nil
        pinned = false
        lowerAction = nil
        upperAction = nil
    }

    private mutating func side(_ src: Source, isDown: Bool, action: ButtonAction, state: inout ButtonAction?,
                               _ c: PenConfig, _ now: UInt64, _ emit: (PenEvent) -> Void) {
        if isDown, state == nil {
            state = action
            if let mb = action.mouseButton { press(src, mb, c, now, emit) }
        } else if !isDown, let held = state {
            state = nil
            if let mb = held.mouseButton { release(src, mb, emit) }
        }
    }

    private mutating func press(_ src: Source, _ mb: Int, _ c: PenConfig, _ now: UInt64, _ emit: (PenEvent) -> Void) {
        let wasDown = sources[mb] != 0
        sources[mb] |= src.rawValue
        guard !wasDown else { return }
        held |= 1 << UInt8(mb)
        let at = cursor ?? anchor
        let last = clicks[mb]
        let nearby = Self.mm(at, last.point, Self.pointsPerMM(c)) <= max(0.5, c.tapRadius * 2.5)
        let count = last.count > 0 && now &- last.time <= c.doubleClickNs && nearby ? last.count + 1 : 1
        clicks[mb] = ClickRecord(time: now, point: at, count: count)
        emitted = true
        emit(.down(button: mb, at: at, clicks: count, held: held))
    }

    private mutating func release(_ src: Source, _ mb: Int, _ emit: (PenEvent) -> Void) {
        guard sources[mb] & src.rawValue != 0 else { return }
        sources[mb] &= ~src.rawValue
        guard sources[mb] == 0 else { return }
        held &= ~(1 << UInt8(mb))
        emitted = true
        emit(.up(button: mb, at: cursor ?? anchor, clicks: clicks[mb].count, held: held))
    }

    /// Moves the pointer. Where the pen points past an edge (of the area or of a display), the pointer
    /// rests on the edge and ignores small sideways jitter: a hovering pen never holds perfectly still,
    /// and the Dock (like other edge-triggered UI) waits for the pointer to come to rest before showing.
    private mutating func follow(_ p: CGPoint, beyond: CGPoint, _ c: PenConfig, _ emit: (PenEvent) -> Void) {
        let pinnedX = abs(beyond.x - p.x) >= 1, pinnedY = abs(beyond.y - p.y) >= 1
        guard pinnedX || pinnedY, let cur = cursor else { moveTo(p, emit); return }
        let k = Self.pointsPerMM(c)
        var q = p
        if !pinnedX { q.x = Self.deadband(cur.x, p.x, c.edgeRestMM * k.width) }
        if !pinnedY { q.y = Self.deadband(cur.y, p.y, c.edgeRestMM * k.height) }
        moveTo(q, emit)
    }

    /// Follows `target` but stays put while it's within `radius`, then trails it by `radius`.
    private static func deadband(_ current: Double, _ target: Double, _ radius: Double) -> Double {
        let d = target - current
        return abs(d) <= radius ? current : target - (d > 0 ? radius : -radius)
    }

    private mutating func moveTo(_ point: CGPoint, _ emit: (PenEvent) -> Void) {
        if let cur = cursor, abs(cur.x - point.x) < 0.01, abs(cur.y - point.y) < 0.01 { return }
        cursor = point
        emitted = true
        emit(.move(point, held: held))
    }

    /// Screen points per millimetre of pen travel, per axis (they differ without proportions).
    static func pointsPerMM(_ c: PenConfig) -> CGSize {
        CGSize(width: max(c.target.width - 1, 1) / max(c.area.width * c.tabletMM.width, 1e-6),
               height: max(c.target.height - 1, 1) / max(c.area.height * c.tabletMM.height, 1e-6))
    }

    /// Distance between two screen points as pen travel on the tablet, in millimetres.
    private static func mm(_ a: CGPoint, _ b: CGPoint, _ k: CGSize) -> Double {
        let dx = (a.x - b.x) / k.width, dy = (a.y - b.y) / k.height
        return (dx * dx + dy * dy).squareRoot()
    }
}
