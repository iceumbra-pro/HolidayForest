import SwiftUI

struct GiftBoxSpec {
    let wFrac: CGFloat
    let hFrac: CGFloat
    let groundOffsetX: CGFloat // fraction of treeW relative to treeCX
    let groundOffsetY: CGFloat // fraction of treeH below treeBaseY
}

enum ForestArt {
    // 0=tiny (Bear), 1=small-med (Boar), 2=medium (Fox), 3=large (Wolf), 4=huge (Hare family)
    static let boxSpecs: [GiftBoxSpec] = [
        GiftBoxSpec(wFrac: 0.044, hFrac: 0.036, groundOffsetX:  0.03, groundOffsetY: 0.042),
        GiftBoxSpec(wFrac: 0.068, hFrac: 0.056, groundOffsetX:  0.17, groundOffsetY: 0.040),
        GiftBoxSpec(wFrac: 0.092, hFrac: 0.074, groundOffsetX: -0.14, groundOffsetY: 0.038),
        GiftBoxSpec(wFrac: 0.120, hFrac: 0.096, groundOffsetX:  0.34, groundOffsetY: 0.032),
        GiftBoxSpec(wFrac: 0.168, hFrac: 0.130, groundOffsetX: -0.34, groundOffsetY: 0.030)
    ]

    // Shared 2.5D storybook lighting & articulated-limb helpers
    static func rimLight(isNight: Bool) -> Color {
        isNight
            ? Color(red: 0.72, green: 0.86, blue: 1.00).opacity(0.46)
            : Color(red: 1.00, green: 0.98, blue: 0.88).opacity(0.54)
    }

    static func warmBounce(isNight: Bool) -> Color {
        isNight
            ? Color(red: 1.00, green: 0.78, blue: 0.42).opacity(0.22)
            : Color(red: 1.00, green: 0.94, blue: 0.80).opacity(0.18)
    }

    static func drawContactShadow(ctx: GraphicsContext, cx: CGFloat, cy: CGFloat, rx: CGFloat, ry: CGFloat, isNight: Bool, strength: Double = 1.0) {
        let a = (isNight ? 0.50 : 0.28) * strength
        ctx.fill(
            Path(ellipseIn: CGRect(x: cx - rx, y: cy - ry, width: rx * 2, height: ry * 2)),
            with: .radialGradient(
                Gradient(colors: [
                    Color(red: 0.04, green: 0.09, blue: 0.20).opacity(a),
                    Color(red: 0.06, green: 0.14, blue: 0.28).opacity(a * 0.45),
                    Color.clear
                ]),
                center: CGPoint(x: cx, y: cy), startRadius: 1, endRadius: rx
            )
        )
    }

    // Articulated 2-segment leg: upper thigh/shoulder -> bending knee/hock -> lower shin -> rounded paw/hoof
    static func drawJointedLeg(
        ctx: GraphicsContext,
        hip: CGPoint,
        upperLen: CGFloat,
        lowerLen: CGFloat,
        phaseAngle: Double,
        strideAmp: Double,
        isFront: Bool,
        isIdle: Bool,
        thickness: CGFloat,
        topColor: Color,
        pawColor: Color
    ) {
        let swing = isIdle ? 0.0 : sin(phaseAngle)
        let lift = isIdle ? 0.0 : max(0.0, cos(phaseAngle))
        let upperAng = swing * strideAmp * 0.85 + (isFront ? 0.08 : -0.10)
        let kneeBend = isFront ? (-lift * 0.52 - 0.10) : (lift * 0.58 + 0.14)
        let lowerAng = upperAng + kneeBend

        let knee = CGPoint(
            x: hip.x + CGFloat(sin(upperAng)) * upperLen,
            y: hip.y + CGFloat(cos(upperAng)) * upperLen
        )
        let pawRawY = knee.y + CGFloat(cos(lowerAng)) * lowerLen
        let paw = CGPoint(
            x: knee.x + CGFloat(sin(lowerAng)) * lowerLen,
            y: min(0.0, pawRawY)
        )

        var legPath = Path()
        legPath.move(to: hip)
        legPath.addLine(to: knee)
        legPath.addLine(to: paw)

        ctx.stroke(
            legPath,
            with: .linearGradient(
                Gradient(stops: [
                    .init(color: topColor, location: 0.0),
                    .init(color: topColor, location: 0.62),
                    .init(color: pawColor, location: 1.0)
                ]),
                startPoint: hip, endPoint: paw
            ),
            style: StrokeStyle(lineWidth: thickness, lineCap: .round, lineJoin: .round)
        )
        // Soft rounded paw pad touching snow
        let prX = thickness * 0.64
        let prY = thickness * 0.42
        ctx.fill(Path(ellipseIn: CGRect(x: paw.x - prX * 0.65, y: paw.y - prY, width: prX * 1.65, height: prY * 1.8)),
                 with: .color(pawColor))
    }

    static func drawGiftBox(ctx: GraphicsContext, bottomCenter: CGPoint, width w: CGFloat, height h: CGFloat, isNight: Bool, tilt: Double = 0.0, drawShadow: Bool = true) {
        var g = ctx
        g.translateBy(x: bottomCenter.x, y: bottomCenter.y)
        g.rotate(by: .radians(tilt))

        if drawShadow {
            g.fill(
                Path(ellipseIn: CGRect(x: -w * 0.56, y: -h * 0.07, width: w * 1.12, height: max(3.5, h * 0.18))),
                with: .color(Color(red: 0.05, green: 0.11, blue: 0.24).opacity(isNight ? 0.46 : 0.26))
            )
        }

        let bodyRect = CGRect(x: -w * 0.5, y: -h, width: w, height: h)
        let redLight = Color(red: 0.96, green: 0.24, blue: 0.24)
        let redMid = Color(red: 0.78, green: 0.10, blue: 0.14)
        let redDark = Color(red: 0.44, green: 0.04, blue: 0.07)
        g.fill(Path(roundedRect: bodyRect, cornerRadius: max(1.8, w * 0.07)), with: .linearGradient(
            Gradient(colors: [redLight, redMid, redDark]),
            startPoint: CGPoint(x: -w * 0.5, y: -h), endPoint: CGPoint(x: w * 0.5, y: 0)
        ))
        // Subtle glossy sheen along top-left edge
        g.stroke(Path(roundedRect: bodyRect.insetBy(dx: 0.8, dy: 0.8), cornerRadius: max(1.5, w * 0.06)),
                 with: .color(rimLight(isNight: isNight).opacity(0.45)), lineWidth: max(0.7, w * 0.018))

        // Slightly wider sculpted box lid with drop shadow
        let lidH = max(3.2, h * 0.27)
        let lidRect = CGRect(x: -w * 0.535, y: -h, width: w * 1.07, height: lidH)
        g.fill(Path(CGRect(x: -w * 0.5, y: -h + lidH, width: w, height: max(1.5, h * 0.07))),
               with: .color(Color.black.opacity(0.28)))
        g.fill(Path(roundedRect: lidRect, cornerRadius: max(1.6, w * 0.065)), with: .linearGradient(
            Gradient(colors: [Color(red: 1.00, green: 0.32, blue: 0.30), redMid, redDark.opacity(0.9)]),
            startPoint: CGPoint(x: -w * 0.5, y: -h), endPoint: CGPoint(x: w * 0.5, y: -h + lidH)
        ))

        // Metallic golden satin ribbons
        let ribW = max(2.2, w * 0.145)
        let goldHi = Color(red: 1.00, green: 0.93, blue: 0.56)
        let goldMid = Color(red: 0.96, green: 0.76, blue: 0.22)
        let goldDeep = Color(red: 0.74, green: 0.48, blue: 0.09)
        g.fill(Path(CGRect(x: -ribW * 0.5, y: -h, width: ribW, height: h)), with: .linearGradient(
            Gradient(colors: [goldDeep, goldHi, goldMid, goldDeep]),
            startPoint: CGPoint(x: -ribW * 0.5, y: -h), endPoint: CGPoint(x: ribW * 0.5, y: -h)
        ))
        g.fill(Path(CGRect(x: -w * 0.5, y: -h * 0.55 - ribW * 0.4, width: w, height: ribW * 0.8)), with: .linearGradient(
            Gradient(colors: [goldHi, goldMid, goldDeep]),
            startPoint: CGPoint(x: 0, y: -h * 0.62), endPoint: CGPoint(x: 0, y: -h * 0.46)
        ))

        // Lush double-loop satin bow
        let bowR = max(3.2, w * 0.21)
        for side in [-1.0, 1.0] {
            var loop = Path()
            let sx = CGFloat(side)
            loop.move(to: CGPoint(x: 0, y: -h))
            loop.addCurve(to: CGPoint(x: sx * bowR, y: -h - bowR * 0.58),
                          control1: CGPoint(x: sx * bowR * 0.35, y: -h - bowR * 1.02),
                          control2: CGPoint(x: sx * bowR * 1.18, y: -h - bowR * 0.96))
            loop.addCurve(to: CGPoint(x: 0, y: -h),
                          control1: CGPoint(x: sx * bowR * 0.94, y: -h - bowR * 0.06),
                          control2: CGPoint(x: sx * bowR * 0.34, y: -h))
            loop.closeSubpath()
            g.fill(loop, with: .linearGradient(Gradient(colors: [goldHi, goldMid, goldDeep]),
                                                startPoint: CGPoint(x: 0, y: -h - bowR), endPoint: CGPoint(x: 0, y: -h)))
        }
        g.fill(Path(ellipseIn: CGRect(x: -bowR * 0.28, y: -h - bowR * 0.28, width: bowR * 0.56, height: bowR * 0.50)),
               with: .radialGradient(Gradient(colors: [goldHi, goldMid]), center: CGPoint(x: -1, y: -h - 1), startRadius: 0.5, endRadius: bowR * 0.32))

    }

    static func drawSantaSleigh(ctx: GraphicsContext, x: CGFloat, y: CGFloat, s: CGFloat, phase: Double, hasGifts: Bool, standing: Bool, waving: Bool, t: TimeInterval, isNight: Bool) {
        var c = ctx
        c.translateBy(x: x, y: y)

        // Deep soft shadow under sleigh & reindeer + warm lantern glow pool on snow
        drawContactShadow(ctx: c, cx: s * 0.14, cy: 0, rx: s * 1.92, ry: s * 0.14, isNight: isNight, strength: 1.05)
        if isNight {
            c.fill(Path(ellipseIn: CGRect(x: -s * 0.45, y: -s * 0.16, width: s * 1.25, height: s * 0.32)),
                   with: .radialGradient(Gradient(colors: [Color(red: 1.0, green: 0.78, blue: 0.36).opacity(0.28), Color.clear]),
                                         center: CGPoint(x: s * 0.18, y: 0), startRadius: 4, endRadius: s * 0.65))
        }

        // Articulated reindeer (Rudolph!) pulling ahead
        let deerX = s * 1.28
        let bob = standing ? 0.0 : -CGFloat(abs(sin(phase * 9.0))) * s * 0.036
        drawReindeer(ctx: c, x: deerX, y: bob, s: s * 0.94, phase: phase, idle: standing, isNight: isNight, t: t)

        // Leather reins connecting Santa's hand to Rudolph's brass collar
        let santaStandLift: CGFloat = standing ? s * 0.20 : 0.0
        let handPt = CGPoint(x: -s * 0.20, y: -s * 0.92 - santaStandLift)
        let bridlePt = CGPoint(x: deerX + s * 0.50, y: -s * 0.94 + bob)
        var reins = Path()
        reins.move(to: handPt)
        reins.addQuadCurve(to: bridlePt, control: CGPoint(x: (handPt.x + bridlePt.x) * 0.5, y: -s * 0.60 + bob * 0.5))
        c.stroke(reins, with: .color(Color(red: 0.36, green: 0.20, blue: 0.10)), style: StrokeStyle(lineWidth: max(1.8, s * 0.032), lineCap: .round))

        // Gifts stacked richly in the back of the sleigh before unloading
        if hasGifts {
            drawGiftBox(ctx: c, bottomCenter: CGPoint(x: -s * 1.04, y: -s * 0.50), width: s * 0.44, height: s * 0.34, isNight: isNight, tilt: -0.08, drawShadow: false)
            drawGiftBox(ctx: c, bottomCenter: CGPoint(x: -s * 0.72, y: -s * 0.52), width: s * 0.32, height: s * 0.26, isNight: isNight, tilt: 0.06, drawShadow: false)
            drawGiftBox(ctx: c, bottomCenter: CGPoint(x: -s * 0.88, y: -s * 0.80), width: s * 0.26, height: s * 0.22, isNight: isNight, tilt: -0.04, drawShadow: false)
            drawGiftBox(ctx: c, bottomCenter: CGPoint(x: -s * 0.62, y: -s * 0.74), width: s * 0.20, height: s * 0.16, isNight: isNight, tilt: 0.10, drawShadow: false)
            drawGiftBox(ctx: c, bottomCenter: CGPoint(x: -s * 1.06, y: -s * 0.82), width: s * 0.15, height: s * 0.12, isNight: isNight, tilt: 0.04, drawShadow: false)
        }

        // Santa Claus with fluttering scarf & bobbing pom-pom
        drawSanta(ctx: c, x: -s * 0.46, y: -s * 0.42 - santaStandLift, s: s * 0.88, standing: standing, waving: waving, t: t, isNight: isNight)

        // Brass-gold curved runners with highlight
        let goldHi = Color(red: 1.00, green: 0.90, blue: 0.52)
        let goldRunner = Color(red: 0.86, green: 0.64, blue: 0.20)
        var runner = Path()
        runner.move(to: CGPoint(x: -s * 1.48, y: -s * 0.04))
        runner.addLine(to: CGPoint(x: s * 0.04, y: -s * 0.04))
        runner.addQuadCurve(to: CGPoint(x: s * 0.30, y: -s * 0.30), control: CGPoint(x: s * 0.28, y: -s * 0.04))
        runner.addQuadCurve(to: CGPoint(x: s * 0.18, y: -s * 0.44), control: CGPoint(x: s * 0.32, y: -s * 0.44))
        c.stroke(runner, with: .linearGradient(Gradient(colors: [goldRunner, goldHi, goldRunner]), startPoint: CGPoint(x: -s * 1.4, y: 0), endPoint: CGPoint(x: s * 0.3, y: -s * 0.4)),
                 style: StrokeStyle(lineWidth: max(3.0, s * 0.058), lineCap: .round))
        for sx in [-s * 1.12, -s * 0.28] {
            var strut = Path()
            strut.move(to: CGPoint(x: sx, y: -s * 0.04))
            strut.addLine(to: CGPoint(x: sx, y: -s * 0.25))
            c.stroke(strut, with: .color(goldRunner), style: StrokeStyle(lineWidth: max(2.2, s * 0.044), lineCap: .round))
        }

        // Sculpted crimson lacquer sleigh body with golden trim
        var body = Path()
        body.move(to: CGPoint(x: -s * 1.42, y: -s * 0.22))
        body.addLine(to: CGPoint(x: -s * 0.02, y: -s * 0.22))
        body.addQuadCurve(to: CGPoint(x: s * 0.18, y: -s * 0.56), control: CGPoint(x: s * 0.12, y: -s * 0.32))
        body.addQuadCurve(to: CGPoint(x: -s * 0.20, y: -s * 0.54), control: CGPoint(x: s * 0.0, y: -s * 0.59))
        body.addLine(to: CGPoint(x: -s * 0.48, y: -s * 0.46))
        body.addLine(to: CGPoint(x: -s * 1.04, y: -s * 0.48))
        body.addQuadCurve(to: CGPoint(x: -s * 1.46, y: -s * 0.88), control: CGPoint(x: -s * 1.38, y: -s * 0.54))
        body.addQuadCurve(to: CGPoint(x: -s * 1.42, y: -s * 0.22), control: CGPoint(x: -s * 1.56, y: -s * 0.62))
        body.closeSubpath()
        c.fill(body, with: .linearGradient(
            Gradient(colors: [Color(red: 0.82, green: 0.15, blue: 0.16), Color(red: 0.58, green: 0.07, blue: 0.09), Color(red: 0.32, green: 0.03, blue: 0.05)]),
            startPoint: CGPoint(x: -s * 0.7, y: -s * 0.86), endPoint: CGPoint(x: -s * 0.7, y: -s * 0.18)
        ))
        c.stroke(body, with: .linearGradient(Gradient(colors: [goldHi, goldRunner]), startPoint: CGPoint(x: -s * 1.4, y: -s * 0.8), endPoint: CGPoint(x: s * 0.2, y: -s * 0.2)), lineWidth: max(2.0, s * 0.034))

        // Hanging golden lantern glowing warmly at the sleigh prow
        let lPos = CGPoint(x: s * 0.19, y: -s * 0.56 + CGFloat(sin(t * 3.8) * 1.5))
        let lGlow = s * 0.42 * CGFloat(0.88 + 0.12 * sin(t * 5.2))
        c.fill(Path(ellipseIn: CGRect(x: lPos.x - lGlow, y: lPos.y - lGlow, width: lGlow * 2, height: lGlow * 2)),
               with: .radialGradient(Gradient(colors: [Color(red: 1.0, green: 0.90, blue: 0.48).opacity(isNight ? 0.68 : 0.25), Color.clear]),
                                     center: lPos, startRadius: 1, endRadius: lGlow))
        c.fill(Path(roundedRect: CGRect(x: lPos.x - s * 0.055, y: lPos.y - s * 0.075, width: s * 0.11, height: s * 0.14), cornerRadius: 3),
               with: .color(Color(red: 1.0, green: 0.92, blue: 0.58)))
        c.stroke(Path(roundedRect: CGRect(x: lPos.x - s * 0.055, y: lPos.y - s * 0.075, width: s * 0.11, height: s * 0.14), cornerRadius: 3),
                 with: .color(goldRunner), lineWidth: max(1.0, s * 0.02))
    }

