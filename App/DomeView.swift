import SwiftUI
import RealityKit
import DomeCore

/// The virtual theatre: a real-scale dome screen around the viewer with the video on it.
///
/// - A dome master is mapped straight onto the dome cap, so it tilts with the dome.
/// - A 360 equirect is shown on a full sphere that stays level with the world, and a black
///   surround hides everything outside the dome, tilted or not.
///
/// Meshes have unit radius. Radius, tilt and seat are entity transforms, so only a new source
/// layout or field of view rebuilds geometry.
struct DomeView: View {
    static let spaceID = "dome"

    @Environment(DomePreviewModel.self) private var model

    /// Assumed seated eye height above the floor, which is the space's origin. Head tracking
    /// stays live, so the viewer can also lean or walk away from the seat.
    private static let eye = SIMD3<Float>(0, 1.2, 0)

    var body: some View {
        RealityView { content in
            let root = Entity()
            root.addChild(ModelEntity())   // children[0]: the video screen
            root.addChild(ModelEntity())   // children[1]: the black surround (equirect only)
            content.add(root)
            // A dark disc on the real floor, small enough not to hide a tilted dome's front edge.
            content.add(ModelEntity(mesh: .generateCylinder(height: 0.02, radius: 1),
                                    materials: [UnlitMaterial(color: UIColor(white: 0.05, alpha: 1))]))
            layout(root)
        } update: { content in
            if let root = content.entities.first { layout(root) }
        }
        // Presence follows the space itself, so leaving with the Digital Crown counts too.
        .onAppear {
            model.isDomeOpen = true
            model.play()
        }
        .onDisappear {
            model.isDomeOpen = false
            model.pause()
        }
    }

    private func layout(_ root: Entity) {
        let config = model.config
        let radius = Float(config.radiusMeters)
        let tilt = simd_quatf(from: [0, 1, 0], to: config.zenith)
        let screen = root.children[0], surround = root.children[1]

        switch model.source {
        case .fisheye:
            setMesh(of: screen, key: "fisheye-\(config.fieldOfViewDegrees)",
                    DomeGeometry.fisheyeScreen(rimPolar: config.rimPolar)) { VideoMaterial(avPlayer: model.player) }
            screen.orientation = tilt
        case .equirectangular:
            setMesh(of: screen, key: "equirect",
                    DomeGeometry.equirectScreen()) { VideoMaterial(avPlayer: model.player) }
            setMesh(of: surround, key: "surround-\(config.fieldOfViewDegrees)",
                    DomeGeometry.surround(rimPolar: config.rimPolar)) { UnlitMaterial(color: .black) }
            screen.orientation = simd_quatf(angle: 0, axis: [0, 1, 0])
        }
        surround.isEnabled = model.source == .equirectangular

        root.position = config.center(forEye: Self.eye)
        screen.scale = SIMD3(repeating: radius)
        surround.scale = SIMD3(repeating: radius * 0.995)   // just inside the video sphere
        surround.orientation = tilt
    }

    /// Give `entity` the mesh for `key` unless it already has it (the key is kept in the
    /// entity's name). The material is made once and survives mesh swaps, so dragging a slider
    /// never re-attaches the video.
    private func setMesh(of entity: Entity, key: String, _ makeMesh: @autoclosure () -> DomeMesh,
                         material makeMaterial: () -> any RealityKit.Material) {
        guard entity.name != key else { return }
        let mesh = makeMesh()
        var descriptor = MeshDescriptor(name: key)
        descriptor.positions = MeshBuffers.Positions(mesh.positions)
        // DomeCore's v points down; RealityKit's texture origin is bottom-left.
        descriptor.textureCoordinates = MeshBuffers.TextureCoordinates(
            mesh.textureCoordinates.map { SIMD2($0.x, 1 - $0.y) })
        descriptor.primitives = .triangles(mesh.indices)
        guard let resource = try? MeshResource.generate(from: [descriptor]) else { return }
        entity.name = key

        if var model = entity.components[ModelComponent.self] {
            model.mesh = resource
            entity.components.set(model)
        } else {
            entity.components.set(ModelComponent(mesh: resource, materials: [makeMaterial()]))
        }
    }
}
