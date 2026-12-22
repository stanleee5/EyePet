import AppKit
import QuartzCore
import SwiftUI

struct LivePetView: NSViewRepresentable {
    let mode: PetMode
    let exercise: ExerciseKind?
    let appearance: PetAppearance
    let scale: CGFloat
    let fixedTime: Double?
    let cursorGaze: CursorGaze?

    func makeNSView(context: Context) -> PetLayerHostView {
        PetLayerHostView()
    }

    func updateNSView(_ view: PetLayerHostView, context: Context) {
        view.configure(mode: mode, exercise: exercise, appearance: appearance,
                       scale: scale, fixedTime: fixedTime, cursorGaze: cursorGaze)
    }
}

final class PetLayerHostView: NSView {
    private struct ConfigKey: Equatable {
        let mode: PetMode
        let smallPupils: Bool
        let scale: CGFloat
        var backingScale: CGFloat
        let fixedTime: Double?
        let motion: CharacterMotion
        let eyeColor: String?
        let spriteID: ObjectIdentifier?
        let blinkID: ObjectIdentifier?
        let liveBaseID: ObjectIdentifier?
        let liveMaskID: ObjectIdentifier?
        let liveTint: String?
        let frameBackID: ObjectIdentifier?
    }

    private struct BodyTransformKey: Equatable {
        let bounce: CGFloat
        let wiggle: Double
        let sx: CGFloat
        let sy: CGFloat
    }

    private struct FrameCache {
        var spriteFrameID: ObjectIdentifier?
        var closed: Bool?
        var look: CGSize?
        var armAngle: Double = .nan
        var bounce: CGFloat = .nan
        var bodyTransform: BodyTransformKey?
    }

    private enum Content {
        case empty
        case liveEyes(base: CALayer, container: CALayer, pupils: [CALayer], blink: CALayer?, scaleK: CGFloat)
        case sprite(layer: CALayer, baseCenter: CGPoint, blink: CALayer?)
        case defaultPet(
            leftArm: CALayer, rightArm: CALayer,
            openEyes: CALayer?, closedEyes: CALayer,
            leftPupil: CALayer?, rightPupil: CALayer?,
            eyeCenters: (left: CGPoint, right: CGPoint)
        )
    }

    private enum Overlay {
        case none
        case alert(CALayer)
        case celebrate(heart: CALayer, sparkle: CALayer)
    }

    private var configKey: ConfigKey?
    private var mode: PetMode = .idle
    private var exercise: ExerciseKind?
    private var petAppearance = PetAppearance()
    private var scale: CGFloat = 1
    private var backingScale: CGFloat = 2
    private var fixedTime: Double?
    private weak var cursorGaze: CursorGaze?

    private let rootLayer = CALayer()
    private let shadowLayer = CALayer()
    private let bodyLayer = CALayer()
    private var content: Content = .empty
    private var overlay: Overlay = .none
    private var cache = FrameCache()

    private var outgoingSprite: Sprite?
    private var outgoingLayer: CALayer?
    private var transitionStart: Double?

    private static let shadowImage = PetBitmapRenderer.renderEllipseImage(width: 160, height: 24, color: CGColor(gray: 0, alpha: 0.15))

    private var currentTime: Double { fixedTime ?? Date.timeIntervalSinceReferenceDate }

    private var centerPoint: CGPoint {
        CGPoint(
            x: (PetCharacter.bleedX + PetCharacter.baseSize.width / 2) * scale,
            y: (PetCharacter.bleedTop + PetCharacter.baseSize.height / 2) * scale
        )
    }

    override var isFlipped: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        rootLayer.isGeometryFlipped = true
        rootLayer.masksToBounds = false
        layer = rootLayer
        wantsLayer = true
        shadowLayer.contents = Self.shadowImage
        shadowLayer.contentsGravity = .resize
        bodyLayer.masksToBounds = false
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        let center = NotificationCenter.default
        let name = NSWindow.didChangeOcclusionStateNotification
        center.removeObserver(self, name: name, object: nil)
        if let window {
            center.addObserver(self, selector: #selector(occlusionChanged(_:)), name: name, object: window)
            refreshBackingScaleIfNeeded(window.backingScaleFactor)
        }
        updateClock()
    }

    override func viewDidHide() {
        super.viewDidHide()
        PetAnimationClock.shared.unregister(self)
    }

