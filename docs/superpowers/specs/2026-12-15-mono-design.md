# Mono — Design (v1: Camera + Looks + Frames)

Date: 2026-12-15 · Status: draft for approval

## 1. Intent

Mono is a free, MIT-licensed, native iOS camera and photo-framing app: an honest alternative to paid "aesthetic camera" apps. No paywalls, watermarks, tracking, accounts or network calls. Everything happens on the phone.

It serves two audiences equally: the owner as their daily camera, and anyone on GitHub who wants to clone, build and sideload it.

**Success for v1:** the owner installs Mono on their iPhone from Windows, shoots a photo with real lens/exposure control, gives it a film look and one of six frames, and saves the result to Photos.

## 2. Goals, non-goals, anti-goals

**Goals (v1)**
- Native camera: lens switching, zoom, tap-to-focus/expose, exposure bias, flash, aspect ratios, ProRAW where supported, save to Photos.
- Import an existing photo from the library.
- Film looks: 5 presets + adjustments.
- Six frames + optional date stamp, rendered at full resolution.
- On-device scene assistant: live shooting guide, auto-crop, look suggestion.
- Builds entirely on GitHub Actions (no Mac owned), producing an unsigned `.ipa` the owner installs with Sideloadly.

**Non-goals (later phases, not v1)**
- Pose guides (Phase 2). (The grid and level come in v1 as part of the shooting guide.)
- AI that edits pixels (relighting, object removal, generative fill) or any cloud AI.
- Local project library with JSON sidecars / re-editing later (Phase 5).
- Film look shown live in the viewfinder (see §6, decision D1).
- Video, Live Photos, iPad layout, localization.

**Anti-goals (failure even if it "works")**
- Any network request, analytics, ads, account, watermark or paywall.
- Losing a captured photo because the user didn't tap Save.
- Needing a paid Apple Developer account or a Mac to get it on a phone.
- Copying another app's name, icons, artwork or branding.

## 3. Constraints

