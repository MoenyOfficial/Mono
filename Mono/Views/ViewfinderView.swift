import PhotosUI
import SwiftUI

/// What the editor opens on: a fresh capture (with its aspect) or an imported photo (`.original`).
struct EditSource: Identifiable {
    let id = UUID()
    let data: Data
    let aspect: AspectRatio
}

struct ViewfinderView: View {
    @Bindable var camera: CameraManager
    @State private var editSource: EditSource?
    @State private var pickerItem: PhotosPickerItem?
    @State private var reticle: CGPoint?
    @State private var lastTap = Date.distantPast
    @State private var importFailed = false

    private let cycle: [AspectRatio] = [.r3x4, .r4x5, .r1x1, .r9x16]

    var body: some View {
        VStack(spacing: 12) {
            topBar
            Spacer(minLength: 0)
            viewfinder
            Spacer(minLength: 0)
            if camera.capabilities.chips.count > 0 { lensRow }
            bottomBar
        }
        .padding(.vertical, 8)
        .background(Color.monoBackground.ignoresSafeArea())
        .sensoryFeedback(.success, trigger: camera.shotPhase) { _, new in new == .ready }
        .task(id: camera.shotMessage) {
            guard camera.shotMessage != nil else { return }
            try? await Task.sleep(for: .seconds(3))
            camera.shotMessage = nil
        }
        .fullScreenCover(item: $editSource) { source in
            EditorView(source: source)
        }
        // Pause the camera, Vision and motion while editing: frees memory and heat for full-res export.
        .onChange(of: editSource?.id) { _, id in
            if id == nil { camera.start() } else { camera.stop() }
        }
        .onChange(of: pickerItem) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self) {
                    editSource = EditSource(data: data, aspect: .original)
                } else {
                    importFailed = true
                }
                pickerItem = nil
            }
        }
        .alert("Couldn't open that photo.", isPresented: $importFailed) { Button("OK", role: .cancel) {} }
        .alert(camera.errorMessage ?? "", isPresented: Binding(
            get: { camera.errorMessage != nil }, set: { if !$0 { camera.errorMessage = nil } })
        ) {
            Button("Open Settings") { openSettings() }
            Button("OK", role: .cancel) {}
        }
    }

    // MARK: Top bar

    private var topBar: some View {
        HStack(spacing: 28) {
            PhotosPicker(selection: $pickerItem, matching: .images, preferredItemEncoding: .current) {
                Image(systemName: "photo.on.rectangle")
            }
            .accessibilityLabel("Import photo")
            if camera.capabilities.hasFlash {
                Button { camera.flashMode = camera.flashMode.next } label: {
                    Image(systemName: camera.flashMode.symbol)
                }
                .accessibilityLabel("Flash \(camera.flashMode.rawValue)")
            }
            Button {
                let i = cycle.firstIndex(of: camera.aspect) ?? 0
                camera.aspect = cycle[(i + 1) % cycle.count]
            } label: {
                Text(camera.aspect.label).font(.system(.subheadline, design: .monospaced).weight(.semibold))
            }
            .accessibilityLabel("Aspect ratio \(camera.aspect.label)")
            if camera.capabilities.hasCamera {
                Button { camera.guideEnabled.toggle() } label: {
                    Image(systemName: "squareshape.split.3x3").foregroundStyle(camera.guideEnabled ? .yellow : .white)
                }
                .accessibilityLabel(camera.guideEnabled ? "Shooting guide on" : "Shooting guide off")
            }
            if camera.capabilities.supportsProRAW {
                Button { camera.rawEnabled.toggle() } label: {
                    Text("RAW").font(.subheadline.weight(.bold))
                        .strikethrough(!camera.rawEnabled)
                        .foregroundStyle(camera.rawEnabled ? .yellow : .white)
                }
                .accessibilityLabel(camera.rawEnabled ? "ProRAW on" : "ProRAW off")
            }
        }
        .foregroundStyle(.white)
        .frame(height: 32)
    }

    // MARK: Viewfinder

    @ViewBuilder private var viewfinder: some View {
        let ratio = camera.aspect.widthOverHeight ?? 3.0 / 4
        ZStack {
            if camera.authorization == .denied {
                message("Mono needs the camera to take photos.", button: "Open Settings", action: openSettings)
            } else if camera.authorization == .authorized && !camera.capabilities.hasCamera {
                message("No camera available — you can still import photos.", button: nil, action: {})
            } else {
                CameraPreviewView(camera: camera, onTap: handleTap, onPinch: { scale in
                    camera.setZoom(camera.zoomFactor * scale, animated: false)
                }, onVerticalDrag: handleDrag)
                if camera.guideEnabled && camera.capabilities.hasCamera {
                    GuideOverlayView(hint: camera.liveHint, showsLabel: shotCapsule == nil)
                }
                if let target = camera.shotTarget, let phase = camera.shotPhase {
                    ShotTargetOverlay(target: target, phase: phase)
                }
                if let capsule = shotCapsule {
                    Label(capsule.text, systemImage: capsule.symbol)
                        .font(.footnote.weight(.medium))
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .background(.ultraThinMaterial, in: Capsule())
                        .environment(\.colorScheme, .dark)
                        .foregroundStyle(camera.shotPhase == .ready ? ShotTargetOverlay.orange : .white)
                        .frame(maxHeight: .infinity, alignment: .top).padding(.top, 12)
                        .id(capsule.text)
                        .transition(.opacity)
                        .animation(.easeInOut(duration: 0.2), value: capsule.text)
                        .allowsHitTesting(false)
                }
                if let reticle {
                    RoundedRectangle(cornerRadius: 4).stroke(.yellow, lineWidth: 1.5)
                        .frame(width: 72, height: 72)
                        .position(reticle)
                        .allowsHitTesting(false)
                }
                if camera.exposureBias != 0 {
                    Text(String(format: "%+.1f EV", camera.exposureBias))
                        .font(.caption.monospacedDigit()).padding(6)
                        .background(.black.opacity(0.5), in: Capsule())
                        .frame(maxHeight: .infinity, alignment: .bottom).padding(.bottom, 8)
                        .allowsHitTesting(false)
                }
            }
        }
        .aspectRatio(ratio, contentMode: .fit)
        .clipped()
        .animation(.easeInOut(duration: 0.2), value: camera.aspect)
    }

    private func message(_ text: String, button: String?, action: @escaping () -> Void) -> some View {
        VStack(spacing: 16) {
            Text(text).multilineTextAlignment(.center).foregroundStyle(.white.opacity(0.8))
            if let button { Button(button, action: action).buttonStyle(.bordered) }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.monoSurface)
    }

    private func handleTap(_ viewPoint: CGPoint, _ devicePoint: CGPoint) {
        guard camera.capabilities.supportsFocusPoint else { return }
        camera.focus(at: devicePoint)
        reticle = viewPoint
        lastTap = Date()
        let stamp = lastTap
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            if lastTap == stamp { withAnimation { reticle = nil } }
        }
    }

    private func handleDrag(_ dy: CGFloat) {
        // Exposure drag only right after a tap, so ordinary swipes don't change brightness.
        guard Date().timeIntervalSince(lastTap) < 2 else { return }
        lastTap = Date()
        camera.setExposureBias(camera.exposureBias - Float(dy / 150))
    }

    // MARK: Lenses

    /// One instruction at a time while finding or following a shot, in the capsule on top of the viewfinder.
    private var shotCapsule: (symbol: String, text: String)? {
        switch camera.shotPhase {
        case nil: return camera.shotMessage.map { ("exclamationmark.circle", $0) }
        case .holdSteady?: return ("hand.raised", "Hold steady")
        case .finding?: return ("sparkle.magnifyingglass", "Finding a shot…")
        case .zooming?: return ("plus.magnifyingglass", "Zooming in")
        case .ready?: return ("checkmark.circle", "Ready")
        case .guiding?:
            switch camera.shotGuidance {
            case let .move(x, y)?: return Self.moveCapsule(x: x, y: y)
            case .zoomOut?: return ("minus.magnifyingglass", "Zoom out a little")
            default: return ("scope", "Hold steady")
            }
        }
    }

    /// "Move right and up" with arrow.up.right: SF Symbols put the vertical direction first.
    nonisolated static func moveCapsule(x: ShotGuidance.Direction?, y: ShotGuidance.Direction?) -> (symbol: String, text: String) {
        let text = [x, y].compactMap { $0 }.map { "\($0)" }
        let symbol = [y, x].compactMap { $0 }.map { "\($0)" }
        return ("arrow." + symbol.joined(separator: "."), "Move " + text.joined(separator: " and "))
    }

    private var lensRow: some View {
        HStack(spacing: 14) {
            ForEach(camera.capabilities.chips, id: \.self) { chip in
                let active = isActive(chip)
                Button { camera.setZoom(chip.zoomFactor, animated: true) } label: {
                    Text(active ? activeLabel(chip) : chip.label)
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .frame(minWidth: 36, minHeight: 36)
                        .background(Circle().fill(Color.monoSurface))
                        .foregroundStyle(active ? .yellow : .white)
                }
                .accessibilityLabel("Zoom \(chip.label)")
            }
            Button { camera.flip() } label: {
                Image(systemName: "arrow.triangle.2.circlepath")
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(Color.monoSurface))
                    .foregroundStyle(.white)
            }
            .accessibilityLabel("Switch camera")
        }
    }

    /// The chip whose range contains the current zoom is highlighted.
    private func isActive(_ chip: LensChip) -> Bool {
        let chips = camera.capabilities.chips
        guard let i = chips.firstIndex(of: chip) else { return false }
        let next = i + 1 < chips.count ? chips[i + 1].zoomFactor : .greatestFiniteMagnitude
        return camera.zoomFactor >= chip.zoomFactor - 0.01 && camera.zoomFactor < next - 0.01
    }

    private func activeLabel(_ chip: LensChip) -> String {
        abs(camera.zoomFactor - chip.zoomFactor) < 0.05 ? chip.label : LensChipBuilder.label(camera.displayZoom)
    }

    // MARK: Bottom bar

    private var bottomBar: some View {
        HStack {
            Button {
                if let shot = camera.lastCapture { editSource = EditSource(data: shot.processedData, aspect: shot.aspect) }
            } label: {
                LastShotThumbnail(capture: camera.lastCapture)
            }
            .disabled(camera.lastCapture == nil)
            .accessibilityLabel("Edit last photo")
            Spacer()
            Button { camera.capture() } label: {
                ZStack {
                    Circle().stroke(.white, lineWidth: 4).frame(width: 76, height: 76)
                    Circle().fill(.white).frame(width: 62, height: 62).opacity(camera.isCapturing ? 0.4 : 1)
                }
            }
            .disabled(!camera.capabilities.hasCamera || camera.isCapturing)
            .accessibilityLabel("Take photo")
            Spacer()
            findButton
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 28)
    }

    /// Viewfinder → ✕ while finding or following → ↻ once ready (tap to find again).
    @ViewBuilder private var findButton: some View {
        if camera.guideEnabled && camera.capabilities.hasCamera {
            let phase = camera.shotPhase
            let busy = phase != nil && phase != .ready
            Button {
                if phase == .ready { camera.cancelShot() }
                camera.toggleFindShot()
            } label: {
                Image(systemName: phase == nil ? "viewfinder" : phase == .ready ? "arrow.clockwise" : "xmark")
                    .font(.title3)
                    .frame(width: 56, height: 56)
                    .background(Circle().fill(busy ? ShotTargetOverlay.orange : Color.white.opacity(0.12)))
                    .foregroundStyle(busy ? .black : .white)
                    .contentTransition(.symbolEffect(.replace))
            }
            .accessibilityLabel(phase == nil ? "Find a shot" : phase == .ready ? "Find another shot" : "Stop finding")
        } else {
            Color.clear.frame(width: 56, height: 56)
        }
    }

    private func openSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
    }
}

private struct LastShotThumbnail: View {
    let capture: CapturedPhoto?
    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Color.monoSurface
            }
        }
        .frame(width: 56, height: 56)
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .task(id: capture?.id) {
            guard let data = capture?.processedData else { image = nil; return }
            image = await Task.detached { ImageLoader.thumbnail(data, maxPixel: 168).map(UIImage.init(cgImage:)) }.value
        }
    }
}