    override func viewDidUnhide() {
        super.viewDidUnhide()
        updateClock()
    }

    @objc private func occlusionChanged(_ notification: Notification) { updateClock() }

    private func updateClock() {
        if fixedTime == nil, configKey != nil, !isHiddenOrHasHiddenAncestor,
           window?.occlusionState.contains(.visible) == true {
            PetAnimationClock.shared.register(self)
        } else {
            PetAnimationClock.shared.unregister(self)
        }
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        if let window { refreshBackingScaleIfNeeded(window.backingScaleFactor) }
    }

    private func refreshBackingScaleIfNeeded(_ factor: CGFloat) {
        let newBacking = max(1, factor)
        guard newBacking != backingScale else { return }
        backingScale = newBacking
        configKey?.backingScale = newBacking
        rebuildAndStep()
    }

    func configure(mode: PetMode, exercise: ExerciseKind?, appearance: PetAppearance,
                   scale: CGFloat, fixedTime: Double? = nil, cursorGaze: CursorGaze?,
                   backingScaleOverride: CGFloat? = nil) {
        self.cursorGaze = cursorGaze
        let currentBacking = max(1, backingScaleOverride ?? window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2)
        let newKey = ConfigKey(
            mode: mode.withoutProgress,
            smallPupils: appearance.sprite == nil && exercise == .farAway,
            scale: scale,
            backingScale: currentBacking,
            fixedTime: fixedTime,
            motion: appearance.motion,
            eyeColor: appearance.eyeColor,
            spriteID: appearance.sprite.map(ObjectIdentifier.init),
            blinkID: appearance.blink.map(ObjectIdentifier.init),
            liveBaseID: appearance.liveEyes.map { ObjectIdentifier($0.base) },
            liveMaskID: appearance.liveEyes.map { ObjectIdentifier($0.mask) },
            liveTint: appearance.liveEyes?.tint,
            frameBackID: appearance.frame.map { ObjectIdentifier($0.back) }
        )
        // 방향만 바뀌면 기존 레이어에서 시선과 위치만 갱신한다.
        if newKey == configKey {
            if self.exercise != exercise {
                self.exercise = exercise
                withoutAnimation { step(t: currentTime) }
            }
            return
        }

        let hadRestTransition = petAppearance.motion.restTransition == true
        let wasResting = self.exercise == .closed
        let oldSprite = self.petAppearance.sprite
        let restTransition = appearance.motion.restTransition == true && appearance.frame == nil

        self.configKey = newKey
        self.mode = mode
        self.exercise = exercise
        self.petAppearance = appearance
        self.scale = scale
        self.backingScale = currentBacking
        self.fixedTime = fixedTime

        if window != nil { updateClock() }

        if fixedTime == nil && hadRestTransition && restTransition && wasResting != (exercise == .closed),
           let oldSprite, oldSprite !== appearance.sprite {
            outgoingSprite = oldSprite
            transitionStart = Date.timeIntervalSinceReferenceDate
        } else if !restTransition || fixedTime != nil {
            outgoingSprite = nil
            transitionStart = nil
        }

        rebuildAndStep()
    }

    func snapshot(backingScale renderScale: CGFloat) -> CGImage? {
        let size = PetCharacter.canvasSize(scale: scale)
        rootLayer.frame = CGRect(origin: .zero, size: size)
        return PetBitmapRenderer.renderFlipped(size: size, backingScale: renderScale) { ctx in
            rootLayer.render(in: ctx)
        }
    }

    private func rebuildAndStep() {
        withoutAnimation {
            rebuildLayers()
            step(t: currentTime)
        }
    }