    private static func drawSanta(ctx: GraphicsContext, x: CGFloat, y: CGFloat, s: CGFloat, standing: Bool, waving: Bool, t: TimeInterval, isNight: Bool) {
        var sc = ctx
        let breath = CGFloat(sin(t * 2.1) * 0.015)
        sc.translateBy(x: x, y: y)
        sc.scaleBy(x: 1.0 + breath * 0.5, y: 1.0 - breath)

        // Trousers & warm fur-trimmed boots when standing inside the sleigh
        if standing {
            let pantCol = Color(red: 0.68, green: 0.09, blue: 0.11)
            let bootCol = Color(red: 0.14, green: 0.11, blue: 0.10)
            for lx in [-s * 0.14, s * 0.06] {
                sc.fill(Path(roundedRect: CGRect(x: lx - s * 0.04, y: -s * 0.04, width: s * 0.16, height: s * 0.24), cornerRadius: 4),
                        with: .linearGradient(Gradient(colors: [pantCol, Color(red: 0.42, green: 0.04, blue: 0.06)]), startPoint: CGPoint(x: lx - s * 0.04, y: 0), endPoint: CGPoint(x: lx + s * 0.12, y: 0)))
                sc.fill(Path(roundedRect: CGRect(x: lx - s * 0.04, y: s * 0.16, width: s * 0.22, height: s * 0.10), cornerRadius: 4),
                        with: .color(bootCol))
                sc.fill(Path(roundedRect: CGRect(x: lx - s * 0.05, y: s * 0.13, width: s * 0.18, height: s * 0.055), cornerRadius: 2.5),
                        with: .color(Color(red: 0.96, green: 0.97, blue: 0.99)))
            }
        }

        // Volumetric plush red coat
        let coatH: CGFloat = standing ? s * 0.74 : s * 0.56
        let coatRect = CGRect(x: -s * 0.30, y: -coatH, width: s * 0.60, height: coatH)
        sc.fill(Path(roundedRect: coatRect, cornerRadius: s * 0.18), with: .radialGradient(
            Gradient(colors: [Color(red: 0.98, green: 0.20, blue: 0.20), Color(red: 0.78, green: 0.10, blue: 0.12), Color(red: 0.46, green: 0.04, blue: 0.06)]),
            center: CGPoint(x: -s * 0.06, y: -coatH * 0.68), startRadius: s * 0.04, endRadius: s * 0.58
        ))
        // Rim light along shoulder
        sc.stroke(Path(roundedRect: coatRect.insetBy(dx: 1, dy: 1), cornerRadius: s * 0.17),
                  with: .color(rimLight(isNight: isNight).opacity(0.45)), lineWidth: max(0.8, s * 0.02))

        // Leather belt, brass buckle & thick fur trim
        sc.fill(Path(CGRect(x: -s * 0.30, y: -coatH * 0.42, width: s * 0.60, height: s * 0.095)), with: .color(Color(red: 0.12, green: 0.09, blue: 0.09)))
        sc.fill(Path(roundedRect: CGRect(x: -s * 0.06, y: -coatH * 0.435, width: s * 0.13, height: s * 0.125), cornerRadius: 2), with: .color(Color(red: 0.98, green: 0.80, blue: 0.28)))
        sc.fill(Path(roundedRect: CGRect(x: -s * 0.32, y: -s * 0.08, width: s * 0.64, height: s * 0.105), cornerRadius: 5), with: .color(Color(red: 0.97, green: 0.98, blue: 1.0)))

        // Fluttering cozy knitted scarf trailing behind
        let sw1 = CGFloat(sin(t * 5.2) * s * 0.07)
        let sw2 = CGFloat(sin(t * 5.2 - 1.1) * s * 0.12)
        var scarf = Path()
        scarf.move(to: CGPoint(x: -s * 0.12, y: -coatH + s * 0.04))
        scarf.addCurve(to: CGPoint(x: -s * 0.56, y: -coatH + s * 0.10 + sw2),
                       control1: CGPoint(x: -s * 0.28, y: -coatH + s * 0.02 + sw1),
                       control2: CGPoint(x: -s * 0.42, y: -coatH + s * 0.16 + sw1))
        sc.stroke(scarf, with: .color(Color(red: 0.96, green: 0.78, blue: 0.26)), style: StrokeStyle(lineWidth: max(3.5, s * 0.10), lineCap: .round))

        // Waving arm with fur cuff & warm mitten
        let waveAng = waving ? (-0.75 + sin(t * 7.5) * 0.38) : 0.25
        var arm = sc
        arm.translateBy(x: s * 0.16, y: -coatH * 0.78)
        arm.rotate(by: .radians(waveAng))
        arm.fill(Path(roundedRect: CGRect(x: -s * 0.07, y: -s * 0.06, width: s * 0.40, height: s * 0.145), cornerRadius: s * 0.065),
                 with: .linearGradient(Gradient(colors: [Color(red: 0.94, green: 0.18, blue: 0.18), Color(red: 0.64, green: 0.07, blue: 0.09)]), startPoint: CGPoint(x: 0, y: -s * 0.06), endPoint: CGPoint(x: 0, y: s * 0.08)))
        arm.fill(Path(roundedRect: CGRect(x: s * 0.23, y: -s * 0.07, width: s * 0.085, height: s * 0.165), cornerRadius: 4), with: .color(.white))
        arm.fill(Path(ellipseIn: CGRect(x: s * 0.29, y: -s * 0.075, width: s * 0.145, height: s * 0.15)), with: .color(Color(red: 0.20, green: 0.12, blue: 0.10)))

        // Warm sculpted face, blinking eye & rosy cheek
        let headY = -coatH - s * 0.16
        sc.fill(Path(ellipseIn: CGRect(x: -s * 0.18, y: headY - s * 0.16, width: s * 0.36, height: s * 0.34)),
                with: .radialGradient(Gradient(colors: [Color(red: 1.00, green: 0.88, blue: 0.76), Color(red: 0.92, green: 0.68, blue: 0.56)]),
                                      center: CGPoint(x: s * 0.02, y: headY - s * 0.06), startRadius: 2, endRadius: s * 0.22))
        sc.fill(Path(ellipseIn: CGRect(x: s * 0.05, y: headY - s * 0.02, width: s * 0.11, height: s * 0.08)),
                with: .radialGradient(Gradient(colors: [Color(red: 0.96, green: 0.50, blue: 0.48).opacity(0.75), Color.clear]),
                                      center: CGPoint(x: s * 0.10, y: headY + s * 0.02), startRadius: 1, endRadius: s * 0.06))
        sc.fill(Path(ellipseIn: CGRect(x: s * 0.14, y: headY - s * 0.04, width: s * 0.085, height: s * 0.072)),
                with: .radialGradient(Gradient(colors: [Color(red: 1.0, green: 0.64, blue: 0.58), Color(red: 0.88, green: 0.36, blue: 0.34)]),
                                      center: CGPoint(x: s * 0.17, y: headY - s * 0.02), startRadius: 1, endRadius: s * 0.05))
        let blink = t.truncatingRemainder(dividingBy: 3.9) > 3.74
        if blink {
            sc.stroke(Path { p in
                p.move(to: CGPoint(x: s * 0.04, y: headY - s * 0.06))
                p.addLine(to: CGPoint(x: s * 0.10, y: headY - s * 0.06))
            }, with: .color(.black), lineWidth: max(1.0, s * 0.022))
        } else {
            sc.fill(Path(ellipseIn: CGRect(x: s * 0.05, y: headY - s * 0.085, width: s * 0.046, height: s * 0.046)), with: .color(.black))
            sc.fill(Path(ellipseIn: CGRect(x: s * 0.066, y: headY - s * 0.08, width: s * 0.018, height: s * 0.018)), with: .color(.white))
        }

        // Layered fluffy white beard & mustache
        var beard = Path()
        beard.move(to: CGPoint(x: -s * 0.05, y: headY + s * 0.02))
        beard.addCurve(to: CGPoint(x: s * 0.21, y: headY + s * 0.04), control1: CGPoint(x: s * 0.06, y: headY + s * 0.02), control2: CGPoint(x: s * 0.18, y: headY + s * 0.02))
        beard.addCurve(to: CGPoint(x: -s * 0.05, y: headY + s * 0.02), control1: CGPoint(x: s * 0.23, y: headY + s * 0.34), control2: CGPoint(x: -s * 0.13, y: headY + s * 0.30))
        beard.closeSubpath()
        sc.fill(beard, with: .linearGradient(Gradient(colors: [.white, Color(red: 0.84, green: 0.88, blue: 0.94)]), startPoint: CGPoint(x: 0, y: headY), endPoint: CGPoint(x: 0, y: headY + s * 0.32)))

        // Drooping Santa hat with gently bobbing pom-pom
        let pomBob = CGFloat(sin(t * 4.4) * s * 0.03)
        var hat = Path()
        hat.move(to: CGPoint(x: -s * 0.20, y: headY - s * 0.12))
        hat.addQuadCurve(to: CGPoint(x: -s * 0.36, y: headY - s * 0.40 + pomBob), control: CGPoint(x: -s * 0.06, y: headY - s * 0.50))
        hat.addQuadCurve(to: CGPoint(x: s * 0.18, y: headY - s * 0.12), control: CGPoint(x: s * 0.04, y: headY - s * 0.34))
        hat.closeSubpath()
        sc.fill(hat, with: .linearGradient(Gradient(colors: [Color(red: 0.96, green: 0.18, blue: 0.18), Color(red: 0.62, green: 0.06, blue: 0.08)]), startPoint: CGPoint(x: 0, y: headY - s * 0.45), endPoint: CGPoint(x: 0, y: headY - s * 0.12)))
        sc.fill(Path(roundedRect: CGRect(x: -s * 0.22, y: headY - s * 0.185, width: s * 0.44, height: s * 0.105), cornerRadius: 5), with: .color(.white))
        sc.fill(Path(ellipseIn: CGRect(x: -s * 0.42, y: headY - s * 0.45 + pomBob, width: s * 0.15, height: s * 0.15)), with: .radialGradient(Gradient(colors: [.white, Color(red: 0.85, green: 0.89, blue: 0.95)]), center: CGPoint(x: -s * 0.36, y: headY - s * 0.40 + pomBob), startRadius: 1, endRadius: s * 0.09))
    }

