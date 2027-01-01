# MiniTube

*[Português](README.pt.md)*

A light YouTube player for old Macs on which the browser stutters. It is a small native app (Objective-C, AVPlayer) with no web engine and no dependencies.

- Plays videos and playlists from a pasted URL, or from a search, with thumbnails and autoplay.
- Audio tracks (original or dubbed) and captions, with adjustable size, color, background and position.
- Copies the video's URL, from the start or at the current position.
- Full screen with bars that appear only under the mouse.
- Optional remote control from a phone on the same network, paired by QR code.
- Optional Google sign-in, to list your playlists and liked videos.
- English, Portuguese and Spanish, following the system language.

Developed and tested on a 2007 iMac (Core 2 Duo, 4 GB, OS X 10.11.6). Other Macs should work, but have not been tested. Live streams and videos that YouTube restricts may not play.

## Build

You need OS X 10.11 or later and Apple's compiler (Xcode 8 is the version used).

```sh
make            # builds build/MiniTube.app
make test       # unit tests, no network needed
make install    # copies it to /Applications, replacing any previous version
```

If the OS X firewall is on and you use the phone remote, run `tools/sign.sh create` once, before `make install`. It creates a free certificate, kept only on your Mac in `~/.minitube-sign`, so the firewall does not treat every build as a new app.

## Phone remote

It is off by default. Click the phone button, then scan the QR code with a phone on the same network. If OS X asks, allow incoming connections.

Only private network addresses are accepted, and commands need the secret in the QR code. Traffic is plain HTTP, not encrypted: use it only on networks you trust.

## Google sign-in

Everything else works without it. Google requires each app to have its own OAuth client, and none is included here. Create yours in the [Google Cloud console](https://console.cloud.google.com/auth/clients), with the YouTube Data API v3 enabled and the type "TVs and Limited Input devices", and choose its JSON file when the app asks. Access is read-only. Never commit that file.

## Notes

This project is not affiliated with YouTube or Google. It uses YouTube interfaces that are not documented and can stop working at any time. Check that your use complies with YouTube's terms.

License: [MIT](LICENSE).