    private func rebuildLayers() {
        rootLayer.sublayers = nil
        bodyLayer.sublayers = nil
        bodyLayer.transform = CATransform3DIdentity
        bodyLayer.opacity = 1
        content = .empty
        overlay = .none
        outgoingLayer = nil
        cache = FrameCache()

        let center = centerPoint
        shadowLayer.position = CGPoint(x: center.x + petAppearance.shadowOffsetX * scale, y: center.y + 46 * scale)
        shadowLayer.bounds = CGRect(x: 0, y: 0, width: 70 * scale, height: 9 * scale)
        rootLayer.addSublayer(shadowLayer)

        let boxSize = CGSize(width: 112 * scale, height: 98 * scale)
        let boxRect = CGRect(x: center.x - boxSize.width / 2, y: center.y - boxSize.height / 2,
                             width: boxSize.width, height: boxSize.height)

        if let sprite = petAppearance.sprite {
            bodyLayer.bounds = CGRect(origin: .zero, size: boxSize)
            bodyLayer.anchorPoint = CGPoint(x: 0.5, y: 1.0)
            content = buildSpriteContent(sprite: sprite, boxSize: boxSize)

            if let frame = petAppearance.frame {
                rootLayer.addSublayer(makeImageLayer(frame.back, in: boxRect))
                let clip = CALayer()
                clip.frame = boxRect
                clip.mask = makeImageLayer(frame.back, in: CGRect(origin: .zero, size: boxSize))
                bodyLayer.position = CGPoint(x: boxSize.width / 2, y: boxSize.height)
                clip.addSublayer(bodyLayer)
                rootLayer.addSublayer(clip)
                rootLayer.addSublayer(makeImageLayer(frame.front, in: boxRect))
            } else {
                bodyLayer.position = CGPoint(x: center.x, y: center.y + 49 * scale)
                rootLayer.addSublayer(bodyLayer)
                if let outImg = outgoingSprite?.frames.first, transitionStart != nil {
                    let outLayer = makeImageLayer(outImg, in: CGRect(origin: .zero, size: boxSize))
                    outLayer.anchorPoint = CGPoint(x: 0.5, y: 1.0)
                    outLayer.position = bodyLayer.position
                    outgoingLayer = outLayer
                    rootLayer.insertSublayer(outLayer, below: bodyLayer)
                }
            }
        } else {
            let size = CGSize(width: PetCharacter.baseSize.width * scale, height: PetCharacter.baseSize.height * scale)
            bodyLayer.bounds = CGRect(origin: .zero, size: size)
            bodyLayer.anchorPoint = CGPoint(x: 0.5, y: (52.0 + 37.0) / 104.0)
            bodyLayer.position = CGPoint(x: center.x, y: center.y + 37 * scale)
            content = buildDefaultCharacter(center: CGPoint(x: size.width / 2, y: size.height / 2))
            rootLayer.addSublayer(bodyLayer)
        }

        if mode == .alerting {
            let alert = makeEmojiLayer("❗️", fontSize: 20 * scale)
            rootLayer.addSublayer(alert)
            overlay = .alert(alert)
        } else if mode == .celebrating {
            let heart = makeEmojiLayer("💛", fontSize: 16 * scale)
            let sparkle = makeEmojiLayer("✨", fontSize: 14 * scale)
            rootLayer.addSublayer(heart)
            rootLayer.addSublayer(sparkle)
            overlay = .celebrate(heart: heart, sparkle: sparkle)
        }
    }