    private static func drawReindeer(ctx: GraphicsContext, x: CGFloat, y: CGFloat, s: CGFloat, phase: Double, idle: Bool, isNight: Bool, t: TimeInterval) {
        var r = ctx
        r.translateBy(x: x, y: y)
        let furLight = Color(red: 0.80, green: 0.64, blue: 0.48)
        let fur = Color(red: 0.56, green: 0.37, blue: 0.23)
        let furDark = Color(red: 0.30, green: 0.19, blue: 0.11)
        let hoof = Color(red: 0.16, green: 0.11, blue: 0.09)
        let gait = phase * 9.0

        // Far articulated legs
        drawJointedLeg(ctx: r, hip: CGPoint(x: -s * 0.40, y: -s * 0.48), upperLen: s * 0.26, lowerLen: s * 0.24, phaseAngle: gait + .pi, strideAmp: 0.48, isFront: false, isIdle: idle, thickness: max(2.2, s * 0.088), topColor: furDark, pawColor: hoof)
        drawJointedLeg(ctx: r, hip: CGPoint(x:  s * 0.32, y: -s * 0.48), upperLen: s * 0.26, lowerLen: s * 0.24, phaseAngle: gait, strideAmp: 0.46, isFront: true, isIdle: idle, thickness: max(2.2, s * 0.084), topColor: furDark, pawColor: hoof)

        // Sculpted muscular body with moon rim highlight
        let bodyRect = CGRect(x: -s * 0.58, y: -s * 0.82, width: s * 1.16, height: s * 0.48)
        r.fill(Path(ellipseIn: bodyRect), with: .radialGradient(
            Gradient(colors: [furLight, fur, furDark]),
            center: CGPoint(x: -s * 0.10, y: -s * 0.72), startRadius: s * 0.06, endRadius: s * 0.66
        ))
        // Creamy chest ruff & fluffy tail
        r.fill(Path(ellipseIn: CGRect(x: s * 0.26, y: -s * 0.72, width: s * 0.30, height: s * 0.34)), with: .color(furLight.opacity(0.75)))
        r.fill(Path(ellipseIn: CGRect(x: -s * 0.66, y: -s * 0.72, width: s * 0.18, height: s * 0.14)), with: .color(Color(red: 0.94, green: 0.90, blue: 0.84)))

        // Near articulated legs
        drawJointedLeg(ctx: r, hip: CGPoint(x: -s * 0.32, y: -s * 0.46), upperLen: s * 0.25, lowerLen: s * 0.23, phaseAngle: gait, strideAmp: 0.48, isFront: false, isIdle: idle, thickness: max(2.4, s * 0.094), topColor: fur, pawColor: hoof)
        drawJointedLeg(ctx: r, hip: CGPoint(x:  s * 0.26, y: -s * 0.46), upperLen: s * 0.25, lowerLen: s * 0.23, phaseAngle: gait + .pi, strideAmp: 0.46, isFront: true, isIdle: idle, thickness: max(2.4, s * 0.090), topColor: fur, pawColor: hoof)

        // Neck, red velvet collar & golden jingle bell
        var neck = Path()
        neck.move(to: CGPoint(x: s * 0.28, y: -s * 0.66))
        neck.addLine(to: CGPoint(x: s * 0.48, y: -s * 1.08))
        neck.addLine(to: CGPoint(x: s * 0.66, y: -s * 0.96))
        neck.addLine(to: CGPoint(x: s * 0.48, y: -s * 0.48))
        neck.closeSubpath()
        r.fill(neck, with: .linearGradient(Gradient(colors: [furLight, fur, furDark]), startPoint: CGPoint(x: s * 0.36, y: -s * 1.06), endPoint: CGPoint(x: s * 0.56, y: -s * 0.50)))
        r.stroke(Path { p in
            p.move(to: CGPoint(x: s * 0.34, y: -s * 0.72))
            p.addLine(to: CGPoint(x: s * 0.55, y: -s * 0.52))
        }, with: .color(Color(red: 0.90, green: 0.14, blue: 0.16)), style: StrokeStyle(lineWidth: max(2.4, s * 0.072), lineCap: .round))
        let bellSwing = CGFloat(idle ? 0.0 : sin(gait) * s * 0.03)
        r.fill(Path(ellipseIn: CGRect(x: s * 0.52 + bellSwing, y: -s * 0.54, width: s * 0.085, height: s * 0.085)),
               with: .radialGradient(Gradient(colors: [Color(red: 1, green: 0.95, blue: 0.62), Color(red: 0.86, green: 0.62, blue: 0.16)]), center: CGPoint(x: s * 0.55 + bellSwing, y: -s * 0.52), startRadius: 1, endRadius: s * 0.05))

        // Branching ivory antlers
        var ant = Path()
        ant.move(to: CGPoint(x: s * 0.48, y: -s * 1.12))
        ant.addQuadCurve(to: CGPoint(x: s * 0.28, y: -s * 1.50), control: CGPoint(x: s * 0.36, y: -s * 1.30))
        ant.move(to: CGPoint(x: s * 0.38, y: -s * 1.30))
        ant.addLine(to: CGPoint(x: s * 0.50, y: -s * 1.44))
        ant.move(to: CGPoint(x: s * 0.54, y: -s * 1.10))
        ant.addQuadCurve(to: CGPoint(x: s * 0.70, y: -s * 1.48), control: CGPoint(x: s * 0.64, y: -s * 1.30))
        ant.move(to: CGPoint(x: s * 0.62, y: -s * 1.28))
        ant.addLine(to: CGPoint(x: s * 0.75, y: -s * 1.34))
        r.stroke(ant, with: .color(Color(red: 0.88, green: 0.80, blue: 0.68)), style: StrokeStyle(lineWidth: max(1.6, s * 0.040), lineCap: .round))

        // Expressive sculpted head & softly glowing Rudolph nose
        r.fill(Path(ellipseIn: CGRect(x: s * 0.42, y: -s * 1.17, width: s * 0.42, height: s * 0.25)),
               with: .radialGradient(Gradient(colors: [furLight, fur, furDark]), center: CGPoint(x: s * 0.56, y: -s * 1.09), startRadius: 2, endRadius: s * 0.26))
        r.fill(Path(ellipseIn: CGRect(x: s * 0.60, y: -s * 1.10, width: s * 0.056, height: s * 0.056)), with: .color(.black))
        r.fill(Path(ellipseIn: CGRect(x: s * 0.618, y: -s * 1.094, width: s * 0.020, height: s * 0.020)), with: .color(.white))
        let nPulse = 0.78 + 0.22 * sin(t * 3.4)
        let nr = s * 0.16 * CGFloat(nPulse)
        r.fill(Path(ellipseIn: CGRect(x: s * 0.81 - nr, y: -s * 1.04 - nr, width: nr * 2, height: nr * 2)),
               with: .radialGradient(Gradient(colors: [Color(red: 1.0, green: 0.28, blue: 0.24).opacity(isNight ? 0.62 : 0.25), Color.clear]),
                                     center: CGPoint(x: s * 0.81, y: -s * 1.04), startRadius: 1, endRadius: nr))
        r.fill(Path(ellipseIn: CGRect(x: s * 0.76, y: -s * 1.09, width: s * 0.095, height: s * 0.095)),
               with: .radialGradient(Gradient(colors: [Color(red: 1.0, green: 0.68, blue: 0.60), Color(red: 0.94, green: 0.14, blue: 0.16)]),
                                     center: CGPoint(x: s * 0.79, y: -s * 1.06), startRadius: 1, endRadius: s * 0.06))
    }

    static func drawFox(ctx: GraphicsContext, x: CGFloat, y: CGFloat, s: CGFloat, facingRight: Bool, phase: Double, crouch: Double, isNight: Bool, pitch: Double = 0.0, jawOpen: Double = 0.0, turnScaleX: CGFloat? = nil) {
        var f = ctx
        f.translateBy(x: x, y: y)
        let rawSX: CGFloat = turnScaleX ?? (facingRight ? 1.0 : -1.0)
        let safeSX: CGFloat = abs(rawSX) < 0.06 ? (rawSX >= 0 ? 0.06 : -0.06) : rawSX
        f.scaleBy(x: safeSX, y: 1)

        let furBright = Color(red: 0.98, green: 0.50, blue: 0.22)
        let orange = Color(red: 0.88, green: 0.36, blue: 0.14)
        let darkOrange = Color(red: 0.54, green: 0.19, blue: 0.08)
        let pawBrown = Color(red: 0.36, green: 0.17, blue: 0.10)
        let pawDark = Color(red: 0.28, green: 0.13, blue: 0.08)
        let earDark = Color(red: 0.26, green: 0.13, blue: 0.10)
        let cream = Color(red: 0.97, green: 0.94, blue: 0.88)

        let idle = phase <= 0.01
        let gait = phase * 7.5
        let gaitBob = idle ? 0.0 : -CGFloat(abs(sin(gait))) * s * 0.025
        let crouchDrop = CGFloat(crouch * 0.10) * s + gaitBob

        // Deep flat ambient contact shadow on snow
        drawContactShadow(ctx: f, cx: 0, cy: 0, rx: s * 0.72, ry: s * 0.09, isNight: isNight, strength: 0.96)

        if abs(pitch) > 0.001 {
            f.translateBy(x: 0, y: -s * 0.18)
            f.rotate(by: .radians(pitch))
            f.translateBy(x: 0, y: s * 0.18)
        }

        // Far jointed legs (soft warm chestnut paws, no harsh black blotches!)
        let upperL = max(s * 0.10, s * 0.20 - crouchDrop * 0.4)
        let lowerL = max(s * 0.10, s * 0.18 - crouchDrop * 0.4)
        drawJointedLeg(ctx: f, hip: CGPoint(x: -s * 0.28, y: -s * 0.34 + crouchDrop), upperLen: upperL, lowerLen: lowerL, phaseAngle: gait + .pi, strideAmp: 0.42, isFront: false, isIdle: idle, thickness: max(2.2, s * 0.102), topColor: darkOrange, pawColor: pawDark)
        drawJointedLeg(ctx: f, hip: CGPoint(x:  s * 0.24, y: -s * 0.34 + crouchDrop), upperLen: upperL, lowerLen: lowerL, phaseAngle: gait, strideAmp: 0.40, isFront: true, isIdle: idle, thickness: max(2.2, s * 0.098), topColor: darkOrange, pawColor: pawDark)

        // Lush billowing wavy fox tail with glowing moonlit white tip
        let tailWave = CGFloat(sin(phase * 3.8) * s * 0.09)
        var tail = Path()
        tail.move(to: CGPoint(x: -s * 0.38, y: -s * 0.34 + crouchDrop))
        tail.addCurve(to: CGPoint(x: -s * 1.12, y: -s * 0.30 + tailWave + crouchDrop),
                      control1: CGPoint(x: -s * 0.66, y: -s * 0.56 + crouchDrop),
                      control2: CGPoint(x: -s * 0.90, y: -s * 0.14 + tailWave * 0.6 + crouchDrop))
        f.stroke(tail, with: .linearGradient(Gradient(colors: [orange, furBright, darkOrange]), startPoint: CGPoint(x: -s * 0.38, y: -s * 0.46), endPoint: CGPoint(x: -s * 1.05, y: -s * 0.24)),
                 style: StrokeStyle(lineWidth: max(6.8, s * 0.25), lineCap: .round))
        f.fill(Path(ellipseIn: CGRect(x: -s * 1.20, y: -s * 0.40 + tailWave + crouchDrop, width: s * 0.28, height: s * 0.20)),
               with: .radialGradient(Gradient(colors: [.white, cream]), center: CGPoint(x: -s * 1.08, y: -s * 0.33 + tailWave + crouchDrop), startRadius: 1, endRadius: s * 0.16))

        // Volumetric torso with moonlit back rim & warm snowy chest ruff
        f.fill(Path(ellipseIn: CGRect(x: -s * 0.50, y: -s * 0.57 + crouchDrop, width: s * 0.96, height: s * 0.36)),
               with: .radialGradient(Gradient(colors: [furBright, orange, darkOrange]),
                                     center: CGPoint(x: -s * 0.08, y: -s * 0.48 + crouchDrop), startRadius: s * 0.04, endRadius: s * 0.58))
        // Fluffy chest ruff
        f.fill(Path(ellipseIn: CGRect(x: s * 0.10, y: -s * 0.48 + crouchDrop, width: s * 0.38, height: s * 0.25)),
               with: .radialGradient(Gradient(colors: [.white, cream, orange.opacity(0.2)]), center: CGPoint(x: s * 0.32, y: -s * 0.38 + crouchDrop), startRadius: 2, endRadius: s * 0.22))

        // Near jointed legs
        drawJointedLeg(ctx: f, hip: CGPoint(x: -s * 0.22, y: -s * 0.32 + crouchDrop), upperLen: upperL, lowerLen: lowerL, phaseAngle: gait, strideAmp: 0.42, isFront: false, isIdle: idle, thickness: max(2.4, s * 0.108), topColor: orange, pawColor: pawBrown)
        drawJointedLeg(ctx: f, hip: CGPoint(x:  s * 0.18, y: -s * 0.32 + crouchDrop), upperLen: upperL, lowerLen: lowerL, phaseAngle: gait + .pi, strideAmp: 0.40, isFront: true, isIdle: idle, thickness: max(2.4, s * 0.104), topColor: orange, pawColor: pawBrown)

        // Sculpted fox head, warm inner ear tuft, bright amber eye with catchlight
        let hy = -s * 0.50 + crouchDrop
        var farEar = Path()
        farEar.move(to: CGPoint(x: s * 0.34, y: hy - s * 0.08))
        farEar.addLine(to: CGPoint(x: s * 0.40, y: hy - s * 0.35))
        farEar.addLine(to: CGPoint(x: s * 0.50, y: hy - s * 0.10))
        farEar.closeSubpath()
        f.fill(farEar, with: .color(darkOrange))

        var nearEar = Path()
        nearEar.move(to: CGPoint(x: s * 0.24, y: hy - s * 0.05))
        nearEar.addLine(to: CGPoint(x: s * 0.30, y: hy - s * 0.37))
        nearEar.addLine(to: CGPoint(x: s * 0.45, y: hy - s * 0.09))
        nearEar.closeSubpath()
        f.fill(nearEar, with: .linearGradient(Gradient(colors: [earDark, orange]), startPoint: CGPoint(x: s * 0.30, y: hy - s * 0.37), endPoint: CGPoint(x: s * 0.34, y: hy - s * 0.06)))
        f.fill(Path { p in
            p.move(to: CGPoint(x: s * 0.29, y: hy - s * 0.09))
            p.addLine(to: CGPoint(x: s * 0.32, y: hy - s * 0.26))
            p.addLine(to: CGPoint(x: s * 0.40, y: hy - s * 0.10))
            p.closeSubpath()
        }, with: .color(cream.opacity(0.85)))

        var head = Path()
        head.move(to: CGPoint(x: s * 0.20, y: hy + s * 0.08))
        head.addQuadCurve(to: CGPoint(x: s * 0.44, y: hy - s * 0.16), control: CGPoint(x: s * 0.26, y: hy - s * 0.18))
        head.addQuadCurve(to: CGPoint(x: s * 0.74, y: hy + s * 0.02), control: CGPoint(x: s * 0.62, y: hy - s * 0.07))
        head.addQuadCurve(to: CGPoint(x: s * 0.20, y: hy + s * 0.08), control: CGPoint(x: s * 0.50, y: hy + s * 0.19))
        head.closeSubpath()
        f.fill(head, with: .radialGradient(Gradient(colors: [furBright, orange, darkOrange]), center: CGPoint(x: s * 0.40, y: hy - s * 0.06), startRadius: 2, endRadius: s * 0.36))
        // White fluffy fox cheek blaze
        f.fill(Path { p in
            p.move(to: CGPoint(x: s * 0.24, y: hy + s * 0.08))
            p.addQuadCurve(to: CGPoint(x: s * 0.66, y: hy + s * 0.04), control: CGPoint(x: s * 0.48, y: hy + s * 0.16))
            p.addQuadCurve(to: CGPoint(x: s * 0.24, y: hy + s * 0.08), control: CGPoint(x: s * 0.46, y: hy + s * 0.02))
            p.closeSubpath()
        }, with: .color(cream.opacity(0.90)))
        f.fill(Path(ellipseIn: CGRect(x: s * 0.43, y: hy - s * 0.06, width: s * 0.065, height: s * 0.056)), with: .color(Color(red: 1.00, green: 0.80, blue: 0.22)))
        f.fill(Path(ellipseIn: CGRect(x: s * 0.452, y: hy - s * 0.052, width: s * 0.030, height: s * 0.042)), with: .color(.black))
        f.fill(Path(ellipseIn: CGRect(x: s * 0.462, y: hy - s * 0.052, width: s * 0.016, height: s * 0.016)), with: .color(.white))
        f.fill(Path(ellipseIn: CGRect(x: s * 0.68, y: hy - s * 0.025, width: s * 0.072, height: s * 0.062)), with: .color(earDark))
    }

