# Immersion Dome

Dome Preview is a dome simulator for Apple Vision Pro. Stand inside a virtual fulldome theatre and watch your video on the dome at real scale, as a seated audience would see it. Use it to judge framing, tilt and sightlines before a show reaches a venue.

> **Part of the Dream Awake Labs ecosystem.** This open source viewer is one of a set of immersive tools made by [Dream Awake Labs](https://dreamawakelabs.com). It only plays finished video. The 360 content it was built for is produced on our platform, with a proprietary content pipeline for making immersive films for domes. That pipeline isn't part of this repository.

It plays two kinds of video from a local file:

- **Dome master:** a square fisheye frame, the usual fulldome delivery format.
- **360 equirect:** a 2:1 panorama. The dome shows the part of it that the screen would cover.

## Requirements

- A Mac with Xcode 26 or later and the visionOS platform installed
- [XcodeGen](https://github.com/yonaskolb/XcodeGen), which writes the Xcode project from `project.yml`
- visionOS 26 or later, on Apple Vision Pro or in the simulator

There are no third-party packages.

## Run it

```bash
brew install xcodegen
xcodegen generate
open DomePreview.xcodeproj
```

Pick the visionOS simulator and press Run. For a headset, first set `PRODUCT_BUNDLE_IDENTIFIER` to your own and add your `DEVELOPMENT_TEAM` in `project.yml`, then generate again.

In the app:

1. Choose **Open Video…**, or one of the two built-in test patterns.
2. Choose **Enter Dome**. The window stays with you as the control panel.
3. Match the sliders to your venue. They are saved between launches.

To get your own video onto the headset, AirDrop it or save it to iCloud Drive. Any format that AVFoundation plays will work, at any resolution and frame rate the device can decode. The app copies the file into its temporary folder and keeps only the latest one.

## Controls

| Control | Default | Range | What it does |
|---|---|---|---|
| Source | Guessed | Dome master or 360 equirect | How the frame is laid out. Square frames are treated as dome masters, anything else as equirect. |
| Radius | 10 m | 2 to 30 m | Radius of the dome screen |
| Tilt | 0° | 0 to 45° | Leans the top of the dome toward the front, which lowers the front edge |
| Field of view | 180° | 120 to 240° | How much of the sphere the screen covers, and the angle a dome master is stretched across |
| Seat right, up, forward | 0 m | Up to 90% of the radius from the centre | Your eye relative to the centre of the dome's sphere, which is the centre of the base on a 180° dome. A smaller radius pulls the seat in. |
| Reset | | | Returns to a level 180° dome seen from the centre |

The dome is placed for a seated eye height of 1.2 m. Head tracking stays live, so you can lean or walk away from the seat.

## Check the calibration

![Both test patterns seen from the centre seat](docs/test-patterns-from-the-seat.png)

These are computed from the app's own geometry, not captured on a headset. On the left is the dome master on a level dome. On the right is the equirect on a dome tilted 25°.

- **FRONT** is ahead of you, upright and not mirrored, and **RIGHT** is on your right.
- The dome master's rings are 15° apart and centred overhead. Raising **Tilt** brings the centre down toward the front.
- The equirect's thick line is its horizon. It sits on the dome's edge at 0° tilt and stays level when you tilt the dome.

`tools/make_test_patterns.sh` regenerates both patterns with ffmpeg.

## How the projection works

Every point on the dome is described by two angles: `polar`, measured from the zenith, and `azimuth`, measured from the front toward the audience's right. World axes are RealityKit's: +X right, +Y up, −Z forward.

```
direction = ( sin(polar)·sin(azimuth), cos(polar), −sin(polar)·cos(azimuth) )
```

**Dome master.** The frame is an azimuthal-equidistant fisheye: distance from the centre grows linearly with the polar angle. The zenith is the frame centre, the front is the bottom, and the rim is the inscribed circle.

```
r = polar / (field of view / 2) · 0.5
u = 0.5 + r·sin(azimuth)
v = 0.5 + r·cos(azimuth)        (v points down)
```

The video goes straight onto the dome cap, so it tilts with the dome.

**360 equirect.** Longitude and latitude map linearly to the frame, with straight ahead at the centre.

```
u = 0.5 + azimuth / 2π
v = polar / π
```

The video goes on a full sphere that stays level with the world. A black surround just inside it hides everything outside the dome.

The meshes have unit radius. Radius, tilt and seat are transforms on top, so moving a slider doesn't rebuild geometry, except for field of view.

## Code

| Path | What it is |
|---|---|
| `DomeCore/` | The projection and calibration math as a Swift package with no Apple frameworks |
| `App/DomeView.swift` | The immersive space: DomeCore meshes with RealityKit's `VideoMaterial` |
| `App/DomePreviewModel.swift` | Video loading, playback and saved settings |
| `App/ContentView.swift` | The window and its controls |

Run the geometry tests with `cd DomeCore && swift test`.

## What isn't included

This is a viewer for finished video. It doesn't create, stitch, convert or upscale footage, and it has no 3D reconstruction, accounts or cloud services. Stereoscopic video isn't supported.

## License

[Apache License 2.0](LICENSE)
