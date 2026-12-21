import SwiftUI

struct PetCharacter: View {
    static let baseSize = CGSize(width: 120, height: 104)

    let mode: PetMode
    let exercise: ExerciseKind?
    /// sprite가 nil이면 기본 펫을 그린다.
    var appearance = PetAppearance()
    var scale: CGFloat = 1
    /// 개발용: 정해진 시각의 한 장면만 그린다 (--render-frames)
    var fixedTime: Double? = nil

    var body: some View {
        Group {
            if let fixedTime {
                scene(t: fixedTime)
            } else {
                TimelineView(.animation(minimumInterval: 1.0 / 30)) { context in
                    scene(t: context.date.timeIntervalSinceReferenceDate)
                }
            }
        }
        .frame(width: Self.baseSize.width * scale, height: Self.baseSize.height * scale)
    }

    private func scene(t: Double) -> some View {
        figure(t: t)
            .frame(width: Self.baseSize.width, height: Self.baseSize.height)
            .scaleEffect(scale)
    }

    private func figure(t: Double) -> some View {
        let alerting = mode == .alerting
        let celebrating = mode == .celebrating
        let bounce = CGFloat(alerting || celebrating ? -abs(sin(t * (alerting ? 7 : 5))) * 12 : 0)
        // 숨쉬기: 가로세로 같은 비율로 살짝 커졌다 작아졌다 (세로로만 늘리면 비율이 어색함)
        let breathe = 1 + sin(t * 2) * 0.02
        let wiggle = alerting ? sin(t * 14) * 4 : 0
        let armAngle = celebrating ? -140.0 : (alerting ? -60 + sin(t * 14) * 25 : 0)

        // 그림자는 그림 맨 아래(몸통) 밑에. 그림은 112x98 안에 비율 유지로 아래·가운데 정렬된다.
        var shadowX: CGFloat = 0
        if appearance.frame == nil, let sprite = appearance.sprite {
            shadowX = (sprite.footCenter - 0.5) * min(112, 98 * sprite.aspect)
        }

        return ZStack {
            Ellipse()
                .fill(Color.black.opacity(0.15))
                .frame(width: 70 + bounce * 1.5, height: 9)
                .offset(x: shadowX, y: 46)

            if let frame = appearance.frame, let sprite = appearance.sprite {
                framedFigure(frame, sprite: sprite, t: t, bounce: bounce, breathe: breathe, wiggle: wiggle)
            } else {
                Group {
                    if let sprite = appearance.sprite {
                        imageFigure(sprite, t: t)
                    } else {
                        defaultFigure(t: t, armAngle: armAngle)
                    }
                }
                .scaleEffect(breathe, anchor: .bottom)
                .rotationEffect(.degrees(wiggle))
                .offset(y: bounce)
            }

            if alerting {
                Text("❗️")
                    .font(.system(size: 20))
                    .offset(x: 46, y: -42 + bounce)
            }
            if celebrating {
                let p = (t * 0.8).truncatingRemainder(dividingBy: 1)
                let q = (t * 0.8 + 0.5).truncatingRemainder(dividingBy: 1)
                Text("💛").font(.system(size: 16))
                    .offset(x: 44, y: -30 - p * 28).opacity(1 - p)
                Text("✨").font(.system(size: 14))
                    .offset(x: -46, y: -26 - q * 28).opacity(1 - q)
            }
        }
    }

    private func defaultFigure(t: Double, armAngle: Double) -> some View {
        ZStack {
            HStack(spacing: 26) { foot; foot }
                .offset(y: 38)
            arm.rotationEffect(.degrees(armAngle), anchor: .trailing).offset(x: -50, y: 6)
            arm.rotationEffect(.degrees(-armAngle), anchor: .leading).offset(x: 50, y: 6)
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .fill(Palette.body)
                .frame(width: 90, height: 74)
            face(t: t).offset(y: -2)
        }
    }

    /// 이미지 캐릭터는 눈만 따로 움직일 수 없으니, 운동 중에는 몸 전체를 운동 방향으로 살짝 흔든다.
    private func imageFigure(_ sprite: Sprite, t: Double) -> some View {
        let sway: CGSize
        // 눈동자를 직접 그리거나 액자 안에 있으면 몸을 흔들지 않는다
        let canSway = appearance.liveEyes == nil && appearance.frame == nil
        if case .exercising = mode, canSway, let g = exercise?.gaze(at: t) {
            sway = CGSize(width: g.width * (exercise == .leftRight ? 8 : 6), height: g.height * (exercise == .upDown ? 5 : 4))
        } else {
            sway = .zero
        }
        return Group {
            if let blink = appearance.blink, eyesClosed(t: t) {
                spriteImage(blink, t: t)
            } else if let eyes = appearance.liveEyes {
                liveEyesFigure(eyes, t: t)
            } else {
                spriteImage(sprite, t: t)
            }
        }
        .frame(width: 112, height: 98, alignment: .bottom)
        .offset(sway)
    }

