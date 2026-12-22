import SwiftUI

@MainActor
enum PetBitmapRenderer {
    static func renderView<V: View>(_ view: V, scale: CGFloat) -> CGImage? {
        let renderer = ImageRenderer(content: view)
        renderer.scale = scale
        return renderer.cgImage
    }

    static func renderFlipped(size: CGSize, backingScale: CGFloat, draw: (CGContext) -> Void) -> CGImage? {
        let pw = max(1, Int(ceil(size.width * backingScale)))
        let ph = max(1, Int(ceil(size.height * backingScale)))
        guard let ctx = CGContext.rgba(width: pw, height: ph) else { return nil }
        ctx.translateBy(x: 0, y: CGFloat(ph))
        ctx.scaleBy(x: backingScale, y: -backingScale)
        draw(ctx)
        return ctx.makeImage()
    }

    static func renderSpecialPupil(_ style: SpecialEye, radius: CGFloat, size: CGFloat, scale: CGFloat) -> CGImage? {
        renderView(SpecialPupil(style: style, radius: radius).frame(width: size, height: size), scale: scale)
    }

    static func renderEllipseImage(width: Int, height: Int, color: CGColor) -> CGImage? {
        guard let ctx = CGContext.rgba(width: width, height: height) else { return nil }
        ctx.setFillColor(color)
        ctx.fillEllipse(in: CGRect(x: 0, y: 0, width: width, height: height))
        return ctx.makeImage()
    }

    static func renderSocketTint(size: CGSize, fullRect: CGRect, maskOrigin: CGPoint,
                                hex: String, backingScale: CGFloat) -> CGImage? {
        let rgb = parseHexRGB(hex)
        guard let grad = CGGradient(
            colorSpace: .srgb,
            colorComponents: [rgb.r, rgb.g, rgb.b, 1, rgb.r * 0.48, rgb.g * 0.48, rgb.b * 0.48, 1],
            locations: [0, 1], count: 2
        ) else { return nil }
        return renderFlipped(size: size, backingScale: backingScale) { ctx in
            let center = CGPoint(x: fullRect.midX - maskOrigin.x, y: fullRect.midY - maskOrigin.y)
            ctx.drawRadialGradient(grad, startCenter: center, startRadius: 0,
                                   endCenter: center, endRadius: fullRect.width / 2,
                                   options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        }
    }

    static func renderVectorPupil(style: LiveEyes.RenderStyle, k: CGFloat,
                                  canvasSize: CGFloat, backingScale: CGFloat) -> CGImage? {
        renderFlipped(size: CGSize(width: canvasSize, height: canvasSize), backingScale: backingScale) { ctx in
            let c = CGPoint(x: canvasSize / 2, y: canvasSize / 2)
            func dot(_ r: CGFloat, _ color: CGColor, at pt: CGPoint) {
                ctx.setFillColor(color)
                ctx.fillEllipse(in: CGRect(x: pt.x - r, y: pt.y - r, width: r * 2, height: r * 2))
            }
            if let r = style.irisRadius, let inner = style.irisInnerRadius,
               style.irisGradient != nil || style.irisColor != nil {
                if let ringColor = style.irisRingColor { dot(r * k, ringColor, at: c) }
                if let colors = style.irisGradient,
                   let cgGrad = CGGradient(colorsSpace: .srgb, colors: colors as CFArray, locations: nil) {
                    let ir = inner * k
                    let rect = CGRect(x: c.x - ir, y: c.y - ir, width: ir * 2, height: ir * 2)
                    ctx.saveGState()
                    ctx.addEllipse(in: rect)
                    ctx.clip()
                    ctx.drawLinearGradient(cgGrad, start: CGPoint(x: c.x, y: rect.minY),
                                           end: CGPoint(x: c.x, y: rect.maxY), options: [])
                    ctx.restoreGState()
                } else if let irisColor = style.irisColor {
                    dot(inner * k, irisColor, at: c)
                }
            }
            dot(style.pupilRadius * k, style.pupilColor, at: c)
            if style.highlight {
                let r = style.highlightBaseRadius
                if style.animeHighlight {
                    dot(r * 0.26 * k, .white, at: CGPoint(x: c.x - r * 0.38 * k, y: c.y - r * 0.38 * k))
                    dot(r * 0.11 * k, .white, at: CGPoint(x: c.x + r * 0.42 * k, y: c.y + r * 0.4 * k))
                } else {
                    let hr = r * 0.3 * k
                    dot(hr, .white, at: CGPoint(x: c.x + hr * 1.2, y: c.y - hr * 1.2))
                }
            }
        }
    }
}
