# Media

This folder contains the presentation video and its poster.

- `guez-demo.mp4`: 1920x1080, 60 fps, 24 seconds, H.264 High, silent.
- `guez-demo-poster.png`: 1920x1080 poster frame used in the README.

The hero image and UI screenshots are in `docs/screenshots`.

Visual direction: flat ink `#0B0B0B`, panels `#141414`, 1 px borders `#262626`, cream `#F4F2EA`, coral `#E2664B`, Unbounded and Rubik. Square corners, no gradients, no halos, no grid, no shadows, no generated images. Every capture comes from the real app in demo mode. The hero and video mention 19 providers: plans, balances and API spend.

## How it was generated

1. Render the real UI from deterministic demo data (3x snapshots):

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

The settings snapshots are written as `settings-0.png` to `settings-3.png`; rename them to `settings-plans.png`, `settings-colors.png`, `settings-accounts.png` and `settings-general.png`, and keep the command, environment and onboarding captures as `settings-accounts-command.png`, `settings-accounts-env.png` and `onboarding.png`.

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

The video was checked with ffprobe and ffmpeg: duration 24.0 s, one video track, no audio, 1920x1080, 60 fps, H.264 High, yuv420p, 1440 frames decoded without error. Frames at 1.5, 5.5, 9.8, 13.8, 17.8 and 22.0 seconds were extracted and reviewed. Text contrast on ink: cream 17.56:1, muted 6.96:1, faint 5.66:1, coral 5.84:1.