    /// 액자(창문 등)는 고정하고 그 안의 캐릭터만 살짝 움직인다. 캐릭터는 액자 뒤 배경의 불투명한 영역 안에서만 보인다.
    /// mask는 그 크기로 굳혀진 뒤 확대되므로 실제 표시 크기(scale배)로 그리고 1/scale로 줄인다.
    private func framedFigure(_ frame: FrameLayers, sprite: Sprite, t: Double,
                              bounce: CGFloat, breathe: CGFloat, wiggle: Double) -> some View {
        let box = CGSize(width: 112 * scale, height: 98 * scale)
        func layer(_ image: CGImage) -> some View {
            Image(decorative: image, scale: 1)
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fit)
                .frame(width: box.width, height: box.height, alignment: .bottom)
        }
        return ZStack {
            layer(frame.back)
            imageFigure(sprite, t: t)
                .scaleEffect(scale)
                .frame(width: box.width, height: box.height)
                .scaleEffect(1 + (breathe - 1) * 0.6, anchor: .bottom)
                .rotationEffect(.degrees(wiggle * 0.3))
                // 인물 그림은 액자 아래 끝에서 잘려 있으므로 위로 뛰면 아래가 비어 보인다. 아래로 살짝 숙였다 올라오게.
                .offset(y: -bounce * 0.35 * scale)
                .mask(layer(frame.back))
            layer(frame.front)
        }
        .frame(width: box.width, height: box.height)
        .scaleEffect(1 / scale)
        .frame(width: 112, height: 98)
    }

    private func spriteImage(_ sprite: Sprite, t: Double) -> some View {
        Image(decorative: sprite.frame(at: t), scale: 1)
            .resizable()
            .interpolation(.high)
            .aspectRatio(contentMode: .fit)
    }

    /// 눈동자를 지운 이미지 위에 눈동자를 그린다. 흰자 마스크 밖(눈꺼풀·코 등)에는 그려지지 않는다.
    /// mask는 그 크기 그대로 한 번 그림으로 굳힌 뒤 확대되므로, 바깥의 scaleEffect(scale)를 상쇄하도록
    /// 실제 표시 크기(scale배)로 그린 다음 1/scale로 줄인다. 그래야 눈동자가 깍두기처럼 크기가 바뀌지 않는다.
    private func liveEyesFigure(_ eyes: LiveEyes, t: Double) -> some View {
        let box = CGSize(width: 112 * scale, height: 98 * scale)
        let iw = CGFloat(eyes.base.width), ih = CGFloat(eyes.base.height)
        let k = min(box.width / iw, box.height / ih)
        let rect = CGRect(x: (box.width - iw * k) / 2, y: box.height - ih * k, width: iw * k, height: ih * k)
        let look = pupilOffset(t: t)
        let config = eyes.config
        // 사용자가 고른 눈 색: 홍채가 있으면 홍채(그라데이션도 같은 색 계열로), 없으면 눈동자를 칠한다
        let special = eyes.tint.flatMap(SpecialEye.init)
        let tint = special == nil ? eyes.tint : nil
        let irisColor = tint ?? config.irisColor
        let irisGradient = tint.map { [Color(hex: $0), Color(hex: $0, brightness: 0.65)] }
            ?? config.irisGradient?.map { Color(hex: $0) }
        let pupilColor = config.irisRadius == nil ? (tint ?? config.pupilColor) : config.pupilColor
        // 특이한 눈은 홍채(없으면 눈동자) 자리를 통째로 바꾼다. 작은 점 눈은 모양이 보이도록 조금 키운다.
        let specialRadius = config.irisRadius ?? (eyes.pupilImages.isEmpty ? config.pupilRadius * 1.5 : config.pupilRadius)

        return ZStack(alignment: .topLeading) {
            Image(decorative: eyes.base, scale: 1)
                .resizable()
                .interpolation(.high)
                .frame(width: rect.width, height: rect.height)

            ZStack {
                ForEach(config.eyes.indices, id: \.self) { index in
                    let eye = config.eyes[index]
                    let center = CGPoint(x: (eye.x + look.width * eye.rangeX) * k,
                                         y: (eye.y + look.height * eye.rangeY) * k)
                    if let special {
                        SpecialPupil(style: special, radius: specialRadius * k)
                            .position(center)
                    } else if let image = eyes.pupilImages[index] {
                        Image(decorative: image, scale: 1)
                            .resizable()
                            .interpolation(.high)
                            .frame(width: CGFloat(image.width) * k, height: CGFloat(image.height) * k)
                            .position(center)
                    } else {
                        if let r = config.irisRadius, let color = irisColor {
                            let inner = config.irisRingColor == nil ? r : r * 0.82
                            if let ring = config.irisRingColor {
                                dot(radius: r * k, color: Color(hex: ring), at: center)
                            }
                            if let stops = irisGradient, !stops.isEmpty {
                                Circle()
                                    .fill(LinearGradient(colors: stops, startPoint: .top, endPoint: .bottom))
                                    .frame(width: inner * 2 * k, height: inner * 2 * k)
                                    .position(center)
                            } else {
                                dot(radius: inner * k, color: Color(hex: color), at: center)
                            }
                        }
                        dot(radius: config.pupilRadius * k, color: Color(hex: pupilColor), at: center)
                        if config.highlight ?? true {
                            let r = config.irisRadius ?? config.pupilRadius
                            if config.highlightStyle == "anime" {
                                dot(radius: r * 0.26 * k, color: .white,
                                    at: CGPoint(x: center.x - r * 0.38 * k, y: center.y - r * 0.38 * k))
                                dot(radius: r * 0.11 * k, color: .white,
                                    at: CGPoint(x: center.x + r * 0.42 * k, y: center.y + r * 0.4 * k))
                            } else {
                                let hr = r * 0.3 * k
                                dot(radius: hr, color: .white, at: CGPoint(x: center.x + hr * 1.2, y: center.y - hr * 1.2))
                            }
                        }
                    }
                }
            }
            .frame(width: rect.width, height: rect.height)
            .mask(
                Image(decorative: eyes.mask, scale: 1)
                    .resizable()
                    .interpolation(.high)
            )
        }
        .offset(x: rect.minX, y: rect.minY)
        .frame(width: box.width, height: box.height, alignment: .topLeading)
        .scaleEffect(1 / scale)
        .frame(width: 112, height: 98)
    }

    private func dot(radius: CGFloat, color: Color, at center: CGPoint) -> some View {
        Circle()
            .fill(color)
            .frame(width: radius * 2, height: radius * 2)
            .position(center)
    }

    private var foot: some View {
        Capsule().fill(Palette.bodyDark).frame(width: 18, height: 12)
    }

    private var arm: some View {
        Capsule().fill(Palette.body).frame(width: 16, height: 12)
    }

    private func face(t: Double) -> some View {
        let look = pupilOffset(t: t)
        let closed = eyesClosed(t: t)
        let happy = mode == .celebrating || mode == .awaitingConfirm
        let pupilScale: CGFloat = exercise == .farAway ? 0.75 : (mode == .alerting ? 1.15 : 1)

        return VStack(spacing: 5) {
            HStack(spacing: 16) {
                Eye(look: look, closed: closed, happy: happy, pupilScale: pupilScale, style: appearance.eyeColor)
                Eye(look: look, closed: closed, happy: happy, pupilScale: pupilScale, style: appearance.eyeColor)
            }
            ZStack {
                HStack(spacing: 40) {
                    Ellipse().fill(Palette.cheek.opacity(0.8)).frame(width: 11, height: 6)
                    Ellipse().fill(Palette.cheek.opacity(0.8)).frame(width: 11, height: 6)
                }
                mouth
            }
        }
    }

    @ViewBuilder private var mouth: some View {
        switch mode {
        case .alerting:
            Ellipse().fill(Palette.ink).frame(width: 7, height: 8)
        case .celebrating, .awaitingConfirm:
            ArcLine(bulgeUp: false)
                .stroke(Palette.ink, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                .frame(width: 14, height: 5)
        default:
            ArcLine(bulgeUp: false)
                .stroke(Palette.ink, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                .frame(width: 9, height: 3)
        }
    }

    /// -1...1 범위의 시선 방향. 운동 중에는 사용자가 따라할 수 있도록 눈동자로 동작을 보여준다.
    private func pupilOffset(t: Double) -> CGSize {
        switch (mode, exercise) {
        case (.exercising, let kind?) where kind.gaze(at: t) != nil: return kind.gaze(at: t)!
        case (.exercising, .farAway?): return CGSize(width: 0.3, height: -0.5)
        case (.alerting, _): return CGSize(width: 0, height: -0.6)
        default: return CGSize(width: sin(t * 0.7) * 0.6, height: sin(t * 0.45) * 0.3)
        }
    }

    private func eyesClosed(t: Double) -> Bool {
        if exercise == .closed { return true }
        if mode == .alerting || exercise != nil { return false }
        return t.truncatingRemainder(dividingBy: 4) < 0.14  // 4초마다 깜빡
    }
}
