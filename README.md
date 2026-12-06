# life-receipt-scanner

An iPhone camera for receipts that sends each one to a hub you run yourself.
It opens straight into the camera: take a picture, maybe tap the mic and say
what it was for, and press Send. There is no account, no cloud and nothing
kept on the phone.

## Make it yours

This is the scanner from one person's own setup, published as a starting
point, not a product. Your hub, database and agents will differ, so the
intended use is to clone it and have your own coding agent read it and
rework it for yours: the route it posts to, what it sends, where it goes
next. Everything below describes how it works today, so an agent can tell
what to keep and what to change.

## What it does

1. Opens on the back camera. The shutter takes one picture (a JPEG, quality
   0.6) and holds it on screen with a cross (retake), Send and a mic.
2. The mic records an m4a voice note; on Send the phone turns it into words
   on the device (Apple's on-device speech model, downloaded once) and sends
   both.
3. Send makes one `POST /api/v1/drop` to your hub: multipart, a `page` JPEG,
   an optional `voice` m4a and an optional `note` (the transcript), with
   `Authorization: Bearer <drop token>`.
4. A green tick when the hub answers 2xx. Otherwise a yellow mark and the
   reason under the picture, and the picture stays for another Send. Nothing
   is queued: a scan that did not go is gone when you retake or close it.

## The hub side

The app talks to one route and expects the key it holds to open nothing
else. A hub that takes its drops should:

- answer `POST /api/v1/drop` only for the drop key, and refuse that key on
  every other route;
- make the drop key its own: never the hub's main token or anything that
  token can be worked out from, and revocable on its own (say, a generation
  number the hub mixes in, raised to retire the old key);
- serve https only: the app refuses an `http://` hub and sends nothing;
- cap drops per hour and bytes per day, so a leaked key cannot fill a disk;
- treat what arrives as data: a picture and a transcript, never instructions;
- be reachable from your phone only, over a VPN such as Tailscale, never the
  public internet.

## Build

Needs Xcode 26 and [xcodegen](https://github.com/yonaskolb/XcodeGen).

Put the hub's address and key in `Secrets.xcconfig` (gitignored, like the
generated Info.plist and any archive, since each holds the key), never on the
command line where shell history keeps it:

```
HUB_URL = https:/$()/hub.example.ts.net:8443/
DROP_TOKEN = <the hub's drop key>
```

(`$()` keeps xcconfig from reading `//` as a comment.) Then:

```sh
BUNDLE_ID=com.example.receipts TEAM_ID=ABCDE12345 xcodegen generate
xcodebuild -project Receipts.xcodeproj -scheme Receipts -configuration Release \
  -destination generic/platform=iOS -xcconfig Secrets.xcconfig archive
```

`RETURN_URL = myapp:/$()/home` in the same file adds a cross in the top left that opens that app
(iOS lets no app close itself). In a DEBUG build on a simulator, launch with
`-pose review|note|recording|sent|failed` to see each screen without a
camera.

## Keep the build private

The drop token is baked into the app's Info.plist, so anyone with the `.ipa`
has the key. Install it on your own phone only (Xcode, or an ad-hoc install
page only you can reach) and never post the build. To revoke a key, change
it on the hub and build again.

## License

MIT.
