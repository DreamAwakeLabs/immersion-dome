import Foundation
import Testing
@testable import DomeCore

private let quarter = Double.pi / 2   // 90°: the spring line of a 180° dome

private func dot(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> Float { (a * b).sum() }
private func cross(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> SIMD3<Float> {
    SIMD3(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x)
}
private func near(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> Bool { dot(a - b, a - b) < 1e-10 }
private func near(_ a: SIMD2<Float>, _ b: SIMD2<Float>) -> Bool { ((a - b) * (a - b)).sum() < 1e-10 }

@Suite struct Projection {
    @Test func directionsFollowTheWorldAxes() {
        #expect(near(DomeGeometry.direction(polar: 0, azimuth: 0), SIMD3(0, 1, 0)))
        #expect(near(DomeGeometry.direction(polar: quarter, azimuth: 0), SIMD3(0, 0, -1)))
        #expect(near(DomeGeometry.direction(polar: quarter, azimuth: quarter), SIMD3(1, 0, 0)))
    }

    @Test func fisheyeHasZenithAtTheCentreAndFrontAtTheBottom() {
        func uv(_ polar: Double, _ azimuth: Double) -> SIMD2<Float> {
            DomeGeometry.fisheyeUV(polar: polar, azimuth: azimuth, rimPolar: quarter)
        }
        #expect(near(uv(0, 1), SIMD2(0.5, 0.5)))
        #expect(near(uv(quarter, 0), SIMD2(0.5, 1)))
        #expect(near(uv(quarter, .pi), SIMD2(0.5, 0)))
        #expect(near(uv(quarter, quarter), SIMD2(1, 0.5)))
        #expect(near(uv(quarter / 2, 0), SIMD2(0.5, 0.75)))   // equidistant: 45° is halfway out
    }

    @Test func aWideDomeMasterStillPutsItsRimOnTheFrameEdge() {
        let rim = 110 * Double.pi / 180
        #expect(near(DomeGeometry.fisheyeUV(polar: rim, azimuth: 0, rimPolar: rim), SIMD2(0.5, 1)))
    }

    @Test func equirectIsCentredStraightAheadWithTheZenithOnTop() {
        #expect(near(DomeGeometry.equirectUV(polar: quarter, azimuth: 0), SIMD2(0.5, 0.5)))
        #expect(near(DomeGeometry.equirectUV(polar: 0, azimuth: 0), SIMD2(0.5, 0)))
        #expect(near(DomeGeometry.equirectUV(polar: quarter, azimuth: quarter), SIMD2(0.75, 0.5)))
    }

    @Test func squareFramesAreDomeMasters() {
        #expect(DomeSourceProjection.infer(width: 4096, height: 4096) == .fisheye)
        #expect(DomeSourceProjection.infer(width: 3840, height: 1920) == .equirectangular)
        #expect(DomeSourceProjection.infer(width: 0, height: 0) == .equirectangular)
    }
}

@Suite struct Meshes {
    private let fisheye = DomeGeometry.fisheyeScreen(rimPolar: quarter)
    private let sphere = DomeGeometry.equirectScreen()
    private let surround = DomeGeometry.surround(rimPolar: quarter)

    @Test func areWellFormedUnitSphereMeshesFacingInward() {
        for mesh in [fisheye, sphere, surround] {
            #expect(!mesh.indices.isEmpty && mesh.indices.count.isMultiple(of: 3))
            #expect(mesh.positions.count == mesh.textureCoordinates.count)
            #expect(mesh.indices.allSatisfy { Int($0) < mesh.positions.count })
            #expect(mesh.positions.allSatisfy { abs(dot($0, $0) - 1) < 1e-5 })
            #expect(stride(from: 0, to: mesh.indices.count, by: 3).allSatisfy { t in
                let (a, b, c) = (mesh.positions[Int(mesh.indices[t])],
                                 mesh.positions[Int(mesh.indices[t + 1])],
                                 mesh.positions[Int(mesh.indices[t + 2])])
                return dot(cross(b - a, c - a), a + b + c) < 0
            })
        }
    }

    @Test func screenAndSurroundMeetAtTheSpringLine() {
        #expect(fisheye.positions.allSatisfy { $0.y > -1e-5 })
        #expect(fisheye.positions.contains { abs($0.y) < 1e-5 })
        #expect(surround.positions.allSatisfy { $0.y < 1e-5 })
    }

    @Test func fisheyeTextureCoordinatesStayInsideTheFrame() {
        #expect(fisheye.textureCoordinates.allSatisfy {
            $0.x >= -1e-5 && $0.x <= 1 + 1e-5 && $0.y >= -1e-5 && $0.y <= 1 + 1e-5
        })
    }

    @Test func equirectSeamIsDuplicated() {
        #expect(sphere.textureCoordinates.contains { $0.x == 0 })
        #expect(sphere.textureCoordinates.contains { $0.x == 1 })
    }
}

@Suite struct Calibration {
    @Test func defaultsAreALevelHemisphereSeenFromTheCentre() {
        let eye = SIMD3<Float>(0, 1.2, 0)
        #expect(DomeConfiguration.fulldome.fieldOfViewDegrees == 180)
        #expect(near(DomeConfiguration.fulldome.zenith, SIMD3(0, 1, 0)))
        #expect(DomeConfiguration.fulldome.center(forEye: eye) == eye)
    }

    @Test func tiltLeansTheZenithTowardTheFront() {
        #expect(near(DomeConfiguration(tiltDegrees: 30).zenith, SIMD3(0, Float(3).squareRoot() / 2, -0.5)))
    }

    @Test func theDomeMovesOppositeToTheSeat() {
        let seated = DomeConfiguration(seatRight: 1, seatUp: -2, seatForward: 3)
        #expect(near(seated.center(forEye: SIMD3(0, 1.2, 0)), SIMD3(-1, 3.2, 3)))
    }

    @Test func clampingPullsEveryFieldIntoRange() {
        let wild = DomeConfiguration(radiusMeters: 500, tiltDegrees: -10, fieldOfViewDegrees: 10,
                                     seatForward: 1000).clamped()
        #expect(wild == DomeConfiguration(radiusMeters: 30, tiltDegrees: 0, fieldOfViewDegrees: 120,
                                          seatForward: 27))
    }

    /// The app clamps on every slider change until nothing moves, so one pass has to be enough.
    @Test func clampingTwiceChangesNothing() {
        var random = SystemRandomNumberGenerator()
        for _ in 0..<10_000 {
            func value() -> Double { .random(in: -60...60, using: &random) }
            let once = DomeConfiguration(radiusMeters: value(), seatRight: value(), seatUp: value(),
                                         seatForward: value()).clamped()
            #expect(once.clamped() == once)
        }
    }

    /// Moving one seat slider to its end must not push the other two back.
    @Test func aSeatAtTheEndOfItsRangeIsLeftAlone() {
        var config = DomeConfiguration(seatUp: 2, seatForward: 6)
        config.seatRight = config.seatRange(across: config.seatUp, config.seatForward).upperBound
        #expect(config.clamped() == config)
        #expect(abs(config.seatRight - Double(41).squareRoot()) < 1e-9)
    }

    @Test func roundTripsThroughJSON() throws {
        let config = DomeConfiguration(radiusMeters: 12.5, tiltDegrees: 22, seatUp: -1)
        #expect(try JSONDecoder().decode(DomeConfiguration.self, from: JSONEncoder().encode(config)) == config)
    }
}
