# Media

This folder contains the presentation video and its poster.

- `guez-demo.mp4`: 1920x1080, 30 fps, 21 seconds, H.264, silent.
- `guez-demo-poster.png`: 1920x1080 poster frame used in the README.

The hero image and UI screenshots are in `docs/screenshots`.

## How it was generated

1. Render the real UI from deterministic demo data:

```sh
BIN=./dist-lab/guez-lab.app/Contents/MacOS/guez-lab
$BIN --snapshot docs/screenshots --target bar --demo
$BIN --snapshot docs/screenshots --target compact --demo
$BIN --snapshot docs/screenshots --target hover --demo
$BIN --snapshot docs/screenshots --target popover --demo
$BIN --snapshot docs/screenshots --target settings --tab 0 --demo
$BIN --snapshot docs/screenshots --target settings --tab 1 --demo
$BIN --snapshot docs/screenshots --target settings --tab 2 --demo
$BIN --snapshot docs/screenshots --target settings --tab 3 --demo
$BIN --snapshot docs/screenshots --target settings --tab 2 --demo --secret-mode command
$BIN --snapshot docs/screenshots --target settings --tab 2 --demo --secret-mode environment
$BIN --snapshot docs/screenshots --target popover --demo --empty
```

2. Compose the hero image, poster and video with `Tools/make-media.swift`:

```sh
swiftc -O -swift-version 5 Tools/make-media.swift \
  -framework AVFoundation -framework CoreMedia -framework CoreVideo \
  -framework ImageIO -framework UniformTypeIdentifiers \
  -framework CoreText -framework CoreGraphics -framework AppKit \
  -o /tmp/make-media
/tmp/make-media docs/screenshots docs/media
```

The tool uses CoreGraphics and CoreText for the frames and AVAssetWriter for H.264 encoding. No external video tools are required.

## Verification

The video was checked with AVFoundation: duration 21.0 s, one video track, 1920x1080, 30 fps, 630 frames decoded without error. Frames at 1.5, 4.8, 8.2, 12.5, 16.5 and 19.6 seconds were extracted and reviewed.
