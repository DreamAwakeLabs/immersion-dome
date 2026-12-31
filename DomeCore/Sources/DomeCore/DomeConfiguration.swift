import Foundation

// World axes match RealityKit: +X right, +Y up, -Z forward.

/// The physical dome and where the viewer sits in it. Defaults follow the common fulldome
/// delivery format: a 180° fisheye on a level hemisphere, seen from the centre.
public struct DomeConfiguration: Codable, Sendable, Equatable {
    /// Dome screen radius in metres.
    public var radiusMeters: Double
    /// How far the zenith leans toward the front, which lowers the front edge
    /// (0 = level planetarium dome, 15 to 30 = typical tilted theatre).
    public var tiltDegrees: Double
    /// Angular coverage of the dome screen, and of the fisheye dome master that fills it.
    public var fieldOfViewDegrees: Double
    /// The viewer's eye relative to the centre of the dome's sphere, in metres. On a 180° dome
    /// that is the centre of its base.
    public var seatRight: Double
    public var seatUp: Double
    public var seatForward: Double

    public init(radiusMeters: Double = 10, tiltDegrees: Double = 0,
                fieldOfViewDegrees: Double = 180,
                seatRight: Double = 0, seatUp: Double = 0, seatForward: Double = 0) {
        self.radiusMeters = radiusMeters
        self.tiltDegrees = tiltDegrees
        self.fieldOfViewDegrees = fieldOfViewDegrees
        self.seatRight = seatRight
        self.seatUp = seatUp
        self.seatForward = seatForward
    }

    public static let fulldome = DomeConfiguration()

    public static let radiusRange = 2.0...30.0
    public static let tiltRange = 0.0...45.0
    public static let fieldOfViewRange = 120.0...240.0

    /// Largest distance in metres from the dome centre to the seat: 90% of the radius, so the
    /// viewer stays inside the screen.
    public var seatLimit: Double { radiusMeters * 0.9 }

    /// How far the seat can move along one axis before it reaches `seatLimit`, given its offsets
    /// on the other two. Never quite zero, so a slider always has a range.
    public func seatRange(across a: Double, _ b: Double) -> ClosedRange<Double> {
        let room = max(seatLimit * seatLimit - a * a - b * b, 0.01).squareRoot()
        return -room...room
    }

    /// The configuration with every field pulled into its supported range.
    public func clamped() -> DomeConfiguration {
        func clamp(_ value: Double, _ range: ClosedRange<Double>) -> Double {
            min(max(value, range.lowerBound), range.upperBound)
        }
        var result = self
        result.radiusMeters = clamp(radiusMeters, Self.radiusRange)
        result.tiltDegrees = clamp(tiltDegrees, Self.tiltRange)
        result.fieldOfViewDegrees = clamp(fieldOfViewDegrees, Self.fieldOfViewRange)
        let distance = (seatRight * seatRight + seatUp * seatUp + seatForward * seatForward).squareRoot()
        // The tolerance keeps rounding from pulling an already clamped seat in again.
        if distance > result.seatLimit * (1 + 1e-9) {
            let scale = result.seatLimit / distance
            result.seatRight *= scale
            result.seatUp *= scale
            result.seatForward *= scale
        }
        return result
    }

    /// Angle from the zenith to the dome's rim (half the field of view), in radians.
    public var rimPolar: Double { fieldOfViewDegrees / 2 * .pi / 180 }

    /// Unit vector from the dome centre to its zenith, leaning toward the front by the tilt.
    public var zenith: SIMD3<Float> {
        let tilt = tiltDegrees * .pi / 180
        return SIMD3(0, Float(cos(tilt)), Float(-sin(tilt)))
    }

    /// World position of the dome's centre for a viewer whose eye is at `eye`.
    public func center(forEye eye: SIMD3<Float>) -> SIMD3<Float> {
        eye - SIMD3(Float(seatRight), Float(seatUp), Float(-seatForward))
    }
}