- **No Mac.** All compiling, testing and packaging happens on GitHub Actions `macos` runners. The repo is public (free unlimited macOS minutes).
- **Free Apple Account via Sideloadly.** CI produces an *unsigned* `.ipa`; Sideloadly signs it on Windows. Apps expire after 7 days and must be re-signed. No paid capabilities (no iCloud, push, App Groups, Apple Pay, etc.).
- **iOS 17+**, Swift 5.9+, SwiftUI, AVFoundation, CoreImage, Photos/PhotosUI. No third-party dependencies in the app.
- **Camera can only be tested by the owner on device.** CI can only compile and run unit tests in the iOS Simulator (no camera there).
- ProRAW only exists on iPhone 12 Pro and later Pro models; the toggle hides itself elsewhere (no plain Bayer RAW, by owner's choice).

## 4. Approaches considered (project setup)

1. **XcodeGen — chosen.** A short `project.yml` describes targets; CI installs XcodeGen (`brew install xcodegen`), generates `Mono.xcodeproj`, builds, tests and packages. Mac users run `xcodegen` locally. Chosen because the `.xcodeproj` file is large and fragile to edit without Xcode; with XcodeGen it is never committed or hand-edited.
2. Hand-written `.xcodeproj` — rejected: every new file means blind edits to a fragile file; errors surface only in CI.
3. Swift Package app (`.swiftpm`) — rejected: packaging into an installable `.ipa` with Info.plist permissions is awkward and poorly documented.

## 5. What the user sees

### Viewfinder (app launch screen, dark `#0A0A0A`)
```
┌─────────────────────────────┐
│ ⚡Auto     3:4      RAW      │  top bar: flash · aspect · RAW (Pro only)
│ ┌─────────────────────────┐ │
│ │                         │ │
│ │     live preview        │ │  tap = focus+expose reticle
│ │     (cropped to aspect) │ │  vertical drag after tap = exposure bias
│ │                         │ │  pinch = zoom
│ └─────────────────────────┘ │
│     .5×   [1×]   3×    ⟲     │  lens chips (only lenses this phone has) · front/back
│  [▢]       ( ◯ )      [thumb]│  import · shutter · last shot → editor
└─────────────────────────────┘
```
- Shutter: captures, **immediately saves the original to Photos** (with full EXIF; DNG too when RAW is on), then shows the thumbnail. Tapping the thumbnail opens the Editor on that shot.
- Import (`PhotosPicker`, `preferredItemEncoding: .current`) loads the file as `Data` (never as `Image`/`UIImage`, which drops EXIF) and opens the Editor on it (no library-read permission needed). Imported photos default to their own aspect ratio (no crop).
- In the Simulator / no camera: preview area shows "No camera available" and import still works.
- Permission denied: preview area explains and offers a button to open Settings.

### Editor
```
┌─────────────────────────────┐
│ ✕                     Save  │
│ ┌─────────────────────────┐ │
│ │  photo with look + frame │ │  live (downscaled) preview
│ └─────────────────────────┘ │
│   Look   Adjust   Frame     │  segmented tabs
│ (Mono)(N1600)(P400)(Relic)(Warm)│  Look: preset chips
│  Adjust: exposure · contrast · fade · temp · tint · vignette · grain sliders
│  Frame: Plain White Paper Black Negative Specs  + Date stamp toggle & format
└─────────────────────────────┘
```
- Save renders at full resolution and adds a **new** photo to Photos (the original stays untouched). Brief "Saved" confirmation.
- ✕ discards edits (the original is already safe in Photos).

## 6. Behaviour and rules

**Device adaptation (owner's requirement: "compatible with each device it's on")**
- Mono never hard-codes iPhone models. On launch, and again on every camera flip, it probes the device and builds a single `DeviceCapabilities` value. Every control is shown, hidden or limited based only on that value.
- Probed at runtime: which back cameras exist (ultra-wide / wide / tele) and the zoom switch-over points; the 2× crop option (main-sensor resolution ≥24MP); the max photo dimensions; ProRAW support; flash; the exposure-bias and zoom ranges; focus point-of-interest support; whether a camera exists at all (the Simulator, or a camera blocked by restrictions).
- Examples: iPhone SE → only `1×`, no RAW. iPhone 13 (non-Pro) → `.5× 1×`, 12MP, no RAW. iPhone 15 Pro → `.5× 1× 2× 3×`, 48MP, ProRAW. Front camera → `1×` only, no RAW, flash hidden unless the device reports front flash support.
- Minimum iOS 17 (iPhone XS / XR and later). Older iPhones can't install it.
- A unit test feeds a few fake capability sets into the control-layout logic and checks which chips and toggles appear.

**Camera**
- One `AVCaptureSession` on a dedicated serial queue; `.photo` preset; `AVCaptureVideoPreviewLayer` wrapped for SwiftUI.
- Lenses (owner's choice: smooth, like the system camera): use the best **virtual** back device available — `builtInTripleCamera`, else `builtInDualWideCamera`, else `builtInDualCamera`, else `builtInWideAngleCamera` — plus the front wide camera. iOS picks the physical lens as zoom changes (auto-macro included).
- Lens chips: `.5×` (only if an ultra-wide is part of the device), `1×`, `2×` (on 48MP main sensors, i.e. when the active format supports ≥24MP), and the telephoto factor from `virtualDeviceSwitchOverVideoZoomFactors`. Displayed labels are relative to the wide lens: on devices with ultra-wide, displayed = `videoZoomFactor / firstSwitchOverFactor`. Chips animate zoom with `ramp(toVideoZoomFactor:withRate:)`; front/back toggle swaps devices.
- Zoom: pinch adjusts `videoZoomFactor` continuously across lenses, clamped to `minAvailableVideoZoomFactor…min(maxAvailableVideoZoomFactor, 10× displayed)`.
- Tap: sets focus + exposure point of interest, shows a reticle; exposure bias via `setExposureTargetBias`, clamped to the device range, reset on camera flip.
- Flash Off/On/Auto, hidden for devices without flash.
- Resolution (owner's choice: maximum): set `photoOutput.maxPhotoDimensions` to the largest of the active format's `supportedMaxPhotoDimensions` and request it per capture. On 48MP phones this means 24/48MP files; see "Memory" below.
- Aspect 3:4 / 4:5 / 1:1 / 9:16: the preview is masked to the ratio. **The original saved to Photos is the full uncropped frame** (`fileDataRepresentation()` written as-is). The chosen aspect is stored in the editor session and applied as a center crop in the editor and the framed export.
- RAW (owner's choice: ProRAW only): set `photoOutput.isAppleProRAWEnabled = photoOutput.isAppleProRAWSupported` at session setup, *then* read `availableRawPhotoPixelFormatTypes` and pick the ProRAW format (`AVCapturePhotoOutput.isAppleProRAWPixelFormat`). Toggle shown only when ProRAW is supported for the current camera (never front). With RAW on, capture ProRAW + processed HEIC together and save both as one Photos asset (HEIC as `.photo`, DNG as `.alternatePhoto`). The editor works from the HEIC.
- Memory: the editor preview runs on a downscaled copy (≈2048px long edge). Full-res export renders once on a background task with a progress indicator; on 48MP inputs expect a few seconds. Use a single shared `CIContext`.
- Info.plist: `NSCameraUsageDescription`, `NSPhotoLibraryAddUsageDescription`. No location.

**Looks (CoreImage, same pipeline for preview and export)**
- A preset is a plain value: base adjustments + optional tone curve + saturation + grain/vignette defaults. User sliders add on top of the preset.
- Presets (Mono's own definitions, not copies of any real film stock or app):
  - **Mono**: B&W, high contrast, slight grain.
  - **N1600**: cool shadows, muted color, heavy grain.
  - **P400**: warm skin tones, soft contrast, light fade.
  - **Relic**: faded, warm-yellow cast, strong vignette.
  - **Warm Analog**: warm temperature, lifted blacks, mild grain.
- Adjustments: exposure, contrast, fade (lifted blacks via tone curve), temperature/tint, vignette, grain (`CIRandomGenerator`, scaled with image size so grain looks the same in preview and export).

**Scene assistant (owner's request: AI that helps make the perfect scene; all on-device with Apple's Vision framework, no network, no downloaded models)**
- *Shooting guide* (toggle in the top bar, default on):
  - An `AVCaptureVideoDataOutput` runs next to the preview layer. Vision analyses about 4 frames per second, dropping to 2 when `ProcessInfo.thermalState` is serious or worse.
  - It uses face rectangles, attention-based saliency for the main subject, and CoreMotion roll for the level.
  - The viewfinder shows a rule-of-thirds grid plus **one hint at a time**, in priority order: "Level the phone" (roll over 2°, with a level line), "Subject cut off at edge", "Move subject to a third" (an arrow toward the nearest thirds point), and "Looks good" when nothing is flagged.
  - Hints are overlay only and never appear in the photo.
- *Auto-crop* (editor):
  - Vision reads faces and the saliency box on the photo, then picks the crop for the chosen aspect that keeps every face whole and puts the subject nearest a thirds point.
  - The editor opens with this crop applied and a "Auto / Center" switch to revert. No free-form crop in v1.
- *Look suggestion* (editor):
  - `VNClassifyImageRequest` scene labels, face count and average brightness go through a small rule table, which picks a preset and frame. For example: portrait → P400 + White; night/low light → N1600 + Black; landscape → Warm Analog + Paper; food → Warm Analog + White; anything else → Mono + Specs.
  - The suggestion is pre-selected and marked "Suggested"; the user can change it freely.
- Tests: the crop chooser and the rule table are pure functions with unit tests (fake face/saliency boxes and fake labels → expected crop and look). Hint priority logic is tested the same way.

**Frames (rendered with CoreGraphics at full resolution)**
- Border sizes are proportions of the image's short side, so preview and export match.
- Plain: no border. White: even white margin, slightly deeper at the bottom. Paper: warm off-white with subtle generated noise texture (no image asset). Black: deep black margin.
- Negative: black strip with sprocket holes along the long edges and a frame number plus "MONO" edge text; frame number is a running counter stored in app settings.
- Specs: white border with a footer line built from the photo's EXIF: device model, lens, focal length (35mm-equivalent `mm`), `f/` aperture, shutter (`1/125s`), `ISO`, and the active look name. Missing fields are left out, never shown as blanks.
- Date stamp: on/off plus format `'YY MM DD` or `DD.MM.YYYY`; orange, lower-right inside the photo; uses the EXIF capture date, falling back to today for photos without one.

**Saving**
- Output is HEIC at full resolution with the original EXIF carried over (orientation normalised).

## 7. Repo layout

```
Mono/
├── project.yml                  # XcodeGen spec
├── Mono/
│   ├── App/MonoApp.swift
│   ├── Camera/CameraManager.swift, CameraPreviewView.swift
│   ├── Processing/FilmProcessor.swift, Presets.swift, FrameRenderer.swift, ExifExtractor.swift
│   ├── Assistant/SceneAnalyzer.swift, ShotGuide.swift, AutoCrop.swift, LookSuggester.swift
│   ├── Overlays/GuideOverlayView.swift
│   ├── Views/ViewfinderView.swift, EditorView.swift
│   └── Resources/Info.plist, Assets.xcassets (app icon)
├── MonoTests/                   # XCTest, runs in Simulator on CI
├── .github/workflows/build.yml
├── README.md                    # what it is, install via Sideloadly, build on a Mac
└── LICENSE                      # MIT
```
`Overlays/` and `Storage/` from the original gameplan arrive with Phases 2 and 5.

## 8. CI and installing

- Workflow on every push/PR: install XcodeGen → generate project → `xcodebuild test` on an iOS Simulator → `xcodebuild build` for `iphoneos` with `CODE_SIGNING_ALLOWED=NO` → zip `Payload/Mono.app` into `Mono.ipa` → upload as a build artifact.
- Pushing a tag `v*` also attaches `Mono.ipa` to a GitHub Release, so non-developers can download it.
- README walks through: download `Mono.ipa` → install Sideloadly plus the **non-Microsoft-Store** iTunes and iCloud from apple.com (Windows) → sign with a free Apple Account → on iPhone trust the developer profile (Settings › General › VPN & Device Management) **and turn on Developer Mode** (Settings › Privacy & Security, iOS 16+, requires restart) → re-sign every 7 days.

## 9. Testing

- **Unit tests (CI):** each preset runs on a generated test image and returns the right size (Mono output is monochrome); each frame style returns the expected output size and border colour at known pixels; EXIF extractor reads values from a JPEG the test writes itself with known EXIF (no binary fixtures); Specs footer formatting (shutter fractions, missing fields).
- **On device (owner):** a short checklist in the README/PR: each lens, zoom, tap focus, exposure, flash, each aspect, RAW on a Pro phone, save, import, each look, each frame, date stamp.

## 10. Decisions

**Owner's decisions (2026-12-15):** no Mac, GitHub Actions + Sideloadly; public repo; v1 = camera + looks + frames; save the full uncropped original; ProRAW only; smooth virtual-device zoom; maximum resolution.

**Designer's calls (owner may override):**

- **D1. No live film look in the viewfinder.** The viewfinder shows the plain camera feed; the look is applied in the editor. A live look means replacing the preview layer with a Metal video pipeline, roughly doubling the camera code. Candidate for a later version.
- **D2. Originals always saved to Photos on capture.** Prevents losing shots; the edited version is a second photo.
- **D3. No custom fonts.** Date stamp and Specs use system fonts (monospaced for the stamp), avoiding font licensing.
- **D4. Bundle ID `com.local.mono`** (Sideloadly may rewrite it on signing).
- **D5. Settings (selected look, frame, aspect, flash, RAW, frame counter) persist via `@AppStorage`.**

## 11. Left to the builder

Exact preset numbers, slider ranges, colours and spacing within the rules above; how to split view state; the app icon (simple, original, black/white).

## 12. Addendum 2026-12-15: "Find the shot" (v0.2)

Owner's request: Mono should point you to the perfect angle, the way Framed's scan does. Find the best composition *inside* the current view, mark it, and guide the phone to it. Mono uses its own look (orange, its own wording and icon) and copies none of Framed's branding.

**Flow**
1. A **Find** button (SF Symbol `scope`) sits in the lens row and is shown when the shooting guide is on. Tapping it again cancels.
2. On the next analysed frame, Mono runs faces and objectness saliency and scores candidate frames:
   - 5 scales (35–75% of the view) × an 11×11 grid of positions, all in the current aspect.
   - **Hard rules:** never cut a face; at least one object fully inside, with a margin.
   - **Score:** subject near a thirds point, subject fill near 20%, other objects not cut.
   - **iOS 18+ (owner's choice):** the top 5 distinct candidates are re-ranked with Apple's aesthetics score.
3. The chosen frame is drawn as an **orange (#FF8A1E) rounded rectangle**, with a dashed line from a centre crosshair to the frame's centre.
4. **Tracking (owner's choice: follow the image):** each analysed frame is registered against the previous one (Vision translational registration on a ~480px copy). The frame moves with the scene, and zoom changes scale it about the centre. Three failed registrations, or the frame leaving the view, mean "Lost the shot".
5. One instruction at a time, in orange under the viewfinder:
   - "Move phone up/down/left/right" (centre off by more than 6% of the short side)
   - "Zoom in to N×" (frame narrower than 1/1.12 of the view)
   - "Zoom out a little" (frame wider than the view by more than 10%)
   - "Hold still — shoot"
   - also "Finding the shot…", "No clear subject — point at something" and "Lost the shot — tap Find again"
6. The frame clears on capture, camera flip, aspect change or cancel. While a frame is active, the general hint capsule is hidden; the grid and level stay.

**Auto-zoom (owner, later):** once the guidance says "zoom in" on two updates in a row (centred and steady, ~0.5 s), Mono ramps the zoom to the frame, once per found shot.

**Not included (owner's choice):** live shutter/ISO readout, haptics.

**Tests:** the candidate choice, face rule, guidance directions, zoom scaling and registration sign are unit-tested. Registration is skipped if Vision is unavailable in the Simulator.