    static func drawWolf(ctx: GraphicsContext, x: CGFloat, y: CGFloat, s: CGFloat, facingRight: Bool, phase: Double, isNight: Bool, pitch: Double = 0.0, jawOpen: Double = 0.0, turnScaleX: CGFloat? = nil) {
        var w = ctx
        w.translateBy(x: x, y: y)
        let rawSX: CGFloat = turnScaleX ?? (facingRight ? 1.0 : -1.0)
        let safeSX: CGFloat = abs(rawSX) < 0.06 ? (rawSX >= 0 ? 0.06 : -0.06) : rawSX
        w.scaleBy(x: safeSX, y: 1)

        let silverHi = Color(red: 0.84, green: 0.87, blue: 0.91)
        let coat = Color(red: 0.48, green: 0.52, blue: 0.58)
        let midDark = Color(red: 0.28, green: 0.31, blue: 0.37)
        let deep = Color(red: 0.16, green: 0.19, blue: 0.24)
        let idle = phase <= 0.01
        let gait = phase * 8.5
        let wolfBob = idle ? 0.0 : -CGFloat(abs(sin(gait))) * s * 0.026

        drawContactShadow(ctx: w, cx: 0, cy: 0, rx: s * 0.80, ry: s * 0.10, isNight: isNight, strength: 1.0)

        if abs(pitch) > 0.001 {
            w.translateBy(x: s * 0.04, y: -s * 0.22)
            w.rotate(by: .radians(pitch))
            w.translateBy(x: -s * 0.04, y: s * 0.22)
        }
        w.translateBy(x: 0, y: wolfBob)

        // Far jointed legs
        drawJointedLeg(ctx: w, hip: CGPoint(x: -s * 0.34, y: -s * 0.42), upperLen: s * 0.22, lowerLen: s * 0.21, phaseAngle: gait + .pi, strideAmp: 0.46, isFront: false, isIdle: idle, thickness: max(2.8, s * 0.122), topColor: deep, pawColor: midDark)
        drawJointedLeg(ctx: w, hip: CGPoint(x:  s * 0.30, y: -s * 0.42), upperLen: s * 0.22, lowerLen: s * 0.21, phaseAngle: gait, strideAmp: 0.44, isFront: true, isIdle: idle, thickness: max(2.8, s * 0.118), topColor: deep, pawColor: midDark)

        // Thick flowing bushy wolf tail
        let tailWave = CGFloat(sin(phase * 3.6) * s * 0.05)
        var tail = Path()
        tail.move(to: CGPoint(x: -s * 0.48, y: -s * 0.52))
        tail.addQuadCurve(to: CGPoint(x: -s * 1.02, y: -s * 0.22 + tailWave), control: CGPoint(x: -s * 0.82, y: -s * 0.48))
        w.stroke(tail, with: .linearGradient(Gradient(colors: [deep, coat, silverHi]), startPoint: CGPoint(x: -s * 0.48, y: -s * 0.54), endPoint: CGPoint(x: -s * 1.02, y: -s * 0.20)),
                 style: StrokeStyle(lineWidth: max(6.0, s * 0.21), lineCap: .round))

        // Muscular wolf body with moonlit ridge highlight & pale belly
        w.fill(Path(ellipseIn: CGRect(x: -s * 0.58, y: -s * 0.78, width: s * 1.12, height: s * 0.46)),
               with: .linearGradient(Gradient(colors: [deep, coat, silverHi]),
                                     startPoint: CGPoint(x: 0, y: -s * 0.78), endPoint: CGPoint(x: 0, y: -s * 0.30)))

        // Thick sculpted wolf neck mane/ruff
        w.fill(Path(ellipseIn: CGRect(x: s * 0.16, y: -s * 0.82, width: s * 0.42, height: s * 0.44)),
               with: .radialGradient(Gradient(colors: [silverHi, coat, midDark]), center: CGPoint(x: s * 0.42, y: -s * 0.58), startRadius: 2, endRadius: s * 0.28))

        // Near jointed legs
        drawJointedLeg(ctx: w, hip: CGPoint(x: -s * 0.26, y: -s * 0.40), upperLen: s * 0.21, lowerLen: s * 0.20, phaseAngle: gait, strideAmp: 0.46, isFront: false, isIdle: idle, thickness: max(3.0, s * 0.130), topColor: coat, pawColor: silverHi.opacity(0.92))
        drawJointedLeg(ctx: w, hip: CGPoint(x:  s * 0.22, y: -s * 0.40), upperLen: s * 0.21, lowerLen: s * 0.20, phaseAngle: gait + .pi, strideAmp: 0.44, isFront: true, isIdle: idle, thickness: max(3.0, s * 0.126), topColor: coat, pawColor: silverHi.opacity(0.92))

        // Sculpted noble wolf head with sharp ears & glowing amber eye
        let hy = -s * 0.68
        var ear = Path()
        ear.move(to: CGPoint(x: s * 0.30, y: hy - s * 0.10))
        ear.addLine(to: CGPoint(x: s * 0.36, y: hy - s * 0.38))
        ear.addLine(to: CGPoint(x: s * 0.51, y: hy - s * 0.12))
        ear.closeSubpath()
        w.fill(ear, with: .color(deep))
        w.fill(Path { p in
            p.move(to: CGPoint(x: s * 0.34, y: hy - s * 0.12))
            p.addLine(to: CGPoint(x: s * 0.37, y: hy - s * 0.29))
            p.addLine(to: CGPoint(x: s * 0.46, y: hy - s * 0.13))
            p.closeSubpath()
        }, with: .color(silverHi.opacity(0.65)))

        var head = Path()
        head.move(to: CGPoint(x: s * 0.22, y: hy + s * 0.11))
        head.addQuadCurve(to: CGPoint(x: s * 0.48, y: hy - s * 0.19), control: CGPoint(x: s * 0.30, y: hy - s * 0.19))
        head.addLine(to: CGPoint(x: s * 0.82, y: hy - s * 0.02))
        head.addLine(to: CGPoint(x: s * 0.77, y: hy + s * 0.12))
        head.addQuadCurve(to: CGPoint(x: s * 0.22, y: hy + s * 0.11), control: CGPoint(x: s * 0.50, y: hy + s * 0.23))
        head.closeSubpath()
        w.fill(head, with: .linearGradient(Gradient(colors: [coat, silverHi]), startPoint: CGPoint(x: s * 0.3, y: hy - s * 0.18), endPoint: CGPoint(x: s * 0.72, y: hy + s * 0.14)))
        w.fill(Path(ellipseIn: CGRect(x: s * 0.48, y: hy - s * 0.065, width: s * 0.070, height: s * 0.056)), with: .color(Color(red: 0.99, green: 0.84, blue: 0.24)))
        w.fill(Path(ellipseIn: CGRect(x: s * 0.505, y: hy - s * 0.058, width: s * 0.028, height: s * 0.042)), with: .color(.black))
        w.fill(Path(ellipseIn: CGRect(x: s * 0.515, y: hy - s * 0.058, width: s * 0.016, height: s * 0.016)), with: .color(.white))
        w.fill(Path(ellipseIn: CGRect(x: s * 0.75, y: hy - s * 0.04, width: s * 0.078, height: s * 0.068)), with: .color(deep))
    }

    static func drawBoar(ctx: GraphicsContext, x: CGFloat, y: CGFloat, s: CGFloat, facingRight: Bool, phase: Double, isNight: Bool, pitch: Double = 0.0, jawOpen: Double = 0.0, turnScaleX: CGFloat? = nil) {
        var b = ctx
        b.translateBy(x: x, y: y)
        let rawSX: CGFloat = turnScaleX ?? (facingRight ? 1.0 : -1.0)
        let safeSX: CGFloat = abs(rawSX) < 0.06 ? (rawSX >= 0 ? 0.06 : -0.06) : rawSX
        b.scaleBy(x: safeSX, y: 1)

        let ridge = Color(red: 0.44, green: 0.32, blue: 0.24)
        let fur = Color(red: 0.29, green: 0.21, blue: 0.17)
        let dark = Color(red: 0.15, green: 0.11, blue: 0.09)
        let hoof = Color(red: 0.10, green: 0.08, blue: 0.07)
        let idle = phase <= 0.01
        let gait = phase * 10.0
        let boarBob = idle ? 0.0 : -CGFloat(abs(sin(gait))) * s * 0.024

        drawContactShadow(ctx: b, cx: 0, cy: 0, rx: s * 0.68, ry: s * 0.09, isNight: isNight, strength: 0.96)

        if abs(pitch) > 0.001 {
            b.translateBy(x: 0, y: -s * 0.18)
            b.rotate(by: .radians(pitch))
            b.translateBy(x: 0, y: s * 0.18)
        }
        b.translateBy(x: 0, y: boarBob)

        // Far jointed trotting legs
        drawJointedLeg(ctx: b, hip: CGPoint(x: -s * 0.34, y: -s * 0.30), upperLen: s * 0.16, lowerLen: s * 0.15, phaseAngle: gait + .pi, strideAmp: 0.36, isFront: false, isIdle: idle, thickness: max(2.8, s * 0.125), topColor: dark, pawColor: hoof)
        drawJointedLeg(ctx: b, hip: CGPoint(x:  s * 0.26, y: -s * 0.30), upperLen: s * 0.16, lowerLen: s * 0.15, phaseAngle: gait, strideAmp: 0.34, isFront: true, isIdle: idle, thickness: max(2.8, s * 0.120), topColor: dark, pawColor: hoof)

        // Curly little tail with tuft
        b.stroke(Path { p in
            p.move(to: CGPoint(x: -s * 0.54, y: -s * 0.44))
            p.addQuadCurve(to: CGPoint(x: -s * 0.74, y: -s * 0.56 + CGFloat(sin(phase * 7.0) * s * 0.04)), control: CGPoint(x: -s * 0.72, y: -s * 0.34))
        }, with: .color(dark), style: StrokeStyle(lineWidth: max(2.0, s * 0.048), lineCap: .round))

        // Chunky sculpted body with bristled mane & moonlit rim highlight
        b.fill(Path(ellipseIn: CGRect(x: -s * 0.60, y: -s * 0.72, width: s * 1.18, height: s * 0.54)),
               with: .radialGradient(Gradient(colors: [ridge, fur, dark]),
                                     center: CGPoint(x: s * 0.04, y: -s * 0.58), startRadius: s * 0.05, endRadius: s * 0.68))

        // Near jointed trotting legs
        drawJointedLeg(ctx: b, hip: CGPoint(x: -s * 0.22, y: -s * 0.28), upperLen: s * 0.15, lowerLen: s * 0.14, phaseAngle: gait, strideAmp: 0.36, isFront: false, isIdle: idle, thickness: max(3.0, s * 0.132), topColor: fur, pawColor: hoof)
        drawJointedLeg(ctx: b, hip: CGPoint(x:  s * 0.16, y: -s * 0.28), upperLen: s * 0.15, lowerLen: s * 0.14, phaseAngle: gait + .pi, strideAmp: 0.34, isFront: true, isIdle: idle, thickness: max(3.0, s * 0.128), topColor: fur, pawColor: hoof)

        // Head, rounded ear, snout & glossy curved ivory tusks
        b.fill(Path(ellipseIn: CGRect(x: s * 0.32, y: -s * 0.66, width: s * 0.14, height: s * 0.14)), with: .color(dark))
        b.fill(Path(ellipseIn: CGRect(x: s * 0.26, y: -s * 0.58, width: s * 0.46, height: s * 0.36)),
               with: .radialGradient(Gradient(colors: [ridge, fur, dark]), center: CGPoint(x: s * 0.44, y: -s * 0.46), startRadius: 2, endRadius: s * 0.28))
        b.fill(Path(ellipseIn: CGRect(x: s * 0.64, y: -s * 0.43, width: s * 0.15, height: s * 0.15)),
               with: .radialGradient(Gradient(colors: [Color(red: 0.56, green: 0.36, blue: 0.32), Color(red: 0.34, green: 0.22, blue: 0.19)]), center: CGPoint(x: s * 0.70, y: -s * 0.38), startRadius: 1, endRadius: s * 0.10))
        var tusk = Path()
        tusk.move(to: CGPoint(x: s * 0.60, y: -s * 0.30))
        tusk.addQuadCurve(to: CGPoint(x: s * 0.80, y: -s * 0.46), control: CGPoint(x: s * 0.76, y: -s * 0.28))
        b.stroke(tusk, with: .linearGradient(Gradient(colors: [Color(red: 0.84, green: 0.78, blue: 0.64), .white]), startPoint: CGPoint(x: s * 0.60, y: -s * 0.30), endPoint: CGPoint(x: s * 0.80, y: -s * 0.46)),
                 style: StrokeStyle(lineWidth: max(2.2, s * 0.050), lineCap: .round))
        b.fill(Path(ellipseIn: CGRect(x: s * 0.46, y: -s * 0.45, width: s * 0.060, height: s * 0.054)), with: .color(.black))
        b.fill(Path(ellipseIn: CGRect(x: s * 0.478, y: -s * 0.444, width: s * 0.020, height: s * 0.020)), with: .color(.white))
    }