    private func buildSpriteContent(sprite: Sprite, boxSize: CGSize) -> Content {
        let localBox = CGRect(origin: .zero, size: boxSize)
        let blinkLayer: CALayer? = petAppearance.blink?.frames.first.map { img in
            let layer = makeImageLayer(img, in: localBox)
            layer.isHidden = true
            return layer
        }

        guard let eyes = petAppearance.liveEyes else {
            let img = sprite.frames[0]
            let layer = makeImageLayer(img, in: localBox)
            cache.spriteFrameID = ObjectIdentifier(img)
            bodyLayer.addSublayer(layer)
            if let blinkLayer { bodyLayer.addSublayer(blinkLayer) }
            return .sprite(layer: layer, baseCenter: layer.position, blink: blinkLayer)
        }

        let (rect, k) = PetCharacter.fitBottom(size: eyes.baseSize, in: localBox)
        let base = makeSizedLayer(eyes.base, frame: rect)
        bodyLayer.addSublayer(base)

        let maskDest = CGRect(
            x: rect.minX + eyes.maskRect.minX * k,
            y: rect.minY + eyes.maskRect.minY * k,
            width: eyes.maskRect.width * k,
            height: eyes.maskRect.height * k
        )
        let container = CALayer()
        container.frame = maskDest
        container.masksToBounds = true
        container.mask = makeSizedLayer(eyes.maskCrop, frame: CGRect(origin: .zero, size: maskDest.size))

        if eyes.config.tintSockets == true, let tintHex = eyes.tint, eyes.style.special == nil,
           let tintImg = PetBitmapRenderer.renderSocketTint(size: maskDest.size, fullRect: rect, maskOrigin: maskDest.origin,
                                              hex: tintHex, backingScale: backingScale) {
            container.addSublayer(makeSizedLayer(tintImg, frame: CGRect(origin: .zero, size: maskDest.size)))
        }

        let maxDim = max(boxSize.width, boxSize.height) * 2
        let specialPupil: (image: CGImage?, dim: CGFloat)? = eyes.style.special.map { special in
            let r = min(max(0.5, eyes.style.specialRadius * k), maxDim / 2.5)
            let dim = min(max(1, ceil(r * 2.5)), maxDim)
            return (PetBitmapRenderer.renderSpecialPupil(special, radius: r, size: dim, scale: backingScale), dim)
        }
        var vectorPupil: (image: CGImage?, dim: CGFloat)?

        let pupils: [CALayer] = eyes.config.eyes.indices.map { index in
            let pupilImage: CGImage?
            let pupilSize: CGSize
            if let specialPupil {
                pupilImage = specialPupil.image
                pupilSize = CGSize(width: specialPupil.dim, height: specialPupil.dim)
            } else if let img = eyes.pupilImages[index] {
                pupilImage = img
                pupilSize = CGSize(width: CGFloat(img.width) * k, height: CGFloat(img.height) * k)
            } else {
                if vectorPupil == nil {
                    let outerR = max(eyes.style.irisRadius ?? 0, eyes.style.pupilRadius) * k
                    let dim = min(max(1, ceil(outerR * 2.4 + 2)), maxDim)
                    vectorPupil = (PetBitmapRenderer.renderVectorPupil(style: eyes.style, k: k, canvasSize: dim, backingScale: backingScale), dim)
                }
                pupilImage = vectorPupil?.image
                let dim = vectorPupil?.dim ?? 1
                pupilSize = CGSize(width: dim, height: dim)
            }
            let layer = makeCenteredLayer(pupilImage, size: pupilSize, position: .zero)
            layer.contentsScale = backingScale
            container.addSublayer(layer)
            return layer
        }
        bodyLayer.addSublayer(container)
        if let blinkLayer { bodyLayer.addSublayer(blinkLayer) }
        return .liveEyes(base: base, container: container, pupils: pupils, blink: blinkLayer, scaleK: k)
    }

