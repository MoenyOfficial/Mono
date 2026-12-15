# Mono

A free, open-source iPhone camera that gives your photos a film look and a frame. No paywall, no watermark, no account, no tracking. Mono never connects to the internet: everything happens on your phone.

## Features

- **Camera that fits your iPhone.** Mono checks what your phone has and shows only that: the lenses (.5×, 1×, 2×, 3×, 5×), smooth pinch zoom across them, flash, ProRAW on Pro models, and the highest resolution your camera supports.
- **Find the shot.** Tap the viewfinder button next to the shutter: Mono finds the best composition inside your view, dims the rest, marks it with a thin frame and draws a dashed line from the centre to it. A small capsule tells you what to do ("Hold steady", "Move right and up", "Zooming in", "Ready"). Once you are centred, it zooms in to the frame by itself; the phone taps softly when you are ready. The frame stays on the scene as you move. On iOS 18+ it also weighs Apple's on-device photo-quality score. Import a photo with the photo button at the top.
- **Shooting guide.** A thirds grid, a level, and one hint at a time ("Level the phone", "Subject cut off at edge", "Move subject to a third"). This runs on the phone with Apple's Vision framework.
- **Tap to focus**, then drag up or down to change brightness. Aspect ratios 3:4, 4:5, 1:1 and 9:16.
- **Your original is always safe.** Every shot is saved to Photos right away, full and uncropped. Edits are saved as a new photo.
- **Film looks:** Mono, N1600, P400, Relic and Warm Analog, plus exposure, contrast, fade, temperature, tint, vignette and grain.
- **Six frames:** Plain, White, Paper, Black, Negative (film strip) and Specs (camera, lens, aperture, shutter and ISO read from the photo).
- **Retro date stamp** in `'YY MM DD` or `DD.MM.YYYY`.
- **Suggestions:** Mono picks a crop, a look and a frame for each photo. You can change any of them.

Needs iOS 17 or later (iPhone XS / XR and newer).

## Install on your iPhone from Windows (free Apple Account)

1. **Download `Mono.ipa`** from the latest [Release](../../releases). Or open the newest successful run under [Actions](../../actions) and download the `Mono-ipa` artifact, then unzip it.
2. **Install iTunes and iCloud from apple.com**, not the Microsoft Store versions. Then install [Sideloadly](https://sideloadly.io).
3. **Plug in your iPhone**, open Sideloadly, drag `Mono.ipa` in, enter your Apple Account and press Start.
4. On the iPhone, go to **Settings › General › VPN & Device Management**, tap your Apple Account and choose **Trust**.
5. Go to **Settings › Privacy & Security › Developer Mode**, turn it on and restart the phone. iOS 16 and later need this for sideloaded apps.
6. With a free account, the app stops opening after **7 days**. Plug in again and repeat step 3 to re-sign it. Your photos are in the Photos app, so nothing is lost.

## Build on a Mac

```sh
brew install xcodegen
xcodegen generate
open Mono.xcodeproj
```

In Xcode, select the **Mono** target › Signing & Capabilities, choose your Personal Team, plug in your iPhone and press Run. The project is generated from `project.yml`; don't commit `Mono.xcodeproj`.

Each push to `main` runs the unit tests in the iOS Simulator and builds an unsigned `Mono.ipa` (see `.github/workflows/build.yml`). Pushing a tag `v*` attaches the IPA to a GitHub Release.

## Device test checklist

The camera can only be tested on a real iPhone. Before each release, check:

1. The permission prompt appears, and denying it shows the Settings button.
2. Only lenses this phone has appear as chips.
3. Pinch zoom is smooth across lenses.
4. Tap focus shows the reticle, and the drag changes brightness.
5. Flash Off/On/Auto works; flash is hidden on the front camera.
6. Each aspect masks the preview.
7. A shot appears in Photos immediately, uncropped.
8. RAW (Pro phones) appears in Photos as RAW + HEIC.
9. A phone call or switching apps, then coming back, resumes the preview.
10. A tilted phone shows "Level the phone", and the line goes white when level.
11. A subject near the edge shows the edge hint.
12. Importing a screenshot opens and saves with Specs.
13. A portrait suggests P400 and White.
14. Auto/Center switches the crop.
15. Every look and every frame works.
16. The date stamp shows both formats.
17. A 48MP save completes with progress shown.
18. Denying Photos access then saving shows the message, and the edit stays.
19. Find: "Hold steady", then "Finding a shot…"; the frame lands on a clear subject, the dashed line shrinks as you aim, and the capsule leads to "Ready" with a soft tap.
20. Find: once centred, Mono zooms in to the frame by itself (once); manual zooming keeps the frame on the same spot; pointing away shows "Lost the shot".

## License

MIT. See [LICENSE](LICENSE).