    static func drawBear(ctx: GraphicsContext, x: CGFloat, y: CGFloat, s: CGFloat, facingRight: Bool, phase: Double, isNight: Bool, pitch: Double = 0.0, jawOpen: Double = 0.0, turnScaleX: CGFloat? = nil) {
        var br = ctx
        br.translateBy(x: x, y: y)
        let rawSX: CGFloat = turnScaleX ?? (facingRight ? 1.0 : -1.0)
        let safeSX: CGFloat = abs(rawSX) < 0.06 ? (rawSX >= 0 ? 0.06 : -0.06) : rawSX
        br.scaleBy(x: safeSX, y: 1)

        let light = Color(red: 0.60, green: 0.39, blue: 0.22)
        let fur = Color(red: 0.39, green: 0.23, blue: 0.12)
        let deep = Color(red: 0.19, green: 0.11, blue: 0.06)
        let pawCol = Color(red: 0.16, green: 0.09, blue: 0.05)
        let idle = phase <= 0.01
        let gait = phase * 4.8
        let bearBob = idle ? 0.0 : -CGFloat(abs(sin(gait))) * s * 0.022

        drawContactShadow(ctx: br, cx: 0, cy: 0, rx: s * 0.96, ry: s * 0.12, isNight: isNight, strength: 1.08)

        if abs(pitch) > 0.001 {
            br.translateBy(x: s * 0.04, y: -s * 0.26)
            br.rotate(by: .radians(pitch))
            br.translateBy(x: -s * 0.04, y: s * 0.26)
        }
        br.translateBy(x: 0, y: bearBob)

        // Heavy articulated lumbering legs (far)
        drawJointedLeg(ctx: br, hip: CGPoint(x: -s * 0.44, y: -s * 0.48), upperLen: s * 0.24, lowerLen: s * 0.24, phaseAngle: gait + .pi, strideAmp: 0.30, isFront: false, isIdle: idle, thickness: max(5.0, s * 0.24), topColor: deep, pawColor: pawCol)
        drawJointedLeg(ctx: br, hip: CGPoint(x:  s * 0.34, y: -s * 0.48), upperLen: s * 0.24, lowerLen: s * 0.24, phaseAngle: gait, strideAmp: 0.28, isFront: true, isIdle: idle, thickness: max(5.0, s * 0.23), topColor: deep, pawColor: pawCol)

        // Huge hunched shoulders & rich warm layered fur torso
        var body = Path()
        body.move(to: CGPoint(x: -s * 0.74, y: -s * 0.42))
        body.addCurve(to: CGPoint(x: s * 0.12, y: -s * 1.08),
                      control1: CGPoint(x: -s * 0.70, y: -s * 0.98), control2: CGPoint(x: -s * 0.12, y: -s * 1.14))
        body.addCurve(to: CGPoint(x: s * 0.68, y: -s * 0.56),
                      control1: CGPoint(x: s * 0.44, y: -s * 1.06), control2: CGPoint(x: s * 0.70, y: -s * 0.85))
        body.addCurve(to: CGPoint(x: -s * 0.74, y: -s * 0.42),
                      control1: CGPoint(x: s * 0.54, y: -s * 0.20), control2: CGPoint(x: -s * 0.58, y: -s * 0.16))
        body.closeSubpath()
        br.fill(body, with: .radialGradient(
            Gradient(colors: [light, fur, deep]),
            center: CGPoint(x: s * 0.06, y: -s * 0.72), startRadius: s * 0.08, endRadius: s * 0.90
        ))

        // Heavy articulated lumbering legs (near)
        drawJointedLeg(ctx: br, hip: CGPoint(x: -s * 0.34, y: -s * 0.46), upperLen: s * 0.23, lowerLen: s * 0.23, phaseAngle: gait, strideAmp: 0.30, isFront: false, isIdle: idle, thickness: max(5.5, s * 0.255), topColor: fur, pawColor: deep)
        drawJointedLeg(ctx: br, hip: CGPoint(x:  s * 0.22, y: -s * 0.46), upperLen: s * 0.23, lowerLen: s * 0.23, phaseAngle: gait + .pi, strideAmp: 0.28, isFront: true, isIdle: idle, thickness: max(5.5, s * 0.245), topColor: fur, pawColor: deep)

        // Friendly bear ears, sculpted head & warm soft muzzle
        let hx = s * 0.66, hy = -s * 0.78
        br.fill(Path(ellipseIn: CGRect(x: hx - s * 0.16, y: hy - s * 0.30, width: s * 0.17, height: s * 0.17)), with: .color(deep))
        br.fill(Path(ellipseIn: CGRect(x: hx - s * 0.125, y: hy - s * 0.265, width: s * 0.10, height: s * 0.10)), with: .color(light.opacity(0.75)))
        br.fill(Path(ellipseIn: CGRect(x: hx - s * 0.23, y: hy - s * 0.23, width: s * 0.46, height: s * 0.38)),
                with: .radialGradient(Gradient(colors: [light, fur, deep]), center: CGPoint(x: hx - s * 0.04, y: hy - s * 0.10), startRadius: 2, endRadius: s * 0.30))
        br.fill(Path(ellipseIn: CGRect(x: hx + s * 0.11, y: hy - s * 0.07, width: s * 0.24, height: s * 0.20)),
                with: .radialGradient(Gradient(colors: [Color(red: 0.76, green: 0.56, blue: 0.36), Color(red: 0.54, green: 0.36, blue: 0.20)]), center: CGPoint(x: hx + s * 0.20, y: hy - s * 0.02), startRadius: 1, endRadius: s * 0.15))
        br.fill(Path(ellipseIn: CGRect(x: hx + s * 0.28, y: hy - s * 0.04, width: s * 0.095, height: s * 0.082)),
                with: .radialGradient(Gradient(colors: [Color(red: 0.28, green: 0.24, blue: 0.22), .black]), center: CGPoint(x: hx + s * 0.31, y: hy - s * 0.02), startRadius: 1, endRadius: s * 0.06))
        br.fill(Path(ellipseIn: CGRect(x: hx + s * 0.02, y: hy - s * 0.09, width: s * 0.060, height: s * 0.060)), with: .color(.black))
        br.fill(Path(ellipseIn: CGRect(x: hx + s * 0.038, y: hy - s * 0.082, width: s * 0.022, height: s * 0.022)), with: .color(.white))
    }

    static func drawHare(ctx: GraphicsContext, x: CGFloat, y: CGFloat, s: CGFloat, facingRight: Bool, isHopping: Bool, hopPhase: Double, isWife: Bool = false, isDaughter: Bool = false, straining: Bool = false, isNight: Bool = true, turnScaleX: CGFloat? = nil, lookUp: Double = 0.0, holdingKid: Bool = false) {
        var h = ctx
        h.translateBy(x: x, y: y)
        let rawSX: CGFloat = turnScaleX ?? (facingRight ? 1.0 : -1.0)
        let safeSX: CGFloat = abs(rawSX) < 0.06 ? (rawSX >= 0 ? 0.06 : -0.06) : rawSX
        h.scaleBy(x: safeSX, y: 1)

        let cycle = isHopping ? abs(hopPhase).truncatingRemainder(dividingBy: 1.0) : 0.0
        let leap = isHopping ? max(0.0, sin(cycle * .pi)) : 0.0

        let furDark = Color(red: 0.28, green: 0.29, blue: 0.35)
        let furTop = isWife ? Color(red: 0.65, green: 0.58, blue: 0.54) : Color(red: 0.54, green: 0.49, blue: 0.44)
        let furMid = isDaughter ? Color(red: 0.86, green: 0.83, blue: 0.80) : Color(red: 0.76, green: 0.72, blue: 0.68)
        let furLight = Color(red: 0.96, green: 0.97, blue: 0.99)
        let earInner = Color(red: 0.88, green: 0.68, blue: 0.68).opacity(0.60)
        let earTip = Color(red: 0.17, green: 0.15, blue: 0.16)

        drawContactShadow(ctx: h, cx: 0, cy: 0, rx: s * 0.58, ry: s * 0.085, isNight: isNight, strength: 0.92)

        if straining { h.rotate(by: .radians(0.08)) }

        let hindKick = isHopping ? CGFloat(leap * 0.18) * s : 0.0
        let foreLift = isHopping ? CGFloat(leap * 0.10) * s : 0.0

        func makeHindPath(shiftX: CGFloat, kick: CGFloat) -> Path {
            var p = Path()
            p.move(to: CGPoint(x: shiftX - s * 0.24, y: -s * 0.40))
            p.addQuadCurve(to: CGPoint(x: shiftX - s * 0.40 - kick, y: -s * 0.09), control: CGPoint(x: shiftX - s * 0.48, y: -s * 0.25))
            p.addQuadCurve(to: CGPoint(x: shiftX + s * 0.12 - kick * 0.45, y: 0), control: CGPoint(x: shiftX - s * 0.12 - kick, y: s * 0.045))
            p.addQuadCurve(to: CGPoint(x: shiftX + s * 0.05 - kick * 0.35, y: -s * 0.09), control: CGPoint(x: shiftX + s * 0.17 - kick * 0.45, y: -s * 0.045))
            p.addQuadCurve(to: CGPoint(x: shiftX - s * 0.10, y: -s * 0.14), control: CGPoint(x: shiftX - s * 0.02, y: -s * 0.10))
            p.addQuadCurve(to: CGPoint(x: shiftX - s * 0.04, y: -s * 0.34), control: CGPoint(x: shiftX - s * 0.02, y: -s * 0.24))
            p.closeSubpath()
            return p
        }

        func makeForePath(ox: CGFloat, oy: CGFloat, pushPose: Bool) -> Path {
            var p = Path()
            if pushPose {
                p.move(to: CGPoint(x: ox, y: oy - s * 0.05))
                p.addQuadCurve(to: CGPoint(x: ox + s * 0.23, y: oy - s * 0.01), control: CGPoint(x: ox + s * 0.12, y: oy - s * 0.05))
                p.addQuadCurve(to: CGPoint(x: ox + s * 0.23, y: oy + s * 0.09), control: CGPoint(x: ox + s * 0.30, y: oy + s * 0.04))
                p.addQuadCurve(to: CGPoint(x: ox - s * 0.02, y: oy + s * 0.07), control: CGPoint(x: ox + s * 0.10, y: oy + s * 0.09))
                p.closeSubpath()
            } else {
                let pawY = -foreLift
                let reachX = ox + s * (0.08 + CGFloat(leap * 0.06))
                p.move(to: CGPoint(x: ox + s * 0.02, y: oy))
                p.addQuadCurve(to: CGPoint(x: reachX + s * 0.05, y: pawY - s * 0.02), control: CGPoint(x: ox + s * 0.09, y: (oy + pawY) * 0.5))
                p.addQuadCurve(to: CGPoint(x: reachX - s * 0.06, y: pawY), control: CGPoint(x: reachX + s * 0.02, y: pawY + s * 0.04))
                p.addQuadCurve(to: CGPoint(x: ox - s * 0.06, y: oy + s * 0.03), control: CGPoint(x: ox - s * 0.04, y: (oy + pawY) * 0.5))
                p.closeSubpath()
            }
            return p
        }

        // Far legs softly tucked behind torso
        let farHind = makeHindPath(shiftX: straining ? s * 0.025 : s * 0.08, kick: hindKick * 0.72)
        h.fill(farHind, with: .color(furTop))
        h.stroke(farHind, with: .color(furDark.opacity(0.28)), lineWidth: max(0.7, s * 0.015))

        if straining {
            var peekFore = Path()
            peekFore.move(to: CGPoint(x: s * 0.16, y: -s * 0.36))
            peekFore.addQuadCurve(to: CGPoint(x: s * 0.34, y: -s * 0.33), control: CGPoint(x: s * 0.26, y: -s * 0.37))
            peekFore.addQuadCurve(to: CGPoint(x: s * 0.34, y: -s * 0.26), control: CGPoint(x: s * 0.39, y: -s * 0.295))
            peekFore.addLine(to: CGPoint(x: s * 0.16, y: -s * 0.27))
            peekFore.closeSubpath()
            h.fill(peekFore, with: .color(furTop.opacity(0.84)))
        } else {
            let farFore = makeForePath(ox: s * 0.24, oy: -s * 0.29, pushPose: false)
            h.fill(farFore, with: .color(furMid))
            h.stroke(farFore, with: .color(furDark.opacity(0.26)), lineWidth: max(0.7, s * 0.015))
        }

        // Fluffy cotton tail
        h.fill(Path(ellipseIn: CGRect(x: -s * 0.59, y: -s * 0.33, width: s * 0.22, height: s * 0.20)),
               with: .radialGradient(Gradient(colors: [.white, furMid]), center: CGPoint(x: -s * 0.49, y: -s * 0.25), startRadius: 1, endRadius: s * 0.12))

        // Rounded volumetric torso with moonlit back rim
        let torsoRect = CGRect(x: -s * 0.46, y: -s * 0.54, width: s * 0.80, height: s * 0.46)
        h.fill(Path(ellipseIn: torsoRect),
               with: .radialGradient(Gradient(colors: [furLight, furMid, furTop, furDark]), center: CGPoint(x: 0, y: -s * 0.32), startRadius: s * 0.04, endRadius: s * 0.52))

        // Solid near hind & fore paws
        let nearHind = makeHindPath(shiftX: 0.0, kick: hindKick)
        h.fill(nearHind, with: .linearGradient(Gradient(colors: [furLight, furMid, furTop]), startPoint: CGPoint(x: -s * 0.30, y: -s * 0.36), endPoint: CGPoint(x: s * 0.10, y: 0)))
        h.stroke(nearHind, with: .color(furDark.opacity(0.26)), lineWidth: max(0.8, s * 0.018))

        let nearFore = makeForePath(ox: s * 0.18, oy: -s * 0.27, pushPose: straining)
        h.fill(nearFore, with: .linearGradient(Gradient(colors: [furLight, furMid]), startPoint: CGPoint(x: s * 0.38, y: -s * 0.26), endPoint: CGPoint(x: s * 0.16, y: -s * 0.22)))
        h.stroke(nearFore, with: .color(furDark.opacity(0.28)), lineWidth: max(0.8, s * 0.018))

        // Fluttering knitted rose scarf for Mom (wife)
        if isWife {
            let sWave = CGFloat(sin(cycle * .pi * 2.0) * s * 0.05)
            h.stroke(Path { p in
                p.move(to: CGPoint(x: s * 0.12, y: -s * 0.41))
                p.addQuadCurve(to: CGPoint(x: -s * 0.22, y: -s * 0.34 + sWave), control: CGPoint(x: -s * 0.06, y: -s * 0.44 + sWave))
            }, with: .color(Color(red: 0.94, green: 0.34, blue: 0.54)), style: StrokeStyle(lineWidth: max(2.2, s * 0.070), lineCap: .round))
            h.fill(Path(roundedRect: CGRect(x: s * 0.10, y: -s * 0.44, width: s * 0.26, height: s * 0.090), cornerRadius: 3.5),
                   with: .color(Color(red: 0.94, green: 0.36, blue: 0.56)))
        }

        // Expressive head, soft peach inner ears, whiskers & glistening eye
        // Daughter hare cradled safely in Mom's paws while fleeing!
        if holdingKid {
            var kid = h
            kid.translateBy(x: s * 0.36, y: -s * 0.25)
            kid.rotate(by: .radians(-0.22))
            let ks = s * 0.56
            // Little bunny body tucked against Mom
            kid.fill(Path(ellipseIn: CGRect(x: -ks * 0.42, y: -ks * 0.30, width: ks * 0.78, height: ks * 0.44)),
                     with: .radialGradient(Gradient(colors: [furLight, Color(red: 0.86, green: 0.83, blue: 0.80), furTop]), center: .zero, startRadius: 1, endRadius: ks * 0.5))
            // Little head & pink bow
            kid.fill(Path(ellipseIn: CGRect(x: ks * 0.04, y: -ks * 0.42, width: ks * 0.44, height: ks * 0.32)),
                     with: .radialGradient(Gradient(colors: [furLight, Color(red: 0.86, green: 0.83, blue: 0.80)]), center: CGPoint(x: ks * 0.24, y: -ks * 0.28), startRadius: 1, endRadius: ks * 0.28))
            // Tiny ears
            for (ex, ea) in [(ks * 0.14, -0.52), (ks * 0.06, -0.78)] {
                var ke = kid
                ke.translateBy(x: ex, y: -ks * 0.38)
                ke.rotate(by: .radians(ea))
                ke.fill(Path(ellipseIn: CGRect(x: -ks * 0.06, y: -ks * 0.36, width: ks * 0.12, height: ks * 0.38)), with: .color(furMid))
            }
            kid.fill(Path(ellipseIn: CGRect(x: ks * 0.10, y: -ks * 0.46, width: ks * 0.16, height: ks * 0.11)), with: .color(Color(red: 0.96, green: 0.44, blue: 0.64)))
            kid.fill(Path(ellipseIn: CGRect(x: ks * 0.26, y: -ks * 0.30, width: ks * 0.065, height: ks * 0.060)), with: .color(.black))
            kid.fill(Path(ellipseIn: CGRect(x: ks * 0.28, y: -ks * 0.295, width: ks * 0.022, height: ks * 0.022)), with: .color(.white))
            // Mom's front paw cradling her safely
            var cradlePaw = Path()
            cradlePaw.move(to: CGPoint(x: s * 0.12, y: -s * 0.28))
            cradlePaw.addQuadCurve(to: CGPoint(x: s * 0.46, y: -s * 0.22), control: CGPoint(x: s * 0.28, y: -s * 0.18))
            h.stroke(cradlePaw, with: .color(furMid), style: StrokeStyle(lineWidth: max(2.2, s * 0.095), lineCap: .round))
        }

        var head = h
        head.translateBy(x: s * 0.30, y: -s * 0.48)
        if lookUp > 0.01 {
            head.rotate(by: .radians(-0.78 * lookUp))
        }
        for (bx, ang) in [(-s * 0.06, -0.44), (-s * 0.12, -0.68)] {
            var e = head
            e.translateBy(x: bx, y: -s * 0.08)
            e.rotate(by: .radians(ang))
            var ep = Path()
            ep.move(to: CGPoint(x: -s * 0.050, y: 0))
            ep.addCurve(to: CGPoint(x: 0, y: -s * 0.45), control1: CGPoint(x: -s * 0.078, y: -s * 0.20), control2: CGPoint(x: -s * 0.032, y: -s * 0.41))
            ep.addCurve(to: CGPoint(x: s * 0.050, y: 0), control1: CGPoint(x: s * 0.032, y: -s * 0.41), control2: CGPoint(x: s * 0.078, y: -s * 0.20))
            ep.closeSubpath()
            e.fill(ep, with: .linearGradient(Gradient(colors: [earTip, furTop, furMid]), startPoint: CGPoint(x: 0, y: -s * 0.45), endPoint: CGPoint(x: 0, y: 0)))
            e.fill(Path(ellipseIn: CGRect(x: -s * 0.022, y: -s * 0.28, width: s * 0.044, height: s * 0.22)), with: .color(earInner))
        }
        if isDaughter {
            head.fill(Path(ellipseIn: CGRect(x: -s * 0.10, y: -s * 0.16, width: s * 0.145, height: s * 0.095)),
                      with: .color(Color(red: 0.96, green: 0.44, blue: 0.64)))
        }
        head.fill(Path(ellipseIn: CGRect(x: -s * 0.16, y: -s * 0.14, width: s * 0.40, height: s * 0.26)),
                  with: .radialGradient(Gradient(colors: [furLight, furMid, furTop]), center: CGPoint(x: s * 0.06, y: -s * 0.02), startRadius: s * 0.02, endRadius: s * 0.26))
        head.fill(Path(ellipseIn: CGRect(x: s * 0.06, y: -s * 0.055, width: s * 0.058, height: s * 0.052)), with: .color(.black))
        head.fill(Path(ellipseIn: CGRect(x: s * 0.078, y: -s * 0.048, width: s * 0.020, height: s * 0.020)), with: .color(.white))
        head.fill(Path(ellipseIn: CGRect(x: s * 0.21, y: -s * 0.01, width: s * 0.040, height: s * 0.032)), with: .color(Color(red: 0.30, green: 0.18, blue: 0.18)))
    }