    private func buildDefaultCharacter(center: CGPoint) -> Content {
        let s = scale
        let armSize = CGSize(width: 16 * s, height: 12 * s)
        let armImg = PetBitmapRenderer.renderView(Capsule().fill(Palette.body).frame(width: armSize.width, height: armSize.height),
                                     scale: backingScale)
        let leftArm = makeCenteredLayer(armImg, size: armSize, position: CGPoint(x: center.x - 42 * s, y: center.y + 6 * s),
                                        anchor: CGPoint(x: 1, y: 0.5))
        let rightArm = makeCenteredLayer(armImg, size: armSize, position: CGPoint(x: center.x + 42 * s, y: center.y + 6 * s),
                                         anchor: CGPoint(x: 0, y: 0.5))
        bodyLayer.addSublayer(leftArm)
        bodyLayer.addSublayer(rightArm)

        let bottomH: CGFloat = mode == .alerting ? 8 : 6
        let totalH = 24 + 5 + bottomH
        let eyeY = center.y + (-2 - totalH / 2 + 12) * s
        let lowerY = center.y + (-2 + totalH / 2 - bottomH / 2) * s
        let eyeCenters = (left: CGPoint(x: center.x - 19 * s, y: eyeY), right: CGPoint(x: center.x + 19 * s, y: eyeY))

        let torsoView = ZStack {
            pair(spacing: 26 * s, Capsule().fill(Palette.bodyDark).frame(width: 18 * s, height: 12 * s))
            .offset(y: 38 * s)
            RoundedRectangle(cornerRadius: 30 * s, style: .continuous)
                .fill(Palette.body)
                .frame(width: 90 * s, height: 74 * s)
            ZStack {
                pair(spacing: 40 * s, Ellipse().fill(Palette.cheek.opacity(0.8)).frame(width: 11 * s, height: 6 * s))
                defaultMouth(scale: s)
            }
            .offset(y: lowerY - center.y)
        }
        .frame(width: bodyLayer.bounds.width, height: bodyLayer.bounds.height)
        bodyLayer.addSublayer(makeSizedLayer(PetBitmapRenderer.renderView(torsoView, scale: backingScale), frame: bodyLayer.bounds))

        let happy = mode == .celebrating || mode == .awaitingConfirm
        let arcView = pair(
            spacing: 22 * s, arc(bulgeUp: happy, width: 16 * s, height: (happy ? 7 : 6) * s, lineWidth: 3 * s)
        )
        .position(x: center.x, y: eyeY)
        .frame(width: bodyLayer.bounds.width, height: bodyLayer.bounds.height)
        let closedEyes = makeSizedLayer(PetBitmapRenderer.renderView(arcView, scale: backingScale), frame: bodyLayer.bounds)
        bodyLayer.addSublayer(closedEyes)

        guard !happy else {
            return .defaultPet(leftArm: leftArm, rightArm: rightArm, openEyes: nil, closedEyes: closedEyes,
                               leftPupil: nil, rightPupil: nil, eyeCenters: eyeCenters)
        }

        let openEyes = CALayer()
        openEyes.frame = bodyLayer.bounds
        let whiteSize = CGSize(width: 22 * s, height: 24 * s)
        let whiteImg = PetBitmapRenderer.renderEllipseImage(width: Int(ceil(whiteSize.width * backingScale)),
                                               height: Int(ceil(whiteSize.height * backingScale)), color: .white)
        openEyes.addSublayer(makeCenteredLayer(whiteImg, size: whiteSize, position: eyeCenters.left))
        openEyes.addSublayer(makeCenteredLayer(whiteImg, size: whiteSize, position: eyeCenters.right))

        let pupilScale: CGFloat = exercise == .farAway ? 0.75 : (mode == .alerting ? 1.15 : 1)
        let pDim: CGFloat
        let pImg: CGImage?
        if let special = petAppearance.specialEye {
            let r = 7 * pupilScale * s
            pDim = ceil(r * 2.5)
            pImg = PetBitmapRenderer.renderSpecialPupil(special, radius: r, size: pDim, scale: backingScale)
        } else {
            let d = 11 * pupilScale * s
            pDim = ceil(14 * pupilScale * s + 2)
            let fill = petAppearance.resolvedEyeColor.map { Color(cgColor: $0) } ?? Palette.ink
            let pupilView = Circle().fill(fill).frame(width: d, height: d)
                .overlay(Circle().fill(Color.white).frame(width: 3.5 * s, height: 3.5 * s).offset(x: 2 * s, y: -2 * s))
                .frame(width: pDim, height: pDim)
            pImg = PetBitmapRenderer.renderView(pupilView, scale: backingScale)
        }
        let pupilSize = CGSize(width: pDim, height: pDim)
        let lp = makeCenteredLayer(pImg, size: pupilSize, position: eyeCenters.left)
        let rp = makeCenteredLayer(pImg, size: pupilSize, position: eyeCenters.right)
        openEyes.addSublayer(lp)
        openEyes.addSublayer(rp)
        bodyLayer.addSublayer(openEyes)
        closedEyes.isHidden = true

        return .defaultPet(leftArm: leftArm, rightArm: rightArm, openEyes: openEyes, closedEyes: closedEyes,
                           leftPupil: lp, rightPupil: rp, eyeCenters: eyeCenters)
    }

    private func pair<V: View>(spacing: CGFloat, _ view: V) -> some View {
        HStack(spacing: spacing) {
            view
            view
        }
    }

