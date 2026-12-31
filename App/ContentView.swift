import SwiftUI
import UniformTypeIdentifiers
import DomeCore

/// The app's window: pick a video, open the dome, and match it to a venue while inside.
struct ContentView: View {
    @Environment(DomePreviewModel.self) private var model
    @Environment(\.openImmersiveSpace) private var openImmersiveSpace
    @Environment(\.dismissImmersiveSpace) private var dismissImmersiveSpace
    @State private var isPicking = false
    @State private var isSwitchingSpace = false

    var body: some View {
        VStack(spacing: 24) {
            HStack(spacing: 16) {
                Button("Open Video…") { isPicking = true }
                Button("Dome Master Test") { Task { await model.openSample("dome-master-test") } }
                Button("360 Test") { Task { await model.openSample("equirect-test") } }
                Spacer()
                if model.isLoading { ProgressView() }
                Text(model.videoName ?? "No video").foregroundStyle(.secondary).lineLimit(1)
            }
            .disabled(model.isLoading)

            PlaybackControls()
                .disabled(model.videoName == nil || !model.isDomeOpen)

            CalibrationControls()

            Button(model.isDomeOpen ? "Leave Dome" : "Enter Dome") { Task { await toggleDome() } }
                .buttonStyle(.borderedProminent)
                .disabled(isSwitchingSpace || (model.videoName == nil && !model.isDomeOpen))
        }
        .padding(32)
        .frame(width: 860)
        .fileImporter(isPresented: $isPicking, allowedContentTypes: [.movie]) { result in
            switch result {
            case .success(let url): Task { await model.openPicked(url) }
            case .failure(let error): model.errorMessage = error.localizedDescription
            }
        }
        .alert("Something went wrong", isPresented: .constant(model.errorMessage != nil)) {
            Button("OK") { model.errorMessage = nil }
        } message: {
            Text(model.errorMessage ?? "")
        }
    }

    private func toggleDome() async {
        isSwitchingSpace = true
        defer { isSwitchingSpace = false }
        if model.isDomeOpen {
            await dismissImmersiveSpace()
        } else if case .error = await openImmersiveSpace(id: DomeView.spaceID) {
            model.errorMessage = "The dome could not be opened."
        }
    }
}

private struct PlaybackControls: View {
    @Environment(DomePreviewModel.self) private var model

    var body: some View {
        @Bindable var model = model
        HStack(spacing: 16) {
            Button(model.isPlaying ? "Pause" : "Play",
                   systemImage: model.isPlaying ? "pause.fill" : "play.fill") {
                if model.isPlaying { model.pause() } else { model.play() }
            }
            Button("Restart", systemImage: "gobackward") { model.restart() }
            Spacer()
            Picker("Source", selection: $model.source) {
                Text("Dome master").tag(DomeSourceProjection.fisheye)
                Text("360 equirect").tag(DomeSourceProjection.equirectangular)
            }
            .pickerStyle(.segmented)
            .frame(width: 320)
        }
        .labelStyle(.iconOnly)
    }
}

/// Live sliders for the dome and the seat.
private struct CalibrationControls: View {
    @Environment(DomePreviewModel.self) private var model

    var body: some View {
        @Bindable var model = model
        let config = model.config
        VStack(spacing: 12) {
            Grid(horizontalSpacing: 24, verticalSpacing: 8) {
                GridRow {
                    slider("Radius", $model.config.radiusMeters, DomeConfiguration.radiusRange, "m")
                    slider("Seat right", $model.config.seatRight,
                           config.seatRange(across: config.seatUp, config.seatForward), "m")
                }
                GridRow {
                    slider("Tilt", $model.config.tiltDegrees, DomeConfiguration.tiltRange, "°")
                    slider("Seat up", $model.config.seatUp,
                           config.seatRange(across: config.seatRight, config.seatForward), "m")
                }
                GridRow {
                    slider("Field of view", $model.config.fieldOfViewDegrees, DomeConfiguration.fieldOfViewRange, "°")
                    slider("Seat forward", $model.config.seatForward,
                           config.seatRange(across: config.seatRight, config.seatUp), "m")
                }
            }
            Button("Reset") { model.config = .fulldome }
        }
    }

    private func slider(_ label: String, _ value: Binding<Double>,
                        _ range: ClosedRange<Double>, _ unit: String) -> some View {
        HStack(spacing: 8) {
            Text(label).frame(width: 104, alignment: .leading)
            Slider(value: value, in: range).accessibilityLabel(label)
            Text("\(value.wrappedValue, specifier: "%.1f") \(unit)")
                .monospacedDigit()
                .frame(width: 64, alignment: .trailing)
        }
        .font(.callout)
    }
}