    static func drawOwl(ctx: GraphicsContext, x: CGFloat, y: CGFloat, s: CGFloat, flying: Bool, flapPhase: Double, lookDir: Double, blinking: Bool, facingRight: Bool = true, isDistant: Bool = false) {
        var o = ctx
        o.translateBy(x: x, y: y)
        let brownHi = isDistant ? Color(red: 0.38, green: 0.28, blue: 0.22) : Color(red: 0.56, green: 0.40, blue: 0.27)
        let brown = isDistant ? Color(red: 0.30, green: 0.22, blue: 0.17) : Color(red: 0.42, green: 0.28, blue: 0.19)
        let dark = isDistant ? Color(red: 0.15, green: 0.11, blue: 0.09) : Color(red: 0.22, green: 0.14, blue: 0.09)
        let cream = isDistant ? Color(red: 0.72, green: 0.68, blue: 0.60) : Color(red: 0.92, green: 0.87, blue: 0.78)

        if flying {
            if !facingRight { o.scaleBy(x: -1.0, y: 1.0) }
            o.rotate(by: .radians(0.10))
            let flap = CGFloat(sin(flapPhase * 11.0)) * s * 0.56

            // Back wing strictly synchronized with near wing (+flap)
            var backWing = Path()
            backWing.move(to: CGPoint(x: s * 0.04, y: -s * 0.08))
            backWing.addQuadCurve(to: CGPoint(x: -s * 0.62, y: -s * 0.26 + flap * 0.92), control: CGPoint(x: -s * 0.14, y: -s * 0.62 + flap * 0.72))
            backWing.addQuadCurve(to: CGPoint(x: -s * 0.16, y: s * 0.08), control: CGPoint(x: -s * 0.38, y: s * 0.12 + flap * 0.44))
            backWing.closeSubpath()
            o.fill(backWing, with: .linearGradient(Gradient(colors: [brown, dark]), startPoint: CGPoint(x: 0, y: -s * 0.3), endPoint: CGPoint(x: -s * 0.5, y: s * 0.1)))

            // Fanned layered tail feathers
            var tail = Path()
            tail.move(to: CGPoint(x: -s * 0.34, y: -s * 0.04))
            tail.addLine(to: CGPoint(x: -s * 0.76, y: -s * 0.11))
            tail.addLine(to: CGPoint(x: -s * 0.72, y: s * 0.11))
            tail.addLine(to: CGPoint(x: -s * 0.32, y: s * 0.08))
            tail.closeSubpath()
            o.fill(tail, with: .color(dark))

            // Streamlined volumetric torso
            o.fill(Path(ellipseIn: CGRect(x: -s * 0.42, y: -s * 0.20, width: s * 0.78, height: s * 0.38)),
                   with: .radialGradient(Gradient(colors: [brownHi, brown, dark]), center: CGPoint(x: 0, y: -s * 0.08), startRadius: 2, endRadius: s * 0.48))
            o.fill(Path(ellipseIn: CGRect(x: -s * 0.24, y: s * 0.0, width: s * 0.44, height: s * 0.16)),
                   with: .color(cream.opacity(0.68)))

            // Profile head gazing strictly ahead with tiny hooked beak
            let hx = s * 0.30, hy = -s * 0.10
            var tuft = Path()
            tuft.move(to: CGPoint(x: hx - s * 0.04, y: hy - s * 0.12))
            tuft.addLine(to: CGPoint(x: hx - s * 0.28, y: hy - s * 0.26))
            tuft.addLine(to: CGPoint(x: hx - s * 0.16, y: hy - s * 0.04))
            tuft.closeSubpath()
            o.fill(tuft, with: .color(dark))

            o.fill(Path(ellipseIn: CGRect(x: hx - s * 0.20, y: hy - s * 0.18, width: s * 0.40, height: s * 0.34)),
                   with: .radialGradient(Gradient(colors: [brownHi, brown, dark]), center: CGPoint(x: hx - s * 0.04, y: hy - s * 0.06), startRadius: 1, endRadius: s * 0.24))
            o.fill(Path { p in
                p.move(to: CGPoint(x: hx + s * 0.16, y: hy - s * 0.02))
                p.addQuadCurve(to: CGPoint(x: hx + s * 0.22, y: hy + s * 0.05), control: CGPoint(x: hx + s * 0.23, y: hy - s * 0.01))
                p.addLine(to: CGPoint(x: hx + s * 0.15, y: hy + s * 0.06))
                p.closeSubpath()
            }, with: .color(Color(red: 0.84, green: 0.60, blue: 0.22)))

            o.fill(Path(ellipseIn: CGRect(x: hx + s * 0.03, y: hy - s * 0.07, width: s * 0.105, height: s * 0.098)),
                   with: .color(Color(red: 1.0, green: 0.80, blue: 0.20)))
            o.fill(Path(ellipseIn: CGRect(x: hx + s * 0.07, y: hy - s * 0.05, width: s * 0.048, height: s * 0.048)),
                   with: .color(.black))
            o.fill(Path(ellipseIn: CGRect(x: hx + s * 0.088, y: hy - s * 0.044, width: s * 0.020, height: s * 0.020)),
                   with: .color(.white))

            // Near wing with soft layered feather highlight
            var frontWing = Path()
            frontWing.move(to: CGPoint(x: s * 0.08, y: -s * 0.02))
            frontWing.addQuadCurve(to: CGPoint(x: -s * 0.72, y: -s * 0.18 + flap), control: CGPoint(x: -s * 0.20, y: -s * 0.56 + flap * 0.75))
            frontWing.addQuadCurve(to: CGPoint(x: -s * 0.18, y: s * 0.14), control: CGPoint(x: -s * 0.42, y: s * 0.20 + flap * 0.45))
            frontWing.closeSubpath()
            o.fill(frontWing, with: .linearGradient(Gradient(colors: [brownHi, brown, dark]), startPoint: CGPoint(x: 0, y: -s * 0.35 + flap * 0.4), endPoint: CGPoint(x: -s * 0.5, y: s * 0.18 + flap * 0.5)))
            var featherLine = Path()
            featherLine.move(to: CGPoint(x: -s * 0.06, y: -s * 0.06 + flap * 0.25))
            featherLine.addQuadCurve(to: CGPoint(x: -s * 0.56, y: -s * 0.16 + flap * 0.78), control: CGPoint(x: -s * 0.28, y: -s * 0.30 + flap * 0.52))
            o.stroke(featherLine, with: .color(cream.opacity(0.32)), style: StrokeStyle(lineWidth: max(0.8, s * 0.04), lineCap: .round))
            return
        }

        // Perched front-facing owl with mottled plush belly feathers & glossy eyes
        o.fill(Path(ellipseIn: CGRect(x: -s * 0.29, y: -s * 0.36, width: s * 0.58, height: s * 0.69)),
               with: .radialGradient(Gradient(colors: [brownHi, brown, dark]), center: CGPoint(x: -s * 0.06, y: -s * 0.14), startRadius: 2, endRadius: s * 0.44))
        o.fill(Path(ellipseIn: CGRect(x: -s * 0.18, y: -s * 0.12, width: s * 0.36, height: s * 0.40)), with: .color(cream.opacity(0.88)))
        var scallops = Path()
        for row in 0..<3 {
            let sy = CGFloat(row) * s * 0.10 - s * 0.02
            for col in -1...1 {
                let sx = CGFloat(col) * s * 0.095
                scallops.move(to: CGPoint(x: sx - s * 0.036, y: sy))
                scallops.addQuadCurve(to: CGPoint(x: sx + s * 0.036, y: sy), control: CGPoint(x: sx, y: sy + s * 0.035))
            }
        }
        o.stroke(scallops, with: .color(brown.opacity(0.42)), style: StrokeStyle(lineWidth: max(0.7, s * 0.025), lineCap: .round))

        for side in [-1.0, 1.0] {
            let sx = CGFloat(side)
            var tuft = Path()
            tuft.move(to: CGPoint(x: sx * s * 0.10, y: -s * 0.34))
            tuft.addLine(to: CGPoint(x: sx * s * 0.24, y: -s * 0.58))
            tuft.addLine(to: CGPoint(x: sx * s * 0.22, y: -s * 0.28))
            tuft.closeSubpath()
            o.fill(tuft, with: .color(dark))
        }

        o.fill(Path(ellipseIn: CGRect(x: -s * 0.25, y: -s * 0.50, width: s * 0.50, height: s * 0.35)),
               with: .radialGradient(Gradient(colors: [brownHi, brown, dark]), center: CGPoint(x: 0, y: -s * 0.36), startRadius: 2, endRadius: s * 0.28))
        let lx = CGFloat(lookDir) * s * 0.04
        for ex in [-s * 0.095, s * 0.095] {
            if blinking {
                o.stroke(Path { p in
                    p.move(to: CGPoint(x: ex + lx - s * 0.042, y: -s * 0.34))
                    p.addLine(to: CGPoint(x: ex + lx + s * 0.042, y: -s * 0.34))
                }, with: .color(dark), lineWidth: max(1.0, s * 0.06))
            } else {
                o.fill(Path(ellipseIn: CGRect(x: ex + lx - s * 0.060, y: -s * 0.405, width: s * 0.12, height: s * 0.12)), with: .color(Color(red: 1.0, green: 0.80, blue: 0.20)))
                o.fill(Path(ellipseIn: CGRect(x: ex + lx - s * 0.026, y: -s * 0.372, width: s * 0.052, height: s * 0.052)), with: .color(.black))
                o.fill(Path(ellipseIn: CGRect(x: ex + lx + s * 0.004, y: -s * 0.372, width: s * 0.022, height: s * 0.022)), with: .color(.white))
            }
        }
        o.fill(Path { p in
            p.move(to: CGPoint(x: lx, y: -s * 0.32))
            p.addLine(to: CGPoint(x: lx - s * 0.04, y: -s * 0.25))
            p.addLine(to: CGPoint(x: lx + s * 0.04, y: -s * 0.25))
            p.closeSubpath()
        }, with: .color(Color(red: 0.88, green: 0.64, blue: 0.22)))
    }

