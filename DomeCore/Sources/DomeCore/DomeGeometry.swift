import Foundation

// Angles on the dome: `polar` is measured from the zenith (0 = straight up the dome axis),
// `azimuth` from the dome's front toward the audience's right.

/// How the source video's pixels are laid out.
public enum DomeSourceProjection: Sendable {
    /// Dome master: a circular azimuthal-equidistant fisheye in a square frame, with the zenith
    /// at the centre and the dome's front at the bottom of the frame.
    case fisheye
    /// Full 360×180 equirectangular. The dome shows the part of the sphere it covers.
    case equirectangular

    /// Guess from the frame size: square frames are dome masters, anything else is treated as
    /// equirectangular.
    public static func infer(width: Double, height: Double) -> DomeSourceProjection {
        guard width > 0, height > 0 else { return .equirectangular }
        return abs(width / height - 1) < 0.05 ? .fisheye : .equirectangular
    }
}

/// Indexed triangle mesh on the unit sphere, wound to be seen from the inside.
public struct DomeMesh: Sendable, Equatable {
    public var positions: [SIMD3<Float>] = []
    /// Image-space texture coordinates: origin top-left, u right, v down.
    public var textureCoordinates: [SIMD2<Float>] = []
    public var indices: [UInt32] = []
}

public enum DomeGeometry {
    /// Unit direction for a point on the dome.
    public static func direction(polar: Double, azimuth: Double) -> SIMD3<Float> {
        SIMD3(Float(sin(polar) * sin(azimuth)),
              Float(cos(polar)),
              Float(-sin(polar) * cos(azimuth)))
    }

    /// Dome-master pixel for a direction. The distance from the frame centre grows linearly
    /// with the polar angle, and the rim lands on the inscribed circle.
    public static func fisheyeUV(polar: Double, azimuth: Double, rimPolar: Double) -> SIMD2<Float> {
        let r = polar / rimPolar * 0.5
        return SIMD2(Float(0.5 + r * sin(azimuth)), Float(0.5 + r * cos(azimuth)))
    }

    /// Equirect pixel for a direction: the frame centre is straight ahead, the zenith is the
    /// top row, and the wrap seam (azimuth -π and π) is directly behind the viewer.
    public static func equirectUV(polar: Double, azimuth: Double) -> SIMD2<Float> {
        SIMD2(Float(0.5 + azimuth / (2 * .pi)), Float(polar / .pi))
    }

    /// A band of the unit sphere between two polar angles, as a grid of rings and segments. The
    /// column behind the viewer is duplicated so wrapped textures don't smear across the seam.
    /// `uv` receives (polar, azimuth) with azimuth in -π...π.
    public static func band(fromPolar: Double, toPolar: Double, rings: Int = 48, segments: Int = 128,
                            uv: (_ polar: Double, _ azimuth: Double) -> SIMD2<Float>) -> DomeMesh {
        var mesh = DomeMesh()
        guard toPolar > fromPolar, rings > 0, segments > 2 else { return mesh }
        func polar(_ ring: Int) -> Double {
            fromPolar + (toPolar - fromPolar) * Double(ring) / Double(rings)
        }
        for ring in 0...rings {
            for segment in 0...segments {
                let azimuth = -Double.pi + 2 * .pi * Double(segment) / Double(segments)
                mesh.positions.append(direction(polar: polar(ring), azimuth: azimuth))
                mesh.textureCoordinates.append(uv(polar(ring), azimuth))
            }
        }
        let poleEpsilon = 1e-9
        let stride = UInt32(segments + 1)
        for ring in 0..<rings {
            for segment in 0..<segments {
                let a = UInt32(ring) * stride + UInt32(segment)   // upper-left, seen from inside
                let b = a + 1                                     // upper-right
                let c = a + stride                                // lower-left
                let d = c + 1                                     // lower-right
                // Counter-clockwise from inside. At a pole one edge collapses, so its triangle
                // is skipped.
                if polar(ring + 1) < .pi - poleEpsilon { mesh.indices += [a, c, d] }
                if polar(ring) > poleEpsilon { mesh.indices += [a, d, b] }
            }
        }
        return mesh
    }

    /// Screen for a fisheye dome master: the dome cap itself.
    public static func fisheyeScreen(rimPolar: Double) -> DomeMesh {
        band(fromPolar: 0, toPolar: rimPolar) { fisheyeUV(polar: $0, azimuth: $1, rimPolar: rimPolar) }
    }

    /// Screen for an equirect source: the whole sphere. The app keeps it level with the world
    /// and hides everything outside the dome with `surround`.
    public static func equirectScreen() -> DomeMesh {
        band(fromPolar: 0, toPolar: .pi, rings: 96, uv: equirectUV)
    }

    /// Everything that isn't dome screen, from the rim down to the nadir: the opaque mask just
    /// inside an equirect sphere.
    public static func surround(rimPolar: Double) -> DomeMesh {
        band(fromPolar: rimPolar, toPolar: .pi) { _, _ in .zero }
    }
}