    private func arc(bulgeUp: Bool, width: CGFloat, height: CGFloat, lineWidth: CGFloat) -> some View {
        ArcLine(bulgeUp: bulgeUp)
            .stroke(Palette.ink, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
            .frame(width: width, height: height)
    }

    @ViewBuilder private func defaultMouth(scale s: CGFloat) -> some View {
        switch mode {
        case .alerting:
            Ellipse().fill(Palette.ink).frame(width: 7 * s, height: 8 * s)
        case .celebrating, .awaitingConfirm:
            arc(bulgeUp: false, width: 14 * s, height: 5 * s, lineWidth: 2.5 * s)
        default:
            arc(bulgeUp: false, width: 9 * s, height: 3 * s, lineWidth: 2 * s)
        }
    }

    func step(t: Double) {
        let m = PetCharacter.Motion(mode: mode, exercise: exercise,
                                    motion: petAppearance.motion, t: t)

        if m.bounce != cache.bounce {
            cache.bounce = m.bounce
            shadowLayer.bounds = CGRect(x: 0, y: 0, width: (70 + m.bounce * 1.5) * scale, height: 9 * scale)
        }

        updateBodyTransform(motion: m, t: t)
        updateContent(motion: m, t: t)
        updateOverlay(motion: m, t: t)
    }

    private static func rotate(_ base: CATransform3D, degrees: Double, aroundY offsetY: CGFloat) -> CATransform3D {
        guard degrees != 0 else { return base }
        var tr = CATransform3DTranslate(base, 0, -offsetY, 0)
        tr = CATransform3DRotate(tr, CGFloat(degrees * .pi / 180), 0, 0, 1)
        return CATransform3DTranslate(tr, 0, offsetY, 0)
    }

    private func updateBodyTransform(motion m: PetCharacter.Motion, t: Double) {
        if petAppearance.frame != nil {
            let s = 1 + (m.breathe - 1) * 0.6
            let key = BodyTransformKey(bounce: m.bounce, wiggle: m.wiggle, sx: s, sy: s)
            guard key != cache.bodyTransform else { return }
            cache.bodyTransform = key
            let translated = CATransform3DMakeTranslation(0, -m.bounce * 0.35 * scale, 0)
            let rotated = Self.rotate(translated, degrees: m.wiggle * 0.3, aroundY: bodyLayer.bounds.height / 2)
            bodyLayer.transform = CATransform3DScale(rotated, s, s, 1)
            return
        }

        let sx = m.breathe / (1 + m.stretch)
        let sy = m.breathe * (1 + m.stretch)
        let key = BodyTransformKey(bounce: m.bounce, wiggle: m.wiggle, sx: sx, sy: sy)
        guard transitionStart != nil || key != cache.bodyTransform else { return }
        cache.bodyTransform = key

        let translated = m.bounce != 0 ? CATransform3DMakeTranslation(0, m.bounce * scale, 0) : CATransform3DIdentity
        let anchorOffsetY = (petAppearance.sprite != nil ? 49 : 37) * scale
        let tr = Self.rotate(translated, degrees: m.wiggle, aroundY: anchorOffsetY)

        if let start = transitionStart {
            let raw = (t - start) / 0.23
            if raw < 1 {
                let u = max(0, raw)
                let eased = CGFloat(u * u * (3 - 2 * u))
                let inScale = 0.68 + 0.32 * eased
                bodyLayer.opacity = Float(eased)
                bodyLayer.transform = CATransform3DScale(tr, sx * inScale, sy * inScale, 1)
                if let out = outgoingLayer {
                    let outScale = 1 - 0.32 * eased
                    out.opacity = Float(1 - eased)
                    out.transform = CATransform3DScale(tr, sx * outScale, sy * outScale, 1)
                }
                return
            }
            transitionStart = nil
            outgoingSprite = nil
            outgoingLayer?.removeFromSuperlayer()
            outgoingLayer = nil
            bodyLayer.opacity = 1
        }
        bodyLayer.transform = CATransform3DScale(tr, sx, sy, 1)
    }

    private func updateBlink(closed: Bool, blink: CALayer?, openLayer: CALayer, pupils: CALayer? = nil) {
        guard let blink, closed != cache.closed else { return }
        cache.closed = closed
        blink.isHidden = !closed
        openLayer.isHidden = closed
        pupils?.isHidden = closed
    }

    private func nextLookIfChanged(t: Double) -> CGSize? {
        let look = PetCharacter.pupilOffset(mode: mode, exercise: exercise, cursorGaze: cursorGaze, t: t)
        guard look != cache.look else { return nil }
        cache.look = look
        return look
    }

    private func updateContent(motion m: PetCharacter.Motion, t: Double) {
        let closed = PetCharacter.eyesClosed(mode: mode, exercise: exercise, t: t)
        switch content {
        case .empty:
            break
        case let .liveEyes(base, container, pupils, blink, k):
            updateBlink(closed: closed, blink: blink, openLayer: base, pupils: container)
            guard (!closed || blink == nil), let eyes = petAppearance.liveEyes,
                  let look = nextLookIfChanged(t: t) else { return }
            let minX = eyes.maskRect.minX, minY = eyes.maskRect.minY
            for (index, eye) in eyes.config.eyes.enumerated() where index < pupils.count {
                pupils[index].position = CGPoint(
                    x: (eye.x + look.width * eye.rangeX - minX) * k,
                    y: (eye.y + look.height * eye.rangeY - minY) * k
                )
            }
        case let .sprite(layer, baseCenter, blink):
            updateBlink(closed: closed, blink: blink, openLayer: layer)
            if let sprite = petAppearance.sprite, sprite.frames.count > 1 {
                let frame = sprite.frame(at: t)
                let id = ObjectIdentifier(frame)
                if id != cache.spriteFrameID {
                    cache.spriteFrameID = id
                    layer.contents = frame
                }
            }
            if case .exercising = mode, petAppearance.frame == nil, let g = exercise?.gaze(at: t) {
                let dx = g.width * (exercise == .leftRight ? 8 : 6) * scale
                let dy = g.height * (exercise == .upDown ? 5 : 4) * scale
                layer.position = CGPoint(x: baseCenter.x + dx, y: baseCenter.y + dy)
            } else if layer.position != baseCenter {
                layer.position = baseCenter
            }
        case let .defaultPet(leftArm, rightArm, openEyes, closedEyes, leftPupil, rightPupil, eyeCenters):
            if m.armAngle != cache.armAngle {
                cache.armAngle = m.armAngle
                leftArm.transform = CATransform3DMakeRotation(CGFloat(m.armAngle * .pi / 180), 0, 0, 1)
                rightArm.transform = CATransform3DMakeRotation(CGFloat(-m.armAngle * .pi / 180), 0, 0, 1)
            }
            guard let openEyes else { return }
            updateBlink(closed: closed, blink: closedEyes, openLayer: openEyes)
            guard !closed, let look = nextLookIfChanged(t: t) else { return }
            let dx = look.width * 5 * scale, dy = look.height * 6 * scale
            leftPupil?.position = CGPoint(x: eyeCenters.left.x + dx, y: eyeCenters.left.y + dy)
            rightPupil?.position = CGPoint(x: eyeCenters.right.x + dx, y: eyeCenters.right.y + dy)
        }
    }

    private func updateOverlay(motion m: PetCharacter.Motion, t: Double) {
        let center = centerPoint
        switch overlay {
        case .none:
            break
        case let .alert(layer):
            layer.position = CGPoint(x: center.x + 46 * scale, y: center.y + (-42 + m.bounce) * scale)
        case let .celebrate(heart, sparkle):
            let p = (t * 0.8).truncatingRemainder(dividingBy: 1)
            let q = (t * 0.8 + 0.5).truncatingRemainder(dividingBy: 1)
            heart.position = CGPoint(x: center.x + 44 * scale, y: center.y + (-30 - p * 28) * scale)
            heart.opacity = Float(1 - p)
            sparkle.position = CGPoint(x: center.x - 46 * scale, y: center.y + (-26 - q * 28) * scale)
            sparkle.opacity = Float(1 - q)
        }
    }

    private func makeSizedLayer(_ image: CGImage?, frame: CGRect) -> CALayer {
        let layer = CALayer()
        layer.frame = frame
        layer.contents = image
        layer.contentsGravity = .resize
        layer.minificationFilter = .trilinear
        layer.magnificationFilter = .linear
        return layer
    }

    private func makeCenteredLayer(_ image: CGImage?, size: CGSize, position: CGPoint,
                                   anchor: CGPoint = CGPoint(x: 0.5, y: 0.5)) -> CALayer {
        let layer = makeSizedLayer(image, frame: CGRect(origin: .zero, size: size))
        layer.anchorPoint = anchor
        layer.position = position
        return layer
    }

    private func makeImageLayer(_ image: CGImage, in box: CGRect) -> CALayer {
        let (rect, _) = PetCharacter.fitBottom(size: CGSize(width: image.width, height: image.height), in: box)
        return makeSizedLayer(image, frame: rect)
    }

    private func makeEmojiLayer(_ emoji: String, fontSize: CGFloat) -> CALayer {
        let image = PetBitmapRenderer.renderView(Text(emoji).font(.system(size: fontSize)), scale: backingScale)
        let size = image.map { CGSize(width: CGFloat($0.width) / backingScale, height: CGFloat($0.height) / backingScale) } ?? .zero
        let layer = makeCenteredLayer(image, size: size, position: .zero)
        layer.contentsScale = backingScale
        return layer
    }
}