    static func drawDistantAnimal(ctx: GraphicsContext, x: CGFloat, y: CGFloat, s: CGFloat, facingRight: Bool, phase: Double, isNight: Bool, idle: Bool = false, lookUp: Double = 0.0, beamLift: Double = 0.0, opacity: Double = 1.0) {
        var d = ctx
        d.opacity = opacity
        d.translateBy(x: x, y: y)
        if !facingRight { d.scaleBy(x: -1, y: 1) }
        if beamLift > 0.01 {
            // Slight gentle tilt as the animal floats upward inside the tractor beam
            d.rotate(by: .radians(sin(phase * 3.8) * 0.14 * beamLift))
        }
        let sil = isNight ? Color(red: 0.015, green: 0.032, blue: 0.064).opacity(0.92) : Color(red: 0.16, green: 0.26, blue: 0.34).opacity(0.78)
        let gait = phase * 11.5
        let dBob = idle ? 0.0 : -CGFloat(abs(sin(gait))) * s * 0.040
        d.translateBy(x: 0, y: dBob)

        // Articulated 2-joint legs (galloping when running, still when frozen looking up, gently dangling in beam)
        let legIdle = idle && beamLift < 0.02
        let legAmp = beamLift > 0.02 ? 0.28 : 0.56
        drawJointedLeg(ctx: d, hip: CGPoint(x: -s * 0.38, y: -s * 0.36), upperLen: s * 0.19, lowerLen: s * 0.18, phaseAngle: gait + .pi, strideAmp: legAmp, isFront: false, isIdle: legIdle, thickness: max(1.4, s * 0.088), topColor: sil, pawColor: sil)
        drawJointedLeg(ctx: d, hip: CGPoint(x: -s * 0.26, y: -s * 0.36), upperLen: s * 0.19, lowerLen: s * 0.18, phaseAngle: gait, strideAmp: legAmp, isFront: false, isIdle: legIdle, thickness: max(1.4, s * 0.088), topColor: sil, pawColor: sil)
        drawJointedLeg(ctx: d, hip: CGPoint(x:  s * 0.24, y: -s * 0.36), upperLen: s * 0.19, lowerLen: s * 0.18, phaseAngle: gait + 0.8, strideAmp: legAmp * 0.96, isFront: true, isIdle: legIdle, thickness: max(1.4, s * 0.085), topColor: sil, pawColor: sil)
        drawJointedLeg(ctx: d, hip: CGPoint(x:  s * 0.34, y: -s * 0.36), upperLen: s * 0.19, lowerLen: s * 0.18, phaseAngle: gait + .pi + 0.8, strideAmp: legAmp * 0.96, isFront: true, isIdle: legIdle, thickness: max(1.4, s * 0.085), topColor: sil, pawColor: sil)

        d.stroke(Path { p in
            p.move(to: CGPoint(x: -s * 0.46, y: -s * 0.44))
            p.addQuadCurve(to: CGPoint(x: -s * 0.86, y: -s * 0.38 + CGFloat(sin(phase * (idle ? 2.2 : 7.0)) * (idle ? 0.02 : 0.06)) * s), control: CGPoint(x: -s * 0.66, y: -s * 0.52))
        }, with: .color(sil), style: StrokeStyle(lineWidth: max(2.2, s * 0.13), lineCap: .round))

        d.fill(Path(ellipseIn: CGRect(x: -s * 0.52, y: -s * 0.56, width: s * 0.98, height: s * 0.30)), with: .color(sil))

        // Head & neck smoothly pivot UP toward the UFO when lookUp > 0!
        var headCtx = d
        headCtx.translateBy(x: s * 0.32, y: -s * 0.44)
        if lookUp > 0.01 {
            headCtx.rotate(by: .radians(-0.68 * lookUp))
        }
        headCtx.translateBy(x: -s * 0.32, y: s * 0.44)

        var neck = Path()
        neck.move(to: CGPoint(x: s * 0.24, y: -s * 0.52))
        neck.addLine(to: CGPoint(x: s * 0.52, y: -s * 0.68))
        neck.addLine(to: CGPoint(x: s * 0.62, y: -s * 0.52))
        neck.addLine(to: CGPoint(x: s * 0.36, y: -s * 0.32))
        neck.closeSubpath()
        headCtx.fill(neck, with: .color(sil))

        var ear = Path()
        ear.move(to: CGPoint(x: s * 0.46, y: -s * 0.66))
        ear.addLine(to: CGPoint(x: s * 0.34, y: -s * 0.86))
        ear.addLine(to: CGPoint(x: s * 0.54, y: -s * 0.70))
        ear.closeSubpath()
        headCtx.fill(ear, with: .color(sil))

        var head = Path()
        head.move(to: CGPoint(x: s * 0.42, y: -s * 0.58))
        head.addQuadCurve(to: CGPoint(x: s * 0.60, y: -s * 0.74), control: CGPoint(x: s * 0.48, y: -s * 0.75))
        head.addLine(to: CGPoint(x: s * 0.86, y: -s * 0.60))
        head.addQuadCurve(to: CGPoint(x: s * 0.42, y: -s * 0.58), control: CGPoint(x: s * 0.66, y: -s * 0.48))
        head.closeSubpath()
        headCtx.fill(head, with: .color(sil))
    }

    static func drawUFOTrail(ctx: GraphicsContext, from tail: CGPoint, to head: CGPoint, alpha: Double, width: CGFloat) {
        guard alpha > 0.01 else { return }
        var p = Path()
        p.move(to: tail)
        p.addLine(to: head)
        // Outer cyan-blue plasma wake
        ctx.stroke(
            p,
            with: .linearGradient(
                Gradient(colors: [
                    Color(red: 0.45, green: 0.85, blue: 1.00).opacity(0.0),
                    Color(red: 0.52, green: 0.88, blue: 1.00).opacity(0.42 * alpha),
                    Color(red: 0.88, green: 0.98, blue: 1.00).opacity(0.86 * alpha)
                ]),
                startPoint: tail, endPoint: head
            ),
            style: StrokeStyle(lineWidth: width * 2.2, lineCap: .round)
        )
        // Crisp bright white-cyan core streak
        ctx.stroke(
            p,
            with: .linearGradient(
                Gradient(colors: [
                    Color.white.opacity(0.0),
                    Color(red: 0.78, green: 0.96, blue: 1.00).opacity(0.55 * alpha),
                    Color.white.opacity(0.95 * alpha)
                ]),
                startPoint: tail, endPoint: head
            ),
            style: StrokeStyle(lineWidth: max(1.4, width * 0.72), lineCap: .round)
        )
    }

    static func drawUFOBeam(ctx: GraphicsContext, x: CGFloat, y: CGFloat, radius r: CGFloat, beamAlpha: Double, beamBottomY: CGFloat) {
        guard beamAlpha > 0.01 && beamBottomY > y + r * 0.12 else { return }
        let topHW = max(3.5, r * 0.28)
        let botHW = max(14.0, r * 1.12)
        var cone = Path()
        cone.move(to: CGPoint(x: x - topHW, y: y + r * 0.14))
        cone.addLine(to: CGPoint(x: x + topHW, y: y + r * 0.14))
        cone.addLine(to: CGPoint(x: x + botHW, y: beamBottomY + 4))
        cone.addLine(to: CGPoint(x: x - botHW, y: beamBottomY + 4))
        cone.closeSubpath()

        ctx.fill(
            cone,
            with: .linearGradient(
                Gradient(stops: [
                    .init(color: Color.white.opacity(0.68 * beamAlpha), location: 0.0),
                    .init(color: Color(red: 0.84, green: 0.96, blue: 1.00).opacity(0.36 * beamAlpha), location: 0.45),
                    .init(color: Color(red: 0.76, green: 0.93, blue: 1.00).opacity(0.16 * beamAlpha), location: 1.0)
                ]),
                startPoint: CGPoint(x: x, y: y + r * 0.14),
                endPoint: CGPoint(x: x, y: beamBottomY + 4)
            )
        )

        // Soft bright white pool on the snow under the beam
        let poolRX = botHW * 1.06
        let poolRY = max(4.0, r * 0.18)
        ctx.fill(
            Path(ellipseIn: CGRect(x: x - poolRX, y: beamBottomY - poolRY * 0.55, width: poolRX * 2, height: poolRY * 1.6)),
            with: .radialGradient(
                Gradient(colors: [Color.white.opacity(0.55 * beamAlpha), Color(red: 0.78, green: 0.94, blue: 1.00).opacity(0.20 * beamAlpha), Color.clear]),
                center: CGPoint(x: x, y: beamBottomY + 1), startRadius: 1, endRadius: poolRX
            )
        )
    }

