# Receipt Scanner

An iPhone app that sends receipt photos and voice notes to the life agents.

It opens straight into the camera. A tap sends the picture; a hold adds a
voice note, turned into words on the phone. Everything goes to your own hub
over Tailscale, to one route (`POST /api/v1/drop`) with a key that can do
nothing else. Whatever can't reach the hub waits on the phone and goes when
the app comes forward again.

## Stack

- Swift 6, SwiftUI, AVFoundation, Speech; iOS 26
- [XcodeGen](https://github.com/yonaskolb/XcodeGen): `project.yml` is the
  project, the `.xcodeproj` is generated

## Run

```
brew install xcodegen
xcodegen generate
open Receipts.xcodeproj
```

A plain build has no hub address or key, so it says "Not set up" and keeps
its scans on the phone. The life hub's ship passes both in as
`LIFE_HUB_URL` and `LIFE_DROP_TOKEN` and installs it over the air.

## Layout

- `Sources/ReceiptsApp.swift` - app entry, hub config
- `Sources/CameraScreen.swift` - the one screen
- `Sources/Camera.swift`, `Sources/VoiceNote.swift` - capture
- `Sources/Scanner.swift` - state, sending
- `Sources/Outbox.swift` - scans waiting for the hub
- `project.yml`, `Info.plist`, `Resources/` - project, permissions, icon

## Status

Private, in use by its author since November 2026.

## License

All rights reserved.
