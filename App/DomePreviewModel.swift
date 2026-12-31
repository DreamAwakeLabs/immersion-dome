import AVFoundation
import Observation
import DomeCore

/// The loaded video, its playback, and the dome it is shown on.
@MainActor
@Observable
final class DomePreviewModel {
    let player = AVPlayer()
    private(set) var videoName: String?
    private(set) var isLoading = false
    private(set) var isPlaying = false
    var errorMessage: String?
    /// Whether the dome's immersive space is open.
    var isDomeOpen = false

    var source = DomeSourceProjection.equirectangular
    /// Saved between launches, so a venue only has to be dialled in once.
    var config: DomeConfiguration {
        didSet {
            let clamped = config.clamped()
            if clamped != config { config = clamped; return }
            UserDefaults.standard.set(try? JSONEncoder().encode(config), forKey: Self.configKey)
        }
    }

    private static let configKey = "domeConfiguration"

    init() {
        let saved = UserDefaults.standard.data(forKey: Self.configKey)
            .flatMap { try? JSONDecoder().decode(DomeConfiguration.self, from: $0) }
        config = (saved ?? .fulldome).clamped()

        // Loop. The app has one player, so every "played to end" notification is its own.
        _ = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.restart() }
            }
    }

    // MARK: Loading

    /// Load one of the test patterns in App/Samples.
    func openSample(_ name: String) async {
        await open(named: name) {
            guard let url = Bundle.main.url(forResource: name, withExtension: "mp4") else {
                throw CocoaError(.fileNoSuchFile)
            }
            return url
        }
    }

    /// Load a video from the file picker. It is copied into the app's temporary folder first,
    /// because access to a picked file ends when the picker's security scope does.
    func openPicked(_ url: URL) async {
        await open(named: url.lastPathComponent) {
            // The previous copy goes first: 8K masters are large, and only one is ever needed.
            player.replaceCurrentItem(with: nil)
            return try await Task.detached { try Self.copyToTemporaryFolder(url) }.value
        }
    }

    private func open(named name: String, _ locate: @MainActor () async throws -> URL) async {
        isLoading = true
        videoName = nil
        pause()
        defer { isLoading = false }
        do {
            let asset = AVURLAsset(url: try await locate())
            guard try await asset.load(.isPlayable),
                  let track = try await asset.loadTracks(withMediaType: .video).first
            else { throw CocoaError(.fileReadCorruptFile) }
            let size = try await track.load(.naturalSize)
            source = .infer(width: size.width, height: size.height)
            player.replaceCurrentItem(with: AVPlayerItem(asset: asset))
            videoName = name
            if isDomeOpen { play() }
        } catch {
            player.replaceCurrentItem(with: nil)
            errorMessage = "\(name) could not be opened. \(error.localizedDescription)"
        }
    }

    nonisolated private static func copyToTemporaryFolder(_ url: URL) throws -> URL {
        let files = FileManager.default
        let folder = files.temporaryDirectory.appending(path: "Video", directoryHint: .isDirectory)
        try? files.removeItem(at: folder)
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        let isScoped = url.startAccessingSecurityScopedResource()
        defer { if isScoped { url.stopAccessingSecurityScopedResource() } }
        let copy = folder.appending(path: url.lastPathComponent)
        // Coordinated, so a file still in iCloud is downloaded first.
        var coordinationError: NSError?
        var copyResult = Result<Void, any Error>.success(())
        NSFileCoordinator().coordinate(readingItemAt: url, error: &coordinationError) { readable in
            copyResult = Result { try files.copyItem(at: readable, to: copy) }
        }
        if let coordinationError { throw coordinationError }
        try copyResult.get()
        return copy
    }

    // MARK: Playback

    func play() { player.play(); isPlaying = true }
    func pause() { player.pause(); isPlaying = false }
    func restart() { player.seek(to: .zero); play() }
}