    static func drawUFO(ctx: GraphicsContext, x: CGFloat, y: CGFloat, radius r: CGFloat, t: TimeInterval, depth: Double, beamAlpha: Double, beamBottomY: CGFloat, tilt: Double = 0.0, aliensHappy: Bool = false, showBeam: Bool = false, giftReveal: Double = 0.0) {
        if showBeam {
            drawUFOBeam(ctx: ctx, x: x, y: y, radius: r, beamAlpha: beamAlpha, beamBottomY: beamBottomY)
        }

        var u = ctx
        u.translateBy(x: x, y: y)
        u.rotate(by: .radians(tilt))

        // Continuous soft atmospheric glow (stronger when tiny & far away, zero sudden switch!)
        let dClamped = max(0.0, min(1.0, depth))
        let farGlow = max(0.0, 1.0 - dClamped * 1.9)
        let haloR = max(5.0, r * CGFloat(1.60 + farGlow * 2.10))
        u.fill(
            Path(ellipseIn: CGRect(x: -haloR, y: -haloR * 0.68, width: haloR * 2, height: haloR * 1.36)),
            with: .radialGradient(
                Gradient(colors: [
                    Color(red: 0.84, green: 0.96, blue: 1.00).opacity(0.32 + farGlow * 0.56),
                    Color(red: 0.46, green: 0.82, blue: 1.00).opacity(0.14 + farGlow * 0.24),
                    Color.clear
                ]),
                center: .zero, startRadius: 0.5, endRadius: haloR
            )
        )

        // Real saucer silhouette drawn smoothly at ALL distances (never pops from a circle dot!)
        let hatchW = r * 0.64
        let hatchH = r * 0.24
        let hatchFade = max(0.0, min(1.0, (dClamped - 0.14) / 0.26))
        if hatchFade > 0.02 {
            u.fill(Path(ellipseIn: CGRect(x: -hatchW * 0.5, y: r * 0.06, width: hatchW, height: hatchH)),
                   with: .radialGradient(Gradient(colors: [Color.white.opacity(0.90 * hatchFade), Color(red: 0.62, green: 0.92, blue: 1.00).opacity(0.50 * hatchFade), Color.clear]),
                                         center: CGPoint(x: 0, y: r * 0.16), startRadius: 0.5, endRadius: hatchW * 0.56))
        }

        // Top glossy glass dome
        let domeW = r * 0.80
        let domeH = r * 0.44
        var dome = Path()
        dome.move(to: CGPoint(x: -domeW * 0.5, y: -r * 0.14))
        dome.addQuadCurve(to: CGPoint(x: domeW * 0.5, y: -r * 0.14), control: CGPoint(x: 0, y: -r * 0.14 - domeH * 1.12))
        dome.closeSubpath()
        u.fill(dome, with: .radialGradient(
            Gradient(colors: [
                Color(red: 0.86, green: 0.96, blue: 1.00).opacity(0.90),
                Color(red: 0.36, green: 0.72, blue: 0.90).opacity(0.84),
                Color(red: 0.12, green: 0.30, blue: 0.50).opacity(0.92)
            ]),
            center: CGPoint(x: -r * 0.10, y: -r * 0.32), startRadius: 0.5, endRadius: max(1.0, domeW * 0.62)
        ))
        if dClamped > 0.18 {
            u.stroke(dome, with: .color(Color.white.opacity(0.42 * hatchFade)), lineWidth: max(0.5, r * 0.02))
        }

        // Solid metallic saucer hull
        let hullRect = CGRect(x: -r, y: -r * 0.27, width: r * 2, height: r * 0.54)
        u.fill(Path(ellipseIn: hullRect), with: .linearGradient(
            Gradient(colors: [
                Color(red: 0.86, green: 0.91, blue: 0.97),
                Color(red: 0.44, green: 0.52, blue: 0.64),
                Color(red: 0.18, green: 0.23, blue: 0.32)
            ]),
            startPoint: CGPoint(x: 0, y: -r * 0.27), endPoint: CGPoint(x: 0, y: r * 0.27)
        ))
        if dClamped > 0.18 {
            u.stroke(Path(ellipseIn: hullRect), with: .color(Color.white.opacity(0.38 * hatchFade)), lineWidth: max(0.5, r * 0.022))
        }

        // Gentle soft bright core veil ONLY when ultra-distant so it transitions seamlessly into the hull
        if farGlow > 0.04 {
            let coreR = max(1.6, r * 1.05)
            u.fill(Path(ellipseIn: CGRect(x: -coreR, y: -coreR * 0.56, width: coreR * 2, height: coreR * 1.12)),
                   with: .color(Color.white.opacity(farGlow * 0.62)))
        }

        // 3 identical ROUND glass porthole windows fading in smoothly with distance (both UFOs identical!)
        let portFade = max(0.0, min(1.0, (dClamped - 0.14) / 0.42))
        if portFade > 0.02 {
            let pr = max(0.8, r * 0.168)
            let pOffsets: [CGFloat] = [-r * 0.48, 0.0, r * 0.48]
            let pCenterY: CGFloat = -r * 0.03
            let greyHi = Color(red: 0.90, green: 0.92, blue: 0.95)
            let greyMid = Color(red: 0.68, green: 0.72, blue: 0.77)
            let greyDeep = Color(red: 0.38, green: 0.43, blue: 0.50)

            let reveal = max(0.0, min(1.0, aliensHappy ? max(giftReveal, 0.0) : 0.0))

            var pWrap = u
            pWrap.opacity = portFade
            pWrap.drawLayer { pLayer in
            for (idx, px) in pOffsets.enumerated() {
                let pRect = CGRect(x: px - pr, y: pCenterY - pr, width: pr * 2, height: pr * 2)
                let pPath = Path(ellipseIn: pRect)

                let cabinColors: [Color] = aliensHappy
                    ? [Color(red: 0.18, green: 0.32, blue: 0.40), Color(red: 0.09, green: 0.17, blue: 0.25), Color(red: 0.04, green: 0.08, blue: 0.14)]
                    : [Color(red: 0.12, green: 0.24, blue: 0.36), Color(red: 0.06, green: 0.13, blue: 0.22), Color(red: 0.03, green: 0.06, blue: 0.12)]
                pLayer.fill(pPath, with: .radialGradient(
                    Gradient(colors: cabinColors),
                    center: CGPoint(x: px, y: pCenterY - pr * 0.16), startRadius: 0.5, endRadius: pr * 1.15
                ))

                if pr >= 0.8 {
                    pLayer.drawLayer { layer in
                        layer.clip(to: pPath)

                        let gentleTilt = aliensHappy ? sin(t * 1.6 + Double(idx) * 1.1) * 0.05 : sin(t * 0.9 + Double(idx) * 0.8) * 0.03
                        let headShiftY: CGFloat = aliensHappy ? -pr * 0.16 : -pr * 0.04
                        let eyeLookY: CGFloat = aliensHappy ? 0.0 : pr * 0.08
                        var ac = layer
                        ac.translateBy(x: px, y: pCenterY + headShiftY)
                        ac.rotate(by: .radians(gentleTilt))

                        let hw = pr * 0.84
                        let hh = pr * 0.92

                        ac.fill(Path(roundedRect: CGRect(x: -hw * 0.16, y: hh * 0.26, width: hw * 0.32, height: hh * 0.42), cornerRadius: 2),
                                with: .color(greyMid))
                        ac.fill(Path(ellipseIn: CGRect(x: -hw * 0.58, y: hh * 0.48, width: hw * 1.16, height: hh * 0.68)),
                                with: .color(greyDeep))

                        var ah = Path()
                        ah.move(to: CGPoint(x: 0, y: hh * 0.46))
                        ah.addCurve(to: CGPoint(x: -hw * 0.56, y: -hh * 0.14),
                                    control1: CGPoint(x: -hw * 0.30, y: hh * 0.34),
                                    control2: CGPoint(x: -hw * 0.60, y: hh * 0.08))
                        ah.addCurve(to: CGPoint(x: 0, y: -hh * 0.56),
                                    control1: CGPoint(x: -hw * 0.48, y: -hh * 0.48),
                                    control2: CGPoint(x: -hw * 0.22, y: -hh * 0.58))
                        ah.addCurve(to: CGPoint(x: hw * 0.56, y: -hh * 0.14),
                                    control1: CGPoint(x: hw * 0.22, y: -hh * 0.58),
                                    control2: CGPoint(x: hw * 0.48, y: -hh * 0.48))
                        ah.addCurve(to: CGPoint(x: 0, y: hh * 0.46),
                                    control1: CGPoint(x: hw * 0.60, y: hh * 0.08),
                                    control2: CGPoint(x: hw * 0.30, y: hh * 0.34))
                        ah.closeSubpath()
                        ac.fill(ah, with: .radialGradient(Gradient(colors: [greyHi, greyMid, greyDeep]),
                                                          center: CGPoint(x: -hw * 0.14, y: -hh * 0.22), startRadius: 1, endRadius: hw * 0.78))

                        for side in [-1.0, 1.0] {
                            let sx = CGFloat(side)
                            var eye = ac
                            eye.translateBy(x: sx * hw * 0.23, y: -hh * 0.04 + eyeLookY)
                            eye.rotate(by: .radians(side * 0.30))
                            eye.fill(Path(ellipseIn: CGRect(x: -hw * 0.16, y: -hh * 0.135, width: hw * 0.32, height: hh * 0.27)), with: .color(.black))
                            eye.fill(Path(ellipseIn: CGRect(x: -hw * 0.07, y: -hh * 0.09, width: hw * 0.105, height: hh * 0.105)), with: .color(.white))
                        }

                        ac.stroke(Path { mp in
                            mp.move(to: CGPoint(x: -hw * 0.14, y: hh * 0.21))
                            mp.addQuadCurve(to: CGPoint(x: hw * 0.14, y: hh * 0.21),
                                            control: CGPoint(x: 0, y: aliensHappy ? hh * 0.35 : hh * 0.24))
                        }, with: .color(Color(red: 0.18, green: 0.22, blue: 0.28)), style: StrokeStyle(lineWidth: max(0.22, pr * 0.07), lineCap: .round))

                        // Each alien calmly holds up a DIFFERENT treat behind the glass (NO jumping!):
                        //   0 = juicy orange, 1 = chocolate bar, 2 = bright wrapped candies
                        if reveal > 0.02 {
                            let liftOffset = (1.0 - CGFloat(reveal)) * pr * 0.90
                            let cy = pCenterY + pr * 0.50 + liftOffset
                            let handSpread: CGFloat

                            if idx == 0 {
                                // Juicy bright orange with tiny green leaf & soft highlight!
                                let orR = pr * 0.33
                                handSpread = orR * 0.98
                                layer.fill(Path(ellipseIn: CGRect(x: px - orR, y: cy - orR, width: orR * 2, height: orR * 2)),
                                           with: .radialGradient(
                                            Gradient(colors: [Color(red: 1.00, green: 0.78, blue: 0.24), Color(red: 0.98, green: 0.48, blue: 0.08), Color(red: 0.74, green: 0.28, blue: 0.04)]),
                                            center: CGPoint(x: px - orR * 0.28, y: cy - orR * 0.30), startRadius: 1, endRadius: orR * 1.25
                                           ))
                                // Tiny green leaf on top
                                var leaf = Path()
                                leaf.move(to: CGPoint(x: px, y: cy - orR * 0.92))
                                leaf.addQuadCurve(to: CGPoint(x: px + orR * 0.56, y: cy - orR * 1.26), control: CGPoint(x: px + orR * 0.10, y: cy - orR * 1.38))
                                leaf.addQuadCurve(to: CGPoint(x: px, y: cy - orR * 0.92), control: CGPoint(x: px + orR * 0.42, y: cy - orR * 0.88))
                                leaf.closeSubpath()
                                layer.fill(leaf, with: .color(Color(red: 0.28, green: 0.74, blue: 0.30)))
                                layer.fill(Path(ellipseIn: CGRect(x: px - orR * 0.46, y: cy - orR * 0.52, width: orR * 0.38, height: orR * 0.26)),
                                           with: .color(Color.white.opacity(0.45)))
                            } else if idx == 1 {
                                // Delicious chocolate bar with glossy silver foil wrapper & cocoa squares!
                                let cw = pr * 0.86
                                let ch = pr * 0.54
                                handSpread = cw * 0.49
                                let cRect = CGRect(x: px - cw * 0.5, y: cy - ch * 0.5, width: cw, height: ch)
                                // Dark cocoa squares
                                layer.fill(Path(roundedRect: cRect, cornerRadius: max(1.0, pr * 0.08)),
                                           with: .linearGradient(Gradient(colors: [Color(red: 0.44, green: 0.24, blue: 0.13), Color(red: 0.26, green: 0.13, blue: 0.07)]),
                                                                 startPoint: CGPoint(x: cRect.minX, y: cRect.minY), endPoint: CGPoint(x: cRect.maxX, y: cRect.maxY)))
                                // Subtle chocolate square grid
                                var grid = Path()
                                grid.move(to: CGPoint(x: px - cw * 0.16, y: cRect.minY)); grid.addLine(to: CGPoint(x: px - cw * 0.16, y: cRect.maxY))
                                grid.move(to: CGPoint(x: px + cw * 0.16, y: cRect.minY)); grid.addLine(to: CGPoint(x: px + cw * 0.16, y: cRect.maxY))
                                grid.move(to: CGPoint(x: cRect.minX, y: cy)); grid.addLine(to: CGPoint(x: cRect.maxX, y: cy))
                                layer.stroke(grid, with: .color(Color(red: 0.16, green: 0.08, blue: 0.04).opacity(0.75)), lineWidth: max(0.20, pr * 0.045))
                                // Bright shiny silver foil cuff wrapped on the lower-right side
                                var foil = Path()
                                foil.move(to: CGPoint(x: px + cw * 0.05, y: cRect.minY))
                                foil.addLine(to: CGPoint(x: cRect.maxX, y: cRect.minY))
                                foil.addLine(to: CGPoint(x: cRect.maxX, y: cRect.maxY))
                                foil.addLine(to: CGPoint(x: px - cw * 0.12, y: cRect.maxY))
                                foil.closeSubpath()
                                layer.fill(foil, with: .linearGradient(Gradient(colors: [Color(red: 0.94, green: 0.96, blue: 0.99), Color(red: 0.66, green: 0.72, blue: 0.80)]),
                                                                       startPoint: CGPoint(x: px, y: cRect.minY), endPoint: CGPoint(x: cRect.maxX, y: cRect.maxY)))
                            } else {
                                // Two cheerful bright wrapped candies with twisted ends!
                                handSpread = pr * 0.44
                                let candySpecs: [(CGFloat, CGFloat, Double, Color, Color)] = [
                                    (-pr * 0.14, -pr * 0.05, -0.35, Color(red: 0.98, green: 0.28, blue: 0.46), Color(red: 1.00, green: 0.88, blue: 0.40)),
                                    ( pr * 0.14,  pr * 0.06,  0.30, Color(red: 0.22, green: 0.82, blue: 0.98), Color(red: 1.00, green: 0.98, blue: 0.98))
                                ]
                                for (dx, dy, ang, mainCol, stripeCol) in candySpecs {
                                    var cd = layer
                                    cd.translateBy(x: px + dx, y: cy + dy)
                                    cd.rotate(by: .radians(ang))
                                    let crW = pr * 0.44
                                    let crH = pr * 0.26
                                    // Twisted wrapper flares on both ends
                                    for side in [-1.0, 1.0] {
                                        let sx = CGFloat(side)
                                        var tw = Path()
                                        tw.move(to: CGPoint(x: sx * crW * 0.42, y: 0))
                                        tw.addLine(to: CGPoint(x: sx * crW * 0.78, y: -crH * 0.52))
                                        tw.addLine(to: CGPoint(x: sx * crW * 0.78, y:  crH * 0.52))
                                        tw.closeSubpath()
                                        cd.fill(tw, with: .color(stripeCol.opacity(0.92)))
                                    }
                                    cd.fill(Path(ellipseIn: CGRect(x: -crW * 0.5, y: -crH * 0.5, width: crW, height: crH)), with: .color(mainCol))
                                    cd.stroke(Path { sp in
                                        sp.move(to: CGPoint(x: -crW * 0.12, y: -crH * 0.46)); sp.addLine(to: CGPoint(x: -crW * 0.02, y: crH * 0.46))
                                        sp.move(to: CGPoint(x:  crW * 0.14, y: -crH * 0.46)); sp.addLine(to: CGPoint(x:  crW * 0.22, y: crH * 0.46))
                                    }, with: .color(stripeCol), lineWidth: max(0.20, pr * 0.055))
                                }
                            }

                            // Two little pale-grey alien hands gripping the sides of each treat
                            for side in [-1.0, 1.0] {
                                let hx = px + CGFloat(side) * handSpread
                                let hy = cy + pr * 0.04
                                layer.fill(Path(ellipseIn: CGRect(x: hx - pr * 0.11, y: hy - pr * 0.13, width: pr * 0.22, height: pr * 0.26)),
                                           with: .color(greyHi))
                                layer.stroke(Path(ellipseIn: CGRect(x: hx - pr * 0.11, y: hy - pr * 0.13, width: pr * 0.22, height: pr * 0.26)),
                                             with: .color(greyDeep.opacity(0.65)), lineWidth: max(0.18, pr * 0.04))
                            }
                        }

                        // Subtle curved glass sheen
                        layer.fill(Path { gp in
                            gp.move(to: CGPoint(x: px - pr * 0.72, y: pCenterY - pr * 0.50))
                            gp.addQuadCurve(to: CGPoint(x: px + pr * 0.42, y: pCenterY - pr * 0.78), control: CGPoint(x: px - pr * 0.15, y: pCenterY - pr * 0.92))
                            gp.addQuadCurve(to: CGPoint(x: px - pr * 0.46, y: pCenterY + pr * 0.02), control: CGPoint(x: px - pr * 0.10, y: pCenterY - pr * 0.38))
                            gp.closeSubpath()
                        }, with: .color(Color.white.opacity(0.15)))
                    }
                }

                pLayer.stroke(pPath, with: .linearGradient(
                    Gradient(colors: [Color.white.opacity(0.95), Color(red: 0.36, green: 0.44, blue: 0.56)]),
                    startPoint: CGPoint(x: px, y: pCenterY - pr), endPoint: CGPoint(x: px, y: pCenterY + pr)
                ), lineWidth: max(0.35, r * 0.030))
            }
            }
        }

        // Sleek small rim lights below the 3 round portholes
        if dClamped > 0.24 {
            let lightFade = max(0.0, min(1.0, (dClamped - 0.24) / 0.28))
            let lightCols: [Color] = [
                Color(red: 0.48, green: 0.95, blue: 1.00),
                Color(red: 1.00, green: 0.86, blue: 0.36),
                Color(red: 0.52, green: 1.00, blue: 0.68),
                Color(red: 1.00, green: 0.48, blue: 0.78)
            ]
            let lightCount = 6
            for i in 0..<lightCount {
                let phase = (Double(i) / Double(lightCount)) * .pi * 2.0 + t * 3.8
                if sin(phase) < -0.15 { continue }
                let lx = CGFloat(cos(phase)) * r * 0.82
                let ly = r * 0.185 + CGFloat(sin(phase)) * r * 0.042
                let lr = max(0.9, r * 0.040)
                let lc = lightCols[i % lightCols.count]
                u.fill(Path(ellipseIn: CGRect(x: lx - lr * 2.2, y: ly - lr * 2.2, width: lr * 4.4, height: lr * 4.4)),
                       with: .radialGradient(Gradient(colors: [lc.opacity(0.70 * lightFade), Color.clear]), center: CGPoint(x: lx, y: ly), startRadius: 0.5, endRadius: lr * 2.2))
                u.fill(Path(ellipseIn: CGRect(x: lx - lr, y: ly - lr, width: lr * 2, height: lr * 2)),
                       with: .color(Color.white.opacity(0.92 * lightFade)))
            }
        }
    }
}
