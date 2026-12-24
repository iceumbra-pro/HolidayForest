import SwiftUI

private struct SeededFlake {
    let x0: Double
    let y0: Double
    let speed: Double
    let swayAmp: Double
    let swayFreq: Double
    let phase: Double
    let radius: Double
    let alpha: Double
    let layer: Int
}

private struct SkyStar {
    let x: Double
    let y: Double
    let radius: Double
    let phase: Double
    let speed: Double
}

private enum OrnamentKind {
    case bauble
    case paintedStar
    case reflector(inner: Color)
    case pinecone
    case icicle
    case cottage
    case basket
    case mushroom
    case bell
    case heart
    case crystal
}

private enum ForestLayout {
    static func metrics(for size: CGSize) -> (cx: CGFloat, baseY: CGFloat, topY: CGFloat, treeW: CGFloat, treeH: CGFloat) {
        let baseY = size.height * 0.855
        let treeH = min(size.height * 0.66, size.width * 0.54)
        let treeW = treeH * 0.74
        let cx = size.width * 0.50
        return (cx, baseY, baseY - treeH, treeW, treeH)
    }

    static func drawSilhouettePine(ctx: GraphicsContext, baseX: CGFloat, baseY: CGFloat, height: CGFloat, width: CGFloat, color: Color, snowCap: Bool) {
        var pCtx = ctx
        pCtx.translateBy(x: baseX, y: baseY)
        let tiers = 6
        for i in 0..<tiers {
            let f = Double(i) / Double(tiers - 1)
            let yb = -height * CGFloat(f * 0.74)
            let yt = yb - height * CGFloat(0.28 - f * 0.08)
            let hw = width * CGFloat(0.54 * (1.0 - f * 0.74))
            var p = Path()
            p.move(to: CGPoint(x: 0, y: yt))
            p.addQuadCurve(to: CGPoint(x: hw, y: yb), control: CGPoint(x: hw * 0.42, y: yb - (yb - yt) * 0.34))
            p.addQuadCurve(to: CGPoint(x: -hw, y: yb), control: CGPoint(x: 0, y: yb - height * 0.025))
            p.addQuadCurve(to: CGPoint(x: 0, y: yt), control: CGPoint(x: -hw * 0.42, y: yb - (yb - yt) * 0.34))
            p.closeSubpath()
            pCtx.fill(p, with: .color(color))
            if snowCap {
                var rim = Path()
                rim.move(to: CGPoint(x: -hw * 0.84, y: yb - height * 0.004))
                rim.addQuadCurve(to: CGPoint(x: hw * 0.84, y: yb - height * 0.004), control: CGPoint(x: 0, y: yb - height * 0.024))
                pCtx.stroke(rim, with: .color(Color(red: 0.82, green: 0.91, blue: 0.98).opacity(0.28)), style: StrokeStyle(lineWidth: max(1.4, width * 0.020), lineCap: .round))
            }
        }
    }
}

// MARK: - GPU-cached static layers (rendered ONCE, zero CPU cost per frame!)

private enum SkyDitherCache {
    private static var cache: [String: CGImage] = [:]

    @inline(__always)
    private static func smootherstep(_ x: Double) -> Double {
        let t = max(0.0, min(1.0, x))
        return t * t * t * (t * (t * 6.0 - 15.0) + 10.0)
    }

    static func skyImage(width: CGFloat, height: CGFloat, isNight: Bool, isSnowy: Bool) -> CGImage? {
        let scale = min(1.0, 1280.0 / max(1.0, Double(width)))
        let pw = max(64, Int((Double(width) * scale).rounded()))
        let ph = max(64, Int((Double(height) * scale).rounded()))
        let key = "\(pw)x\(ph)_\(isNight ? 1 : 0)_\(isSnowy ? 1 : 0)"
        if let hit = cache[key] { return hit }
        if cache.count > 8 { cache.removeAll() }

        let stops: [(Double, Double, Double)]
        let glowRGB: (Double, Double, Double, Double)
        if isNight && !isSnowy {
            stops = [(0.006, 0.015, 0.048), (0.012, 0.036, 0.100), (0.024, 0.070, 0.155), (0.032, 0.084, 0.168)]
            glowRGB = (0.12, 0.34, 0.58, 0.17)
        } else if isNight && isSnowy {
            stops = [(0.020, 0.030, 0.052), (0.045, 0.064, 0.100), (0.072, 0.100, 0.142), (0.088, 0.120, 0.165)]
            glowRGB = (0.18, 0.25, 0.36, 0.14)
        } else if !isNight && !isSnowy {
            stops = [(0.14, 0.44, 0.78), (0.30, 0.62, 0.90), (0.56, 0.80, 0.96), (0.78, 0.90, 0.98)]
            glowRGB = (0.96, 0.98, 1.00, 0.20)
        } else {
            stops = [(0.40, 0.48, 0.58), (0.54, 0.62, 0.71), (0.68, 0.75, 0.82), (0.76, 0.82, 0.88)]
            glowRGB = (1.00, 1.00, 1.00, 0.16)
        }

        let fw = Double(width)
        let fh = Double(height)
        // Soft wide elliptical center glow with Perlin smootherstep (ZERO sharp oval edge!)
        let gCX = 0.50 * fw, gCY = 0.48 * fh
        let gRX = max(fw, fh) * 0.58, gRY = max(fw, fh) * 0.40

        // Soft moon halo baked straight into the dithered buffer (ZERO concentric rings!)
        let moonR = max(30.0, min(fw, fh) * 0.058)
        let moonCX = fw * 0.76, moonCY = fh * 0.21
        let haloR = moonR * 5.6
        let clearNight = isNight && !isSnowy

        // Crisp sunny glow baked cleanly on clear day
        let clearDay = !isNight && !isSnowy
        let sunR = max(30.0, min(fw, fh) * 0.056)
        let sunCX = fw * 0.76, sunCY = fh * 0.20
        let sunHaloR = sunR * 5.4

        var pixels = [UInt8](repeating: 255, count: pw * ph * 4)
        var rng: UInt64 = 0x517CC1B727220A95

        @inline(__always)
        func tpdfNoise() -> Double {
            rng = rng &* 6364136223846793005 &+ 1442695040888963407
            let u1 = Double((rng >> 33) & 0xFFFFFF) / Double(0x1000000)
            rng = rng &* 6364136223846793005 &+ 1442695040888963407
            let u2 = Double((rng >> 33) & 0xFFFFFF) / Double(0x1000000)
            return ((u1 + u2) - 1.0) * 1.15
        }

        let invW = 1.0 / Double(max(1, pw - 1))
        let invH = 1.0 / Double(max(1, ph - 1))

        for y in 0..<ph {
            let yn = Double(y) * invH
            let py = yn * fh
            // Smooth multi-stop sky gradient
            let u = max(0.0, min(1.0, yn / 0.82)) * 3.0
            let idx = min(2, Int(u))
            let frac = smootherstep(u - Double(idx))
            let s0 = stops[idx], s1 = stops[idx + 1]
            let baseR = s0.0 + (s1.0 - s0.0) * frac
            let baseG = s0.1 + (s1.1 - s0.1) * frac
            let baseB = s0.2 + (s1.2 - s0.2) * frac

            let gdy = (py - gCY) / gRY
            let mdy = py - moonCY
            let sdy = py - sunCY
            let rowOff = y * pw * 4

            for x in 0..<pw {
                let px = Double(x) * invW * fw
                var r = baseR, g = baseG, b = baseB

                // Smooth wide ambient sky glow (zero cutoff arc!)
                let gdx = (px - gCX) / gRX
                let gd = sqrt(gdx * gdx + gdy * gdy)
                if gd < 1.0 {
                    let a = smootherstep(1.0 - gd) * glowRGB.3
                    r += (glowRGB.0 - r) * a
                    g += (glowRGB.1 - g) * a
                    b += (glowRGB.2 - b) * a
                }

                // Ultra-smooth warm-to-cool moon halo
                if clearNight {
                    let mdx = px - moonCX
                    let md = sqrt(mdx * mdx + mdy * mdy) / haloR
                    if md < 1.0 {
                        let wInner = pow(smootherstep(1.0 - md), 2.35)
                        let wOuter = pow(smootherstep(1.0 - md), 1.45)
                        let aBlue = wOuter * 0.24
                        r += (0.38 - r) * aBlue
                        g += (0.66 - g) * aBlue
                        b += (0.98 - b) * aBlue
                        let aGold = wInner * 0.56
                        r += (1.00 - r) * aGold
                        g += (0.94 - g) * aGold
                        b += (0.72 - b) * aGold
                    }
                } else if clearDay {
                    let sdx = px - sunCX
                    let sd = sqrt(sdx * sdx + sdy * sdy) / sunHaloR
                    if sd < 1.0 {
                        let aSun = pow(smootherstep(1.0 - sd), 1.7) * 0.72
                        r += (1.00 - r) * aSun
                        g += (0.96 - g) * aSun
                        b += (0.80 - b) * aSun
                    }
                }

                // Hollywood-grade TPDF dithering kills 100% of 8-bit dark sky banding!
                let n = tpdfNoise()
                let off = rowOff + x * 4
                pixels[off + 0] = UInt8(max(0.0, min(255.0, r * 255.0 + n)))
                pixels[off + 1] = UInt8(max(0.0, min(255.0, g * 255.0 + n)))
                pixels[off + 2] = UInt8(max(0.0, min(255.0, b * 255.0 + n)))
            }
        }

        let cs = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        guard let provider = CGDataProvider(data: Data(pixels) as CFData),
              let img = CGImage(
                  width: pw, height: ph, bitsPerComponent: 8, bitsPerPixel: 32,
                  bytesPerRow: pw * 4, space: cs,
                  bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                  provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent
              ) else {
            return nil
        }
        cache[key] = img
        return img
    }
}

private struct ForestSkyBackdropView: View, Equatable {
    let isNight: Bool
    let isSnowy: Bool

    var body: some View {
        Canvas { ctx, size in
            let rect = CGRect(origin: .zero, size: size)
            if let cg = SkyDitherCache.skyImage(width: size.width, height: size.height, isNight: isNight, isSnowy: isSnowy) {
                ctx.draw(Image(decorative: cg, scale: 1.0, orientation: .up), in: rect)
            }
            if !isNight && !isSnowy {
                let sunR = max(30.0, min(size.width, size.height) * 0.056)
                let sunC = CGPoint(x: size.width * 0.76, y: size.height * 0.20)
                ctx.fill(Path(ellipseIn: CGRect(x: sunC.x - sunR, y: sunC.y - sunR, width: sunR * 2, height: sunR * 2)),
                         with: .radialGradient(Gradient(colors: [Color.white, Color(red: 1.00, green: 0.96, blue: 0.78)]), center: sunC, startRadius: 4, endRadius: sunR))
            }
        }
    }
}

private enum ForestCloudCache {
    private static var cache: [String: CGImage] = [:]

    @inline(__always)
    private static func smootherstep(_ x: Double) -> Double {
        let t = max(0.0, min(1.0, x))
        return t * t * t * (t * (t * 6.0 - 15.0) + 10.0)
    }

    static func puff(isNight: Bool, isSnowy: Bool) -> CGImage? {
        let key = "\(isNight ? 1 : 0)_\(isSnowy ? 1 : 0)"
        if let hit = cache[key] { return hit }
        if cache.count > 4 { cache.removeAll() }

        let cr: Double, cg: Double, cb: Double, ca: Double
        if !isNight && !isSnowy {
            cr = 1.00; cg = 1.00; cb = 1.00; ca = 0.32
        } else if isNight {
            cr = 0.13; cg = 0.17; cb = 0.24; ca = 0.58
        } else {
            cr = 0.88; cg = 0.92; cb = 0.96; ca = 0.44
        }

        // 512x256 computed in 64-bit Double + monochrome TPDF dithering (zero banding, zero rainbows!)
        let pw = 512, ph = 256
        var pixels = [UInt8](repeating: 0, count: pw * ph * 4)
        var rng: UInt64 = 0x9E3779B97F4A7C15

        @inline(__always)
        func tpdfNoise() -> Double {
            rng = rng &* 6364136223846793005 &+ 1442695040888963407
            let u1 = Double((rng >> 33) & 0xFFFFFF) / Double(0x1000000)
            rng = rng &* 6364136223846793005 &+ 1442695040888963407
            let u2 = Double((rng >> 33) & 0xFFFFFF) / Double(0x1000000)
            return ((u1 + u2) - 1.0) * 1.15
        }

        for y in 0..<ph {
            let dy = (Double(y) + 0.5) / Double(ph) * 2.0 - 1.0
            let row = y * pw * 4
            for x in 0..<pw {
                let dx = (Double(x) + 0.5) / Double(pw) * 2.0 - 1.0
                let d = sqrt(dx * dx + dy * dy)
                if d < 1.0 {
                    let s = smootherstep(1.0 - d)
                    let a = ca * (s * s * 0.55 + s * 0.45)
                    if a > 0.0005 {
                        let n = tpdfNoise()
                        let aOut = UInt8(max(0.0, min(255.0, (a * 255.0 + n).rounded())))
                        if aOut > 0 {
                            let aF = Double(aOut)
                            // Monochrome TPDF noise avoids rainbow chroma shift & guarantees premultiplied RGB <= A
                            let nC = n * 0.45
                            let off = row + x * 4
                            pixels[off + 0] = UInt8(max(0.0, min(aF, (cr * aF + nC).rounded())))
                            pixels[off + 1] = UInt8(max(0.0, min(aF, (cg * aF + nC).rounded())))
                            pixels[off + 2] = UInt8(max(0.0, min(aF, (cb * aF + nC).rounded())))
                            pixels[off + 3] = aOut
                        }
                    }
                }
            }
        }
        let cs = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        guard let provider = CGDataProvider(data: Data(pixels) as CFData),
              let img = CGImage(
                  width: pw, height: ph, bitsPerComponent: 8, bitsPerPixel: 32,
                  bytesPerRow: pw * 4, space: cs,
                  bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                  provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent
              ) else {
            return nil
        }
        cache[key] = img
        return img
    }
}

private struct ForestMoonView: View, Equatable {
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let moonR = max(30.0, min(w, h) * 0.058)
            let boxSz = moonR * 2.4
            Canvas { ctx, size in
                let moonC = CGPoint(x: size.width * 0.5, y: size.height * 0.5)
                ctx.drawLayer { layer in
                    layer.fill(Path(ellipseIn: CGRect(x: moonC.x - moonR, y: moonC.y - moonR, width: moonR * 2, height: moonR * 2)),
                               with: .radialGradient(Gradient(colors: [Color(red: 1.00, green: 0.97, blue: 0.76), Color(red: 0.99, green: 0.89, blue: 0.56)]),
                                                     center: CGPoint(x: moonC.x - moonR * 0.22, y: moonC.y - moonR * 0.16), startRadius: 2, endRadius: moonR * 1.15))
                    layer.blendMode = .destinationOut
                    layer.fill(Path(ellipseIn: CGRect(x: moonC.x - moonR * 0.50, y: moonC.y - moonR * 1.02, width: moonR * 1.88, height: moonR * 1.88)), with: .color(.black))
                }
            }
            .frame(width: boxSz, height: boxSz)
            .drawingGroup()
            .position(x: w * 0.76, y: h * 0.21)
        }
    }
}

private struct ForestFarTreesView: View, Equatable {
    let isNight: Bool
    let isSnowy: Bool

    var body: some View {
        Canvas { ctx, size in
            let w = size.width
            let h = size.height
            let horizonY = h * 0.72
            var backHill = Path()
            backHill.move(to: CGPoint(x: 0, y: h))
            backHill.addLine(to: CGPoint(x: 0, y: horizonY + h * 0.02))
            backHill.addQuadCurve(to: CGPoint(x: w * 0.50, y: horizonY - h * 0.02), control: CGPoint(x: w * 0.24, y: horizonY - h * 0.06))
            backHill.addQuadCurve(to: CGPoint(x: w, y: horizonY + h * 0.01), control: CGPoint(x: w * 0.78, y: horizonY + h * 0.04))
            backHill.addLine(to: CGPoint(x: w, y: h))
            backHill.closeSubpath()
            let hillColors: [Color] = isNight
                ? [Color(red: 0.020, green: 0.042, blue: 0.084), Color(red: 0.008, green: 0.018, blue: 0.042)]
                : [Color(red: 0.64, green: 0.78, blue: 0.90), Color(red: 0.48, green: 0.64, blue: 0.80)]
            ctx.fill(backHill, with: .linearGradient(Gradient(colors: hillColors), startPoint: CGPoint(x: w * 0.5, y: horizonY - h * 0.04), endPoint: CGPoint(x: w * 0.5, y: h)))

            let backTrees: [(Double, Double, Double)] = [
                (0.01, 0.705, 0.15), (0.045, 0.700, 0.19), (0.095, 0.695, 0.17), (0.135, 0.695, 0.21),
                (0.175, 0.690, 0.16), (0.220, 0.690, 0.18), (0.255, 0.692, 0.14), (0.295, 0.690, 0.16),
                (0.340, 0.692, 0.13), (0.375, 0.694, 0.11), (0.415, 0.696, 0.10), (0.455, 0.698, 0.11),
                (0.545, 0.700, 0.10), (0.585, 0.698, 0.11), (0.625, 0.696, 0.12), (0.660, 0.696, 0.14),
                (0.700, 0.695, 0.16), (0.745, 0.696, 0.19), (0.785, 0.698, 0.16), (0.830, 0.700, 0.22),
                (0.875, 0.702, 0.19), (0.915, 0.704, 0.21), (0.955, 0.706, 0.18), (0.990, 0.710, 0.15)
            ]
            let backCol: Color = isNight
                ? (isSnowy ? Color(red: 0.048, green: 0.070, blue: 0.106) : Color(red: 0.017, green: 0.036, blue: 0.074))
                : (isSnowy ? Color(red: 0.48, green: 0.59, blue: 0.67) : Color(red: 0.40, green: 0.54, blue: 0.65))
            for (fx, fy, fh) in backTrees {
                ForestLayout.drawSilhouettePine(ctx: ctx, baseX: CGFloat(fx) * w, baseY: CGFloat(fy) * h, height: CGFloat(fh) * h, width: CGFloat(fh) * h * 0.46, color: backCol, snowCap: false)
            }

            let farTrees: [(Double, Double, Double)] = [
                (0.015, 0.728, 0.17), (0.035, 0.722, 0.21), (0.062, 0.718, 0.25), (0.088, 0.714, 0.27),
                (0.118, 0.710, 0.22), (0.145, 0.704, 0.23), (0.175, 0.700, 0.19), (0.205, 0.695, 0.18),
                (0.235, 0.694, 0.15), (0.265, 0.692, 0.14), (0.298, 0.692, 0.13), (0.330, 0.692, 0.12),
                (0.365, 0.696, 0.105),
                (0.635, 0.702, 0.105), (0.670, 0.702, 0.13), (0.705, 0.703, 0.15), (0.740, 0.704, 0.18),
                (0.770, 0.708, 0.21), (0.802, 0.712, 0.24), (0.835, 0.716, 0.22), (0.868, 0.720, 0.29),
                (0.900, 0.722, 0.25), (0.932, 0.724, 0.23), (0.962, 0.728, 0.20), (0.988, 0.732, 0.17)
            ]
            let farCol: Color = isNight
                ? (isSnowy ? Color(red: 0.030, green: 0.046, blue: 0.074) : Color(red: 0.010, green: 0.023, blue: 0.050))
                : (isSnowy ? Color(red: 0.34, green: 0.46, blue: 0.55) : Color(red: 0.24, green: 0.39, blue: 0.49))
            for (fx, fy, fh) in farTrees {
                ForestLayout.drawSilhouettePine(ctx: ctx, baseX: CGFloat(fx) * w, baseY: CGFloat(fy) * h, height: CGFloat(fh) * h, width: CGFloat(fh) * h * 0.46, color: farCol, snowCap: !isNight)
            }
        }
    }
}

private struct ForestSidePinesView: View, Equatable {
    let isNight: Bool

    var body: some View {
        Canvas { ctx, size in
            let w = size.width
            let h = size.height
            let sideCol: Color = isNight ? Color(red: 0.008, green: 0.020, blue: 0.042) : Color(red: 0.10, green: 0.26, blue: 0.25)
            let sideTrees: [(Double, Double, Double)] = [
                (0.05, 0.83, 0.52), (0.14, 0.79, 0.36), (0.21, 0.77, 0.25),
                (0.79, 0.78, 0.26), (0.87, 0.81, 0.40), (0.96, 0.84, 0.55)
            ]
            for (fx, fy, fh) in sideTrees {
                ForestLayout.drawSilhouettePine(ctx: ctx, baseX: CGFloat(fx) * w, baseY: CGFloat(fy) * h, height: CGFloat(fh) * h, width: CGFloat(fh) * h * 0.48, color: sideCol, snowCap: !isNight)
            }
        }
    }
}

private struct ForestSnowdriftsView: View, Equatable {
    let isNight: Bool

    var body: some View {
        Canvas { ctx, size in
            let w = size.width
            let h = size.height
            var drift1 = Path()
            drift1.move(to: CGPoint(x: 0, y: h))
            drift1.addLine(to: CGPoint(x: 0, y: h * 0.77))
            drift1.addQuadCurve(to: CGPoint(x: w * 0.52, y: h * 0.76), control: CGPoint(x: w * 0.26, y: h * 0.71))
            drift1.addQuadCurve(to: CGPoint(x: w, y: h * 0.78), control: CGPoint(x: w * 0.78, y: h * 0.80))
            drift1.addLine(to: CGPoint(x: w, y: h))
            drift1.closeSubpath()
            let d1Colors: [Color] = isNight
                ? [Color(red: 0.28, green: 0.38, blue: 0.52), Color(red: 0.14, green: 0.22, blue: 0.34), Color(red: 0.07, green: 0.12, blue: 0.20)]
                : [Color(red: 0.86, green: 0.92, blue: 0.98), Color(red: 0.70, green: 0.82, blue: 0.93), Color(red: 0.54, green: 0.68, blue: 0.84)]
            ctx.fill(drift1, with: .linearGradient(Gradient(colors: d1Colors), startPoint: CGPoint(x: w * 0.5, y: h * 0.72), endPoint: CGPoint(x: w * 0.5, y: h)))

            var drift2 = Path()
            drift2.move(to: CGPoint(x: 0, y: h))
            drift2.addLine(to: CGPoint(x: 0, y: h * 0.83))
            drift2.addQuadCurve(to: CGPoint(x: w * 0.50, y: h * 0.86), control: CGPoint(x: w * 0.24, y: h * 0.80))
            drift2.addQuadCurve(to: CGPoint(x: w, y: h * 0.82), control: CGPoint(x: w * 0.78, y: h * 0.90))
            drift2.addLine(to: CGPoint(x: w, y: h))
            drift2.closeSubpath()
            let d2Colors: [Color] = isNight
                ? [Color(red: 0.48, green: 0.59, blue: 0.74), Color(red: 0.26, green: 0.36, blue: 0.50), Color(red: 0.13, green: 0.20, blue: 0.32)]
                : [Color(red: 0.97, green: 0.99, blue: 1.00), Color(red: 0.84, green: 0.91, blue: 0.97), Color(red: 0.66, green: 0.78, blue: 0.90)]
            ctx.fill(drift2, with: .linearGradient(Gradient(colors: d2Colors), startPoint: CGPoint(x: w * 0.5, y: h * 0.80), endPoint: CGPoint(x: w * 0.5, y: h)))
        }
    }
}

private struct ForestHeroTreeBodyView: View, Equatable {
    let isNight: Bool
    let showWarmGlow: Bool

    var body: some View {
        Canvas { ctx, size in
            let (cx, baseY, _, treeW, treeH) = ForestLayout.metrics(for: size)
            ctx.fill(Path(ellipseIn: CGRect(x: cx - treeW * 0.56, y: baseY - treeH * 0.03, width: treeW * 1.12, height: treeH * 0.11)),
                     with: .radialGradient(Gradient(colors: [Color(red: 0.04, green: 0.10, blue: 0.22).opacity(isNight ? 0.62 : 0.32), Color.clear]),
                                           center: CGPoint(x: cx, y: baseY + treeH * 0.02), startRadius: 10, endRadius: treeW * 0.56))
            if showWarmGlow {
                ctx.fill(Path(ellipseIn: CGRect(x: cx - treeW * 0.62, y: baseY - treeH * 0.05, width: treeW * 1.24, height: treeH * 0.17)),
                         with: .radialGradient(Gradient(colors: [
                            Color(red: 1.00, green: 0.76, blue: 0.36).opacity(0.26),
                            Color(red: 1.00, green: 0.36, blue: 0.32).opacity(0.11), Color.clear
                         ]), center: CGPoint(x: cx, y: baseY + treeH * 0.02), startRadius: 8, endRadius: treeW * 0.62))
            }

            let trunkW = treeW * 0.095
            ctx.fill(Path(roundedRect: CGRect(x: cx - trunkW * 0.5, y: baseY - treeH * 0.08, width: trunkW, height: treeH * 0.10), cornerRadius: 4),
                     with: .linearGradient(Gradient(colors: [Color(red: 0.34, green: 0.20, blue: 0.11), Color(red: 0.16, green: 0.09, blue: 0.05)]),
                                           startPoint: CGPoint(x: cx - trunkW * 0.5, y: baseY), endPoint: CGPoint(x: cx + trunkW * 0.5, y: baseY)))

            let tierCount = 8
            for i in 0..<tierCount {
                let f = Double(i) / Double(tierCount - 1)
                let tierBaseY = baseY - treeH * CGFloat(0.06 + f * 0.79)
                let tierTipY = tierBaseY - treeH * CGFloat(0.24 - f * 0.09)
                let halfW = treeW * CGFloat(0.50 * (1.0 - f * 0.78))
                let th = tierBaseY - tierTipY
                var tCtx = ctx
                tCtx.translateBy(x: cx, y: tierTipY)
                var p = Path()
                p.move(to: .zero)
                let steps = 7
                for j in 1...steps {
                    let u = CGFloat(j) / CGFloat(steps)
                    p.addQuadCurve(to: CGPoint(x: halfW * u, y: th * pow(u, 0.86) + (j % 2 == 0 ? 4.0 : -2.0)),
                                   control: CGPoint(x: halfW * (u - 0.08), y: th * pow(u, 0.86) - 6.0))
                }
                let scallops = max(4, 9 - i)
                for j in stride(from: scallops, through: 1, by: -1) {
                    let u1 = CGFloat(j) / CGFloat(scallops) * 2.0 - 1.0
                    let u0 = CGFloat(j - 1) / CGFloat(scallops) * 2.0 - 1.0
                    p.addQuadCurve(to: CGPoint(x: halfW * u0, y: th - (j % 2 == 0 ? 2 : 6)), control: CGPoint(x: halfW * (u0 + u1) * 0.5, y: th + th * 0.14))
                }
                for j in stride(from: steps - 1, through: 0, by: -1) {
                    let u = CGFloat(j) / CGFloat(steps)
                    p.addQuadCurve(to: CGPoint(x: -halfW * u, y: th * pow(u, 0.86) + (j % 2 == 0 ? 4.0 : -2.0)),
                                   control: CGPoint(x: -halfW * (u + 0.08), y: th * pow(u, 0.86) - 6.0))
                }
                p.closeSubpath()
                let topCol: Color = isNight ? (showWarmGlow ? Color(red: 0.13, green: 0.42, blue: 0.28) : Color(red: 0.08, green: 0.29, blue: 0.22)) : Color(red: 0.17, green: 0.54, blue: 0.34)
                let midCol: Color = isNight ? Color(red: 0.05, green: 0.22, blue: 0.17) : Color(red: 0.09, green: 0.38, blue: 0.24)
                let deepCol: Color = isNight ? Color(red: 0.02, green: 0.10, blue: 0.10) : Color(red: 0.04, green: 0.22, blue: 0.16)
                tCtx.fill(p, with: .linearGradient(Gradient(colors: [topCol, midCol, deepCol]), startPoint: CGPoint(x: -halfW * 0.42, y: 0), endPoint: CGPoint(x: halfW * 0.48, y: th + th * 0.14)))
            }
        }
    }
}

private enum GlowSpriteCache {
    private static var cache: [String: CGImage] = [:]

    @inline(__always)
    private static func smootherstep(_ x: Double) -> Double {
        let t = max(0.0, min(1.0, x))
        return t * t * t * (t * (t * 6.0 - 15.0) + 10.0)
    }

    static func radialGlow(r: Double, g: Double, b: Double, innerA: Double, midA: Double, midPos: Double = 0.42) -> CGImage? {
        let key = "\(Int((r * 255).rounded()))_\(Int((g * 255).rounded()))_\(Int((b * 255).rounded()))_\(Int((innerA * 100).rounded()))_\(Int((midA * 100).rounded()))"
        if let hit = cache[key] { return hit }
        let sz = 64
        var pixels = [UInt8](repeating: 0, count: sz * sz * 4)
        for y in 0..<sz {
            let dy = (Double(y) + 0.5) / Double(sz) * 2.0 - 1.0
            let row = y * sz * 4
            for x in 0..<sz {
                let dx = (Double(x) + 0.5) / Double(sz) * 2.0 - 1.0
                let d = sqrt(dx * dx + dy * dy)
                if d < 1.0 {
                    let a: Double
                    if d < midPos {
                        a = innerA + (midA - innerA) * smootherstep(d / midPos)
                    } else {
                        a = midA * (1.0 - smootherstep((d - midPos) / (1.0 - midPos)))
                    }
                    let aOut = UInt8(max(0.0, min(255.0, (a * 255.0).rounded())))
                    if aOut > 0 {
                        let aF = Double(aOut)
                        let off = row + x * 4
                        pixels[off + 0] = UInt8(max(0.0, min(aF, (r * aF).rounded())))
                        pixels[off + 1] = UInt8(max(0.0, min(aF, (g * aF).rounded())))
                        pixels[off + 2] = UInt8(max(0.0, min(aF, (b * aF).rounded())))
                        pixels[off + 3] = aOut
                    }
                }
            }
        }
        let cs = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        guard let provider = CGDataProvider(data: Data(pixels) as CFData),
              let img = CGImage(
                  width: sz, height: sz, bitsPerComponent: 8, bitsPerPixel: 32,
                  bytesPerRow: sz * 4, space: cs,
                  bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                  provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent
              ) else { return nil }
        cache[key] = img
        return img
    }

    static func starHalo() -> CGImage? {
        radialGlow(r: 0.92, g: 0.97, b: 1.0, innerA: 0.50, midA: 0.14, midPos: 0.45)
    }
}

private enum ForestTreeArtData {
    static let ornaments: [(Double, Double, Double, Color, OrnamentKind)] = [
        (-0.30,  0.13,  0.030, Color(red: 0.58, green: 0.24, blue: 0.88), .paintedStar),
        (-0.13,  0.11,  0.027, Color(red: 0.84, green: 0.87, blue: 0.92), .basket),
        ( 0.08,  0.14,  0.030, Color(red: 0.18, green: 0.52, blue: 0.94), .paintedStar),
        ( 0.27,  0.12,  0.028, Color(red: 0.94, green: 0.72, blue: 0.18), .pinecone),
        (-0.22,  0.25,  0.028, Color(red: 0.68, green: 0.36, blue: 0.20), .cottage),
        ( 0.01,  0.27,  0.031, Color(red: 0.86, green: 0.88, blue: 0.92), .reflector(inner: Color(red: 0.86, green: 0.12, blue: 0.58))),
        ( 0.20,  0.24,  0.026, Color(red: 0.66, green: 0.94, blue: 0.96), .icicle),
        (-0.16,  0.39,  0.026, Color(red: 0.10, green: 0.66, blue: 0.62), .pinecone),
        ( 0.04,  0.40,  0.027, Color(red: 0.96, green: 0.54, blue: 0.74), .paintedStar),
        ( 0.18,  0.37,  0.024, Color(red: 0.90, green: 0.14, blue: 0.14), .mushroom),
        (-0.12,  0.52,  0.024, Color(red: 0.98, green: 0.92, blue: 0.56), .icicle),
        ( 0.09,  0.54,  0.026, Color(red: 0.98, green: 0.50, blue: 0.12), .paintedStar),
        (-0.068, 0.665, 0.022, Color(red: 0.78, green: 0.48, blue: 0.88), .pinecone),
        ( 0.068, 0.665, 0.022, Color(red: 0.74, green: 0.08, blue: 0.24), .bauble),
        (-0.040, 0.785, 0.017, Color(red: 1.00, green: 0.38, blue: 0.42), .heart),
        ( 0.040, 0.785, 0.017, Color(red: 0.28, green: 0.78, blue: 1.00), .crystal),
        ( 0.0,   0.890, 0.0150, Color(red: 0.20, green: 0.80, blue: 0.42), .paintedStar)
    ]

    static let garlandArcs: [(CGFloat, CGFloat, CGFloat, Int)] = [
        (0.14, 0.33, 0.090, 8), (0.26, 0.27, 0.082, 7), (0.38, 0.22, 0.074, 6),
        (0.50, 0.17, 0.064, 5), (0.61, 0.125, 0.052, 4), (0.735, 0.080, 0.036, 3), (0.848, 0.072, 0.026, 2)
    ]

    static let garlandPaletteRGB: [(Double, Double, Double)] = [
        (1.00, 0.30, 0.28), (1.00, 0.84, 0.28),
        (0.36, 0.78, 1.00), (1.00, 0.46, 0.72), (0.44, 0.94, 0.62)
    ]

    static let garlandOverridesRGB: [Int: (Double, Double, Double)] = [
        0: (0.44, 0.94, 0.62), 2: (1.00, 0.30, 0.28),
        9: (0.36, 0.78, 1.00), 20: (0.36, 0.78, 1.00)
    ]
}

private struct ForestTreeOrnamentsView: View, Equatable {
    let isNight: Bool
    let showGarlands: Bool

    var body: some View {
        Canvas { ctx, size in
            let (cx, baseY, _, treeW, treeH) = ForestLayout.metrics(for: size)
            if showGarlands {
                let wireCol = Color(red: 0.98, green: 0.86, blue: 0.56).opacity(isNight ? 0.30 : 0.22)
                let wireStyle = StrokeStyle(lineWidth: max(0.85, treeW * 0.0030), lineCap: .round)
                for (yFrac, hwFrac, sagFrac, bulbCount) in ForestTreeArtData.garlandArcs {
                    let y0 = baseY - treeH * yFrac, hw = treeW * hwFrac
                    let p0 = CGPoint(x: cx - hw, y: y0), pc = CGPoint(x: cx, y: y0 + treeH * sagFrac), p1 = CGPoint(x: cx + hw, y: y0)
                    let startU = CGFloat(1.0) / CGFloat(bulbCount + 1), endU = CGFloat(bulbCount) / CGFloat(bulbCount + 1)
                    var wire = Path()
                    for sIdx in 0...16 {
                        let u = startU + (endU - startU) * (CGFloat(sIdx) / 16.0)
                        let bx = (1 - u) * (1 - u) * p0.x + 2 * (1 - u) * u * pc.x + u * u * p1.x
                        let by = (1 - u) * (1 - u) * p0.y + 2 * (1 - u) * u * pc.y + u * u * p1.y
                        if sIdx == 0 { wire.move(to: CGPoint(x: bx, y: by)) } else { wire.addLine(to: CGPoint(x: bx, y: by)) }
                    }
                    ctx.stroke(wire, with: .color(wireCol), style: wireStyle)
                }
            }
            for (ox, oy, rFrac, col, kind) in ForestTreeArtData.ornaments {
                drawOrnament(ctx: ctx, center: CGPoint(x: cx + CGFloat(ox) * treeW, y: baseY - CGFloat(oy) * treeH), radius: CGFloat(rFrac) * treeW, color: col, kind: kind, glowActive: showGarlands && isNight)
            }
        }
    }

    private func drawOrnamentThread(ctx: GraphicsContext, topY: CGFloat, centerX: CGFloat, radius: CGFloat) {
        let len = max(radius * 1.35, 8.0)
        var th = Path()
        th.move(to: CGPoint(x: centerX, y: topY))
        th.addLine(to: CGPoint(x: centerX, y: topY - len))
        ctx.stroke(th, with: .color(Color(red: 0.88, green: 0.82, blue: 0.66).opacity(0.68)), style: StrokeStyle(lineWidth: max(0.75, radius * 0.070), lineCap: .round))
    }

    private func drawOrnamentCap(ctx: GraphicsContext, x: CGFloat, topY: CGFloat, radius: CGFloat) {
        let cw = max(3.0, radius * 0.54)
        let ch = max(2.2, radius * 0.32)
        ctx.fill(Path(roundedRect: CGRect(x: x - cw * 0.5, y: topY, width: cw, height: ch), cornerRadius: 1.5),
                 with: .linearGradient(Gradient(colors: [Color(red: 0.98, green: 0.86, blue: 0.52), Color(red: 0.72, green: 0.56, blue: 0.24)]), startPoint: CGPoint(x: x - cw * 0.5, y: topY), endPoint: CGPoint(x: x + cw * 0.5, y: topY)))
    }

    private func drawOrnament(ctx: GraphicsContext, center: CGPoint, radius r: CGFloat, color: Color, kind: OrnamentKind, glowActive: Bool) {
        let sheen = 0.80
        if glowActive {
            let gr = r * 2.15
            ctx.fill(Path(ellipseIn: CGRect(x: center.x - gr, y: center.y - gr, width: gr * 2, height: gr * 2)),
                     with: .radialGradient(Gradient(colors: [color.opacity(0.24), Color.clear]), center: center, startRadius: r * 0.25, endRadius: gr))
        }
        switch kind {
        case .bauble:
            drawOrnamentThread(ctx: ctx, topY: center.y - r * 1.10, centerX: center.x, radius: r)
            ctx.fill(Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)),
                     with: .radialGradient(Gradient(colors: [Color.white.opacity(0.62), color, color.opacity(0.65)]), center: CGPoint(x: center.x - r * 0.32, y: center.y - r * 0.32), startRadius: r * 0.08, endRadius: r * 1.25))
            drawOrnamentCap(ctx: ctx, x: center.x, topY: center.y - r * 1.16, radius: r)
            ctx.fill(Path(ellipseIn: CGRect(x: center.x - r * 0.50, y: center.y - r * 0.52, width: r * 0.42, height: r * 0.34)), with: .color(Color.white.opacity(sheen)))
        case .paintedStar:
            drawOrnamentThread(ctx: ctx, topY: center.y - r * 1.10, centerX: center.x, radius: r)
            ctx.fill(Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)),
                     with: .radialGradient(Gradient(colors: [Color.white.opacity(0.55), color, color.opacity(0.62)]), center: CGPoint(x: center.x - r * 0.30, y: center.y - r * 0.32), startRadius: r * 0.08, endRadius: r * 1.25))
            var star = Path()
            for i in 0..<8 {
                let ang = Double(i) * .pi / 4.0 + 0.15
                let len = r * (i % 2 == 0 ? 0.58 : 0.34)
                star.move(to: CGPoint(x: center.x + r * 0.06, y: center.y + r * 0.04))
                star.addLine(to: CGPoint(x: center.x + r * 0.06 + CGFloat(cos(ang)) * len, y: center.y + r * 0.04 + CGFloat(sin(ang)) * len))
            }
            ctx.stroke(star, with: .color(Color(red: 0.96, green: 0.96, blue: 0.92).opacity(0.62)), style: StrokeStyle(lineWidth: max(0.85, r * 0.095), lineCap: .round))
            ctx.fill(Path(ellipseIn: CGRect(x: center.x + r * 0.06 - r * 0.11, y: center.y + r * 0.04 - r * 0.11, width: r * 0.22, height: r * 0.22)), with: .color(Color(red: 1.0, green: 0.92, blue: 0.72).opacity(0.82)))
            drawOrnamentCap(ctx: ctx, x: center.x, topY: center.y - r * 1.16, radius: r)
            ctx.fill(Path(ellipseIn: CGRect(x: center.x - r * 0.52, y: center.y - r * 0.56, width: r * 0.38, height: r * 0.28)), with: .color(Color.white.opacity(sheen * 0.90)))
        case .reflector(let inner):
            drawOrnamentThread(ctx: ctx, topY: center.y - r * 1.10, centerX: center.x, radius: r)
            ctx.fill(Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)),
                     with: .radialGradient(Gradient(colors: [Color.white, Color(red: 0.80, green: 0.83, blue: 0.88), Color(red: 0.44, green: 0.47, blue: 0.54)]), center: CGPoint(x: center.x - r * 0.25, y: center.y - r * 0.28), startRadius: r * 0.1, endRadius: r * 1.2))
            let cr = r * 0.62
            ctx.fill(Path(ellipseIn: CGRect(x: center.x - cr, y: center.y - cr, width: cr * 2, height: cr * 2)),
                     with: .radialGradient(Gradient(colors: [inner.opacity(0.95), Color(red: 0.36, green: 0.04, blue: 0.16), inner.opacity(0.75)]), center: center, startRadius: r * 0.04, endRadius: cr))
            var rays = Path()
            for i in 0..<12 {
                let ang = Double(i) * .pi / 6.0
                rays.move(to: CGPoint(x: center.x + CGFloat(cos(ang)) * r * 0.16, y: center.y + CGFloat(sin(ang)) * r * 0.16))
                rays.addLine(to: CGPoint(x: center.x + CGFloat(cos(ang)) * cr * 0.96, y: center.y + CGFloat(sin(ang)) * cr * 0.96))
            }
            ctx.stroke(rays, with: .color(Color.white.opacity(0.42)), style: StrokeStyle(lineWidth: max(0.6, r * 0.055), lineCap: .round))
            ctx.fill(Path(ellipseIn: CGRect(x: center.x - r * 0.17, y: center.y - r * 0.17, width: r * 0.34, height: r * 0.34)), with: .radialGradient(Gradient(colors: [Color.white.opacity(0.92), inner]), center: center, startRadius: 1, endRadius: r * 0.18))
            drawOrnamentCap(ctx: ctx, x: center.x, topY: center.y - r * 1.16, radius: r)
        case .pinecone:
            let h = r * 2.50, topY = center.y - h * 0.42
            drawOrnamentThread(ctx: ctx, topY: topY - r * 0.10, centerX: center.x, radius: r)
            var cone = Path()
            cone.move(to: CGPoint(x: center.x, y: topY))
            cone.addCurve(to: CGPoint(x: center.x, y: topY + h), control1: CGPoint(x: center.x + r * 1.05, y: topY + h * 0.16), control2: CGPoint(x: center.x + r * 0.62, y: topY + h * 0.78))
            cone.addCurve(to: CGPoint(x: center.x, y: topY), control1: CGPoint(x: center.x - r * 0.62, y: topY + h * 0.78), control2: CGPoint(x: center.x - r * 1.05, y: topY + h * 0.16))
            cone.closeSubpath()
            ctx.fill(cone, with: .linearGradient(Gradient(colors: [Color.white.opacity(0.76), color, color.opacity(0.55)]), startPoint: CGPoint(x: center.x - r * 0.6, y: topY), endPoint: CGPoint(x: center.x + r * 0.6, y: topY + h)))
            ctx.fill(Path(ellipseIn: CGRect(x: center.x - r * 0.34, y: topY + h * 0.16, width: r * 0.26, height: h * 0.34)), with: .color(Color.white.opacity(sheen * 0.62)))
            drawOrnamentCap(ctx: ctx, x: center.x, topY: topY - r * 0.16, radius: r * 0.85)
        case .icicle:
            let h = r * 2.95, topY = center.y - h * 0.34
            drawOrnamentThread(ctx: ctx, topY: topY - r * 0.08, centerX: center.x, radius: r)
            var ic = Path()
            ic.move(to: CGPoint(x: center.x - r * 0.44, y: topY + h * 0.05))
            ic.addQuadCurve(to: CGPoint(x: center.x, y: topY + h), control: CGPoint(x: center.x - r * 0.38, y: topY + h * 0.58))
            ic.addQuadCurve(to: CGPoint(x: center.x + r * 0.44, y: topY + h * 0.05), control: CGPoint(x: center.x + r * 0.38, y: topY + h * 0.58))
            ic.closeSubpath()
            ctx.fill(ic, with: .linearGradient(Gradient(colors: [Color.white.opacity(0.86), color, Color.white.opacity(0.52)]), startPoint: CGPoint(x: center.x - r * 0.3, y: topY), endPoint: CGPoint(x: center.x + r * 0.3, y: topY + h)))
            var twist = Path()
            for k in 0..<5 {
                let fy = CGFloat(k + 1) / 6.0
                let tw = r * 0.34 * (1.0 - fy * 0.85)
                twist.move(to: CGPoint(x: center.x - tw, y: topY + h * fy - r * 0.06))
                twist.addLine(to: CGPoint(x: center.x + tw, y: topY + h * fy + r * 0.10))
            }
            ctx.stroke(twist, with: .color(Color.white.opacity(0.55)), style: StrokeStyle(lineWidth: max(0.65, r * 0.07), lineCap: .round))
            drawOrnamentCap(ctx: ctx, x: center.x, topY: topY - r * 0.12, radius: r * 0.78)
        case .cottage:
            let cw = r * 1.85, ch = r * 1.15, wallTop = center.y - ch * 0.22, roofPeak = wallTop - r * 0.90
            drawOrnamentThread(ctx: ctx, topY: roofPeak - r * 0.14, centerX: center.x, radius: r)
            ctx.fill(Path(roundedRect: CGRect(x: center.x - cw * 0.5, y: wallTop, width: cw, height: ch), cornerRadius: max(1.5, r * 0.14)),
                     with: .linearGradient(Gradient(colors: [color, color.opacity(0.65)]), startPoint: CGPoint(x: center.x - cw * 0.5, y: wallTop), endPoint: CGPoint(x: center.x + cw * 0.5, y: wallTop + ch)))
            ctx.fill(Path(CGRect(x: center.x + cw * 0.22, y: roofPeak + r * 0.12, width: r * 0.26, height: r * 0.48)), with: .color(Color(red: 0.56, green: 0.20, blue: 0.16)))
            var roof = Path()
            roof.move(to: CGPoint(x: center.x, y: roofPeak))
            roof.addLine(to: CGPoint(x: center.x + cw * 0.62, y: wallTop + r * 0.12))
            roof.addLine(to: CGPoint(x: center.x - cw * 0.62, y: wallTop + r * 0.12))
            roof.closeSubpath()
            ctx.fill(roof, with: .linearGradient(Gradient(colors: [Color.white, Color(red: 0.80, green: 0.84, blue: 0.90)]), startPoint: CGPoint(x: center.x, y: roofPeak), endPoint: CGPoint(x: center.x, y: wallTop + r * 0.12)))
            let winSz = r * 0.48, winRect = CGRect(x: center.x - winSz * 0.5, y: wallTop + ch * 0.28, width: winSz, height: winSz)
            ctx.fill(Path(roundedRect: winRect, cornerRadius: 1.0), with: .color(Color(red: 1.00, green: 0.86, blue: 0.42)))
            ctx.stroke(Path { p in
                p.move(to: CGPoint(x: center.x, y: winRect.minY)); p.addLine(to: CGPoint(x: center.x, y: winRect.maxY))
                p.move(to: CGPoint(x: winRect.minX, y: winRect.midY)); p.addLine(to: CGPoint(x: winRect.maxX, y: winRect.midY))
            }, with: .color(color.opacity(0.65)), lineWidth: max(0.6, r * 0.05))
            drawOrnamentCap(ctx: ctx, x: center.x, topY: roofPeak - r * 0.18, radius: r * 0.72)
        case .basket:
            let bw = r * 1.88, bh = r * 1.08, rimY = center.y - bh * 0.20
            drawOrnamentThread(ctx: ctx, topY: rimY - r * 0.86, centerX: center.x, radius: r)
            var arch = Path()
            arch.move(to: CGPoint(x: center.x - bw * 0.36, y: rimY))
            arch.addQuadCurve(to: CGPoint(x: center.x + bw * 0.36, y: rimY), control: CGPoint(x: center.x, y: rimY - r * 1.08))
            ctx.stroke(arch, with: .color(Color(red: 0.86, green: 0.89, blue: 0.94)), style: StrokeStyle(lineWidth: max(1.3, r * 0.15), lineCap: .round))
            for (bxOff, byOff) in [(-r * 0.32, -r * 0.10), (0.0, -r * 0.18), (r * 0.32, -r * 0.10)] {
                let br = r * 0.27
                ctx.fill(Path(ellipseIn: CGRect(x: center.x + bxOff - br, y: rimY + byOff - br, width: br * 2, height: br * 2)),
                         with: .radialGradient(Gradient(colors: [Color(red: 1.0, green: 0.44, blue: 0.48), Color(red: 0.78, green: 0.08, blue: 0.16)]), center: CGPoint(x: center.x + bxOff - br * 0.3, y: rimY + byOff - br * 0.3), startRadius: 1, endRadius: br * 1.2))
            }
            var body = Path()
            body.move(to: CGPoint(x: center.x - bw * 0.50, y: rimY))
            body.addLine(to: CGPoint(x: center.x + bw * 0.50, y: rimY))
            body.addLine(to: CGPoint(x: center.x + bw * 0.34, y: rimY + bh))
            body.addLine(to: CGPoint(x: center.x - bw * 0.34, y: rimY + bh))
            body.closeSubpath()
            ctx.fill(body, with: .linearGradient(Gradient(colors: [Color.white.opacity(0.92), Color(red: 0.76, green: 0.80, blue: 0.86), Color(red: 0.48, green: 0.52, blue: 0.58)]), startPoint: CGPoint(x: center.x - bw * 0.5, y: rimY), endPoint: CGPoint(x: center.x + bw * 0.5, y: rimY + bh)))
            var weave = Path()
            for rIdx in 1...2 {
                let fy = CGFloat(rIdx) / 3.0, hw = bw * (0.50 - 0.16 * fy)
                weave.move(to: CGPoint(x: center.x - hw, y: rimY + bh * fy))
                weave.addLine(to: CGPoint(x: center.x + hw, y: rimY + bh * fy))
            }
            ctx.stroke(weave, with: .color(Color.white.opacity(0.55)), lineWidth: max(0.7, r * 0.07))
            drawOrnamentCap(ctx: ctx, x: center.x, topY: rimY - r * 0.88, radius: r * 0.65)
        case .mushroom:
            let capTop = center.y - r * 0.88
            drawOrnamentThread(ctx: ctx, topY: capTop - r * 0.10, centerX: center.x, radius: r)
            ctx.fill(Path(roundedRect: CGRect(x: center.x - r * 0.28, y: center.y - r * 0.10, width: r * 0.56, height: r * 1.12), cornerRadius: r * 0.22),
                     with: .linearGradient(Gradient(colors: [Color(red: 0.99, green: 0.96, blue: 0.88), Color(red: 0.82, green: 0.76, blue: 0.64)]), startPoint: CGPoint(x: center.x - r * 0.28, y: center.y), endPoint: CGPoint(x: center.x + r * 0.28, y: center.y)))
            var cap = Path()
            cap.move(to: CGPoint(x: center.x - r * 0.96, y: center.y + r * 0.08))
            cap.addQuadCurve(to: CGPoint(x: center.x, y: capTop), control: CGPoint(x: center.x - r * 0.78, y: capTop - r * 0.04))
            cap.addQuadCurve(to: CGPoint(x: center.x + r * 0.96, y: center.y + r * 0.08), control: CGPoint(x: center.x + r * 0.78, y: capTop - r * 0.04))
            cap.addQuadCurve(to: CGPoint(x: center.x - r * 0.96, y: center.y + r * 0.08), control: CGPoint(x: center.x, y: center.y + r * 0.26))
            cap.closeSubpath()
            ctx.fill(cap, with: .radialGradient(Gradient(colors: [Color(red: 1.0, green: 0.42, blue: 0.42), color, Color(red: 0.56, green: 0.05, blue: 0.09)]), center: CGPoint(x: center.x - r * 0.24, y: capTop + r * 0.30), startRadius: r * 0.08, endRadius: r * 1.25))
            for (dx, dy, dr) in [(-0.46, -0.22, 0.14), (0.04, -0.46, 0.16), (0.48, -0.18, 0.13), (-0.16, -0.06, 0.11), (0.28, -0.46, 0.10)] {
                let pr = r * CGFloat(dr)
                ctx.fill(Path(ellipseIn: CGRect(x: center.x + r * CGFloat(dx) - pr, y: center.y + r * CGFloat(dy) - pr, width: pr * 2, height: pr * 2)), with: .color(Color.white.opacity(0.92)))
            }
            drawOrnamentCap(ctx: ctx, x: center.x, topY: capTop - r * 0.18, radius: r * 0.65)
        case .bell:
            let bTop = center.y - r * 0.92, bBot = center.y + r * 0.88
            drawOrnamentThread(ctx: ctx, topY: bTop - r * 0.08, centerX: center.x, radius: r)
            ctx.fill(Path(ellipseIn: CGRect(x: center.x - r * 0.20, y: bBot - r * 0.12, width: r * 0.40, height: r * 0.36)), with: .color(Color(red: 0.76, green: 0.52, blue: 0.14)))
            var bell = Path()
            bell.move(to: CGPoint(x: center.x - r * 0.44, y: bTop + r * 0.22))
            bell.addQuadCurve(to: CGPoint(x: center.x, y: bTop), control: CGPoint(x: center.x - r * 0.34, y: bTop))
            bell.addQuadCurve(to: CGPoint(x: center.x + r * 0.44, y: bTop + r * 0.22), control: CGPoint(x: center.x + r * 0.34, y: bTop))
            bell.addCurve(to: CGPoint(x: center.x + r * 0.92, y: bBot), control1: CGPoint(x: center.x + r * 0.50, y: bTop + r * 0.92), control2: CGPoint(x: center.x + r * 0.88, y: bBot - r * 0.30))
            bell.addQuadCurve(to: CGPoint(x: center.x - r * 0.92, y: bBot), control: CGPoint(x: center.x, y: bBot + r * 0.24))
            bell.addCurve(to: CGPoint(x: center.x - r * 0.44, y: bTop + r * 0.22), control1: CGPoint(x: center.x - r * 0.88, y: bBot - r * 0.30), control2: CGPoint(x: center.x - r * 0.50, y: bTop + r * 0.92))
            bell.closeSubpath()
            ctx.fill(bell, with: .linearGradient(Gradient(colors: [Color(red: 1.00, green: 0.95, blue: 0.68), color, Color(red: 0.72, green: 0.48, blue: 0.10)]), startPoint: CGPoint(x: center.x - r * 0.7, y: bTop), endPoint: CGPoint(x: center.x + r * 0.8, y: bBot)))
            drawOrnamentCap(ctx: ctx, x: center.x, topY: bTop - r * 0.20, radius: r * 0.68)
        case .heart:
            let hTop = center.y - r * 0.76
            drawOrnamentThread(ctx: ctx, topY: hTop - r * 0.08, centerX: center.x, radius: r)
            var hp = Path()
            hp.move(to: CGPoint(x: center.x, y: center.y + r * 0.96))
            hp.addCurve(to: CGPoint(x: center.x - r * 0.96, y: center.y - r * 0.20), control1: CGPoint(x: center.x - r * 0.42, y: center.y + r * 0.58), control2: CGPoint(x: center.x - r * 0.98, y: center.y + r * 0.22))
            hp.addCurve(to: CGPoint(x: center.x, y: center.y - r * 0.42), control1: CGPoint(x: center.x - r * 0.96, y: center.y - r * 0.90), control2: CGPoint(x: center.x - r * 0.18, y: center.y - r * 0.92))
            hp.addCurve(to: CGPoint(x: center.x + r * 0.96, y: center.y - r * 0.20), control1: CGPoint(x: center.x + r * 0.18, y: center.y - r * 0.92), control2: CGPoint(x: center.x + r * 0.96, y: center.y - r * 0.90))
            hp.addCurve(to: CGPoint(x: center.x, y: center.y + r * 0.96), control1: CGPoint(x: center.x + r * 0.98, y: center.y + r * 0.22), control2: CGPoint(x: center.x + r * 0.42, y: center.y + r * 0.58))
            hp.closeSubpath()
            ctx.fill(hp, with: .radialGradient(Gradient(colors: [Color.white.opacity(0.58), color, Color(red: 0.48, green: 0.04, blue: 0.10)]), center: CGPoint(x: center.x - r * 0.30, y: center.y - r * 0.32), startRadius: r * 0.06, endRadius: r * 1.25))
            drawOrnamentCap(ctx: ctx, x: center.x, topY: hTop - r * 0.10, radius: r * 0.62)
        case .crystal:
            let cTop = center.y - r * 1.04, cBot = center.y + r * 1.12
            drawOrnamentThread(ctx: ctx, topY: cTop - r * 0.08, centerX: center.x, radius: r)
            var dp = Path()
            dp.move(to: CGPoint(x: center.x, y: cTop))
            dp.addLine(to: CGPoint(x: center.x + r * 0.72, y: center.y))
            dp.addLine(to: CGPoint(x: center.x, y: cBot))
            dp.addLine(to: CGPoint(x: center.x - r * 0.72, y: center.y))
            dp.closeSubpath()
            ctx.fill(dp, with: .linearGradient(Gradient(colors: [Color.white.opacity(0.92), color, Color(red: 0.14, green: 0.40, blue: 0.72)]), startPoint: CGPoint(x: center.x - r * 0.5, y: cTop), endPoint: CGPoint(x: center.x + r * 0.6, y: cBot)))
            var facets = Path()
            facets.move(to: CGPoint(x: center.x, y: cTop)); facets.addLine(to: CGPoint(x: center.x, y: cBot))
            facets.move(to: CGPoint(x: center.x - r * 0.72, y: center.y)); facets.addLine(to: CGPoint(x: center.x + r * 0.72, y: center.y))
            ctx.stroke(facets, with: .color(Color.white.opacity(0.55)), style: StrokeStyle(lineWidth: max(0.65, r * 0.065)))
            drawOrnamentCap(ctx: ctx, x: center.x, topY: cTop - r * 0.16, radius: r * 0.64)
        }
    }


}

// MARK: - Main Scene View (true VSync 60 fps!)

struct ForestSceneView: View {
    @ObservedObject var mgr: HolidayForestController
    var paused: Bool = false

    private static let allFlakes: [SeededFlake] = {
        var arr: [SeededFlake] = []
        var s: UInt64 = 20261222
        func next() -> Double {
            s = s &* 6364136223846793005 &+ 1442695040888963407
            return Double((s >> 33) & 0xFFFFFF) / Double(0x1000000)
        }
        for i in 0..<500 {
            let layer = (i % 3)
            let speed = layer == 0 ? (0.022 + next() * 0.016) : (layer == 1 ? (0.040 + next() * 0.025) : (0.068 + next() * 0.036))
            let radius = layer == 0 ? (1.1 + next() * 1.1) : (layer == 1 ? (1.9 + next() * 1.5) : (2.9 + next() * 2.2))
            let alpha = layer == 0 ? (0.34 + next() * 0.25) : (layer == 1 ? (0.52 + next() * 0.28) : (0.72 + next() * 0.24))
            arr.append(SeededFlake(x0: next(), y0: next(), speed: speed, swayAmp: 0.008 + next() * 0.018, swayFreq: 0.45 + next() * 0.85, phase: next() * .pi * 2.0, radius: radius, alpha: alpha, layer: layer))
        }
        return arr
    }()

    private static let skyStars: [SkyStar] = {
        var arr: [SkyStar] = []
        var s: UInt64 = 99887766
        func next() -> Double {
            s = s &* 6364136223846793005 &+ 1442695040888963407
            return Double((s >> 33) & 0xFFFFFF) / Double(0x1000000)
        }
        for _ in 0..<125 {
            arr.append(SkyStar(x: next(), y: next() * 0.62, radius: 0.8 + next() * 1.9, phase: next() * .pi * 2.0, speed: 0.9 + next() * 2.0))
        }
        arr.removeAll { $0.x >= 0.498 && $0.x <= 0.536 && $0.y >= 0.132 && $0.y <= 0.180 }
        let nearIdx = arr.indices.filter { arr[$0].x >= 0.540 && arr[$0].x <= 0.595 && arr[$0].y >= 0.145 && arr[$0].y <= 0.230 }
        var bestPair: (Int, Int)? = nil
        var bestDist = 1.0
        for a in 0..<nearIdx.count {
            for b in (a + 1)..<nearIdx.count {
                let i = nearIdx[a], j = nearIdx[b]
                let d = hypot(arr[i].x - arr[j].x, arr[i].y - arr[j].y)
                if d < bestDist { bestDist = d; bestPair = (i, j) }
            }
        }
        if let (i, j) = bestPair, bestDist < 0.025 {
            var dx = arr[j].x - arr[i].x
            var dy = arr[j].y - arr[i].y
            let len = max(0.0001, hypot(dx, dy))
            dx /= len; dy /= len
            arr[i] = SkyStar(x: arr[i].x - dx * 0.009, y: arr[i].y - dy * 0.009, radius: arr[i].radius, phase: arr[i].phase, speed: arr[i].speed)
            arr[j] = SkyStar(x: arr[j].x + dx * 0.009, y: arr[j].y + dy * 0.009, radius: arr[j].radius, phase: arr[j].phase, speed: arr[j].speed)
        }
        return arr
    }()


    var body: some View {
        let isNight = mgr.isNight
        let isSnowy = mgr.showSnow
        let showGarlands = mgr.showGarlands
        let showStar = mgr.showRedStar

        ZStack {
            ForestSkyBackdropView(isNight: isNight, isSnowy: isSnowy).equatable()
            if isNight && !isSnowy {
                starsTimelineLayer
                ForestMoonView().equatable()
                skyDynamicTimelineLayer(isNight: isNight, isSnowy: isSnowy)
            } else {
                cloudsTimelineLayer(isNight: isNight, isSnowy: isSnowy)
            }
            ForestFarTreesView(isNight: isNight, isSnowy: isSnowy).equatable().drawingGroup()
            distantAnimalTimelineLayer(isNight: isNight)
            ForestSidePinesView(isNight: isNight).equatable().drawingGroup()
            ufoAndDistantOwlTimelineLayer(isNight: isNight, isSnowy: isSnowy)
            ForestSnowdriftsView(isNight: isNight).equatable().drawingGroup()
            behindTreeTimelineLayer(isNight: isNight, isSnowy: isSnowy)
            ForestHeroTreeBodyView(isNight: isNight, showWarmGlow: showGarlands && isNight).equatable().drawingGroup()
            ForestTreeOrnamentsView(isNight: isNight, showGarlands: showGarlands).equatable().drawingGroup()
            foregroundTimelineLayer(isNight: isNight, isSnowy: isSnowy, showGarlands: showGarlands, showStar: showStar)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
        .ignoresSafeArea()
    }

    private var starsTimelineLayer: some View {
        TimelineView(.animation(paused: paused)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            Canvas { ctx, size in drawTwinklingStars(ctx: ctx, size: size, t: t) }
        }
    }

    @ViewBuilder
    private func skyDynamicTimelineLayer(isNight: Bool, isSnowy: Bool) -> some View {
        if (mgr.heroesEnabled && mgr.activeSkyMover != nil) || (mgr.shootingStarsEnabled && mgr.activeShootingStar != nil) {
            TimelineView(.animation(paused: paused)) { context in
                let t = context.date.timeIntervalSinceReferenceDate
                Canvas { ctx, size in drawSkyDynamicOverlay(ctx: ctx, size: size, t: t, isNight: isNight, isSnowy: isSnowy) }
            }
        }
    }

    private func cloudsTimelineLayer(isNight: Bool, isSnowy: Bool) -> some View {
        TimelineView(.animation(paused: paused)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            Canvas { ctx, size in drawCachedCloudBank(ctx: ctx, size: size, t: t, isNight: isNight, isSnowy: isSnowy) }
        }
    }

    @ViewBuilder
    private func distantAnimalTimelineLayer(isNight: Bool) -> some View {
        if isNight && mgr.heroesEnabled && mgr.activeDistantAnimal != nil {
            TimelineView(.animation(paused: paused)) { context in
                let t = context.date.timeIntervalSinceReferenceDate
                Canvas { ctx, size in
                    if let dist = mgr.activeDistantAnimal {
                        let elapsed = t - dist.startTime.timeIntervalSinceReferenceDate
                        if elapsed >= 0 && elapsed < dist.duration {
                            ForestStory.drawDistantAnimalVisit(ctx: ctx, size: size, visit: dist, elapsed: elapsed, isNight: isNight)
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func ufoAndDistantOwlTimelineLayer(isNight: Bool, isSnowy: Bool) -> some View {
        if isNight && !isSnowy && mgr.heroesEnabled && (mgr.activeUFO != nil || mgr.activeDistantOwl != nil) {
            TimelineView(.animation(paused: paused)) { context in
                let t = context.date.timeIntervalSinceReferenceDate
                Canvas { ctx, size in
                    if let ufo = mgr.activeUFO {
                        let elapsed = t - ufo.startTime.timeIntervalSinceReferenceDate
                        if elapsed >= 0 && elapsed < ufo.duration {
                            ForestStory.drawUFOVisit(ctx: ctx, size: size, ufo: ufo, elapsed: elapsed, t: t, isNight: isNight)
                        }
                    }
                    if let dOwl = mgr.activeDistantOwl {
                        let elapsed = t - dOwl.startTime.timeIntervalSinceReferenceDate
                        if elapsed >= 0 && elapsed < dOwl.duration {
                            ForestStory.drawOwlVisit(ctx: ctx, owl: dOwl, elapsed: elapsed, size: size, treeCX: 0, treeBaseY: 0, treeW: 0, treeH: 0)
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func behindTreeTimelineLayer(isNight: Bool, isSnowy: Bool) -> some View {
        if isSnowy || (mgr.heroesEnabled && mgr.activeScene?.actor == .hareFamily && isNight && !isSnowy) {
            TimelineView(.animation(paused: paused)) { context in
                let t = context.date.timeIntervalSinceReferenceDate
                Canvas { ctx, size in
                    if isSnowy { drawSnowLayer(ctx: ctx, size: size, t: t, targetLayer: 0) }
                    if mgr.heroesEnabled, let scene = mgr.activeScene {
                        let (cx, baseY, _, treeW, treeH) = ForestLayout.metrics(for: size)
                        let elapsed = t - scene.startTime.timeIntervalSinceReferenceDate
                        if elapsed >= 0 && elapsed < scene.duration {
                            ForestStory.drawActiveStoryScene(ctx: ctx, mgr: mgr, scene: scene, layer: .behindHeroTree, elapsed: elapsed, size: size, treeCX: cx, treeBaseY: baseY, treeW: treeW, treeH: treeH, t: t, isNight: isNight)
                        }
                    }
                }
            }
        }
    }

    private func foregroundTimelineLayer(isNight: Bool, isSnowy: Bool, showGarlands: Bool, showStar: Bool) -> some View {
        TimelineView(.animation(paused: paused)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            Canvas { ctx, size in
                drawForegroundLayer(ctx: ctx, size: size, t: t, isNight: isNight, isSnowy: isSnowy, showGarlands: showGarlands, showStar: showStar)
            }
        }
    }

    private func windGust(_ t: TimeInterval, xFrac: Double) -> Double {
        let delay = xFrac * 1.65
        let envelope = 0.62 + 0.38 * sin(t * 0.24 - xFrac * 0.9)
        return (sin(t * 0.62 - delay) * 0.58 + sin(t * 1.28 - delay * 1.15 + 0.7) * 0.29 + sin(t * 2.35 - delay * 1.4 + 1.6) * 0.13) * envelope
    }

    private func drawTwinklingStars(ctx: GraphicsContext, size: CGSize, t: TimeInterval) {
        let w = size.width, h = size.height
        let haloImg = GlowSpriteCache.starHalo().map { ctx.resolve(Image(decorative: $0, scale: 1.0, orientation: .up)) }
        var buckets = [Path(), Path(), Path()]
        for st in Self.skyStars {
            let tw = 0.62 + 0.38 * pow(0.5 + 0.5 * sin(t * (st.speed * 0.65) + st.phase), 1.35)
            let sx = CGFloat(st.x) * w, sy = CGFloat(st.y) * h
            let r = CGFloat(st.radius) * CGFloat(0.92 + tw * 0.36)
            if st.radius > 1.8, let halo = haloImg {
                var gCtx = ctx; gCtx.opacity = tw; let hr = r * 3.0
                gCtx.draw(halo, in: CGRect(x: sx - hr, y: sy - hr, width: hr * 2.0, height: hr * 2.0))
            }
            buckets[tw < 0.74 ? 0 : (tw < 0.88 ? 1 : 2)].addEllipse(in: CGRect(x: sx - r, y: sy - r, width: r * 2, height: r * 2))
        }
        let starCol = Color(red: 0.98, green: 0.99, blue: 1.0)
        let bucketAlphas = [0.66, 0.80, 0.96]
        for i in 0..<3 where !buckets[i].isEmpty { ctx.fill(buckets[i], with: .color(starCol.opacity(bucketAlphas[i]))) }
    }

    private func drawSkyDynamicOverlay(ctx: GraphicsContext, size: CGSize, t: TimeInterval, isNight: Bool, isSnowy: Bool) {
        if isNight && !isSnowy {
            if mgr.heroesEnabled, let mover = mgr.activeSkyMover {
                let elapsed = t - mover.startTime.timeIntervalSinceReferenceDate
                if elapsed >= 0 && elapsed < mover.duration { drawSkyMover(ctx: ctx, size: size, mover: mover, elapsed: elapsed) }
            }
            if mgr.shootingStarsEnabled, let star = mgr.activeShootingStar {
                let elapsed = t - star.startTime.timeIntervalSinceReferenceDate
                if elapsed >= 0 && elapsed < star.duration { drawShootingStar(ctx: ctx, size: size, visit: star, elapsed: elapsed) }
            }
        } else {
            drawCachedCloudBank(ctx: ctx, size: size, t: t, isNight: isNight, isSnowy: isSnowy)
        }
    }

    private func drawForegroundLayer(ctx: GraphicsContext, size: CGSize, t: TimeInterval, isNight: Bool, isSnowy: Bool, showGarlands: Bool, showStar: Bool) {
        let (cx, baseY, topY, treeW, treeH) = ForestLayout.metrics(for: size)
        if showGarlands { drawGarlandBulbs(ctx: ctx, cx: cx, baseY: baseY, treeW: treeW, treeH: treeH, t: t, isNight: isNight) }
        if showStar { drawRedStar(ctx: ctx, center: CGPoint(x: cx, y: topY - treeH * 0.008), radius: treeW * 0.096, t: t, isNight: isNight) }
        if mgr.heroesEnabled {
            if isNight && !isSnowy, let owl = mgr.activeOwl {
                let elapsed = t - owl.startTime.timeIntervalSinceReferenceDate
                if elapsed >= 0 && elapsed < owl.duration {
                    ForestStory.drawOwlVisit(ctx: ctx, owl: owl, elapsed: elapsed, size: size, treeCX: cx, treeBaseY: baseY, treeW: treeW, treeH: treeH)
                }
            }
            ForestStory.drawGiftPileAndScene(ctx: ctx, mgr: mgr, size: size, treeCX: cx, treeBaseY: baseY, treeW: treeW, treeH: treeH, t: t, isNight: isNight)
        }
        if isSnowy {
            drawSnowLayer(ctx: ctx, size: size, t: t, targetLayer: 1)
            drawSnowLayer(ctx: ctx, size: size, t: t, targetLayer: 2)
        }
    }

    private func drawSkyMover(ctx: GraphicsContext, size: CGSize, mover: SkyMoverVisit, elapsed: Double) {
        let u = max(0.0, min(1.0, elapsed / max(0.1, mover.duration)))
        var fade = min(1.0, min(u / 0.08, (1.0 - u) / 0.08))
        if let vAt = mover.vanishAtFrac {
            let vStart = max(0.12, vAt - 0.10)
            let vEnd = min(0.95, vAt + 0.03)
            if u >= vStart {
                let vu = max(0.0, min(1.0, (u - vStart) / max(0.02, vEnd - vStart)))
                fade *= (1.0 - vu * vu * (3.0 - 2.0 * vu))
            }
        }
        guard fade > 0.008 else { return }
        let x = CGFloat(mover.startX + (mover.endX - mover.startX) * u) * size.width
        let y = CGFloat(mover.startY + (mover.endY - mover.startY) * u) * size.height

        if mover.isAirplane {
            ctx.fill(Path(ellipseIn: CGRect(x: x - 1.25, y: y - 1.25, width: 2.5, height: 2.5)), with: .color(Color(red: 0.96, green: 0.95, blue: 0.92).opacity(0.62 * fade)))
            let cycle = (elapsed + mover.blinkPhase).truncatingRemainder(dividingBy: 1.40)
            if cycle >= 0.0 && cycle < 0.13 {
                ctx.fill(Path(ellipseIn: CGRect(x: x - 3.2, y: y - 3.2, width: 6.4, height: 6.4)),
                         with: .radialGradient(Gradient(colors: [Color(red: 1.0, green: 0.22, blue: 0.20).opacity(0.76 * fade), Color.clear]), center: CGPoint(x: x, y: y), startRadius: 0.3, endRadius: 3.2))
                ctx.fill(Path(ellipseIn: CGRect(x: x - 1.0, y: y - 1.0, width: 2.0, height: 2.0)), with: .color(Color(red: 1.0, green: 0.42, blue: 0.38).opacity(0.88 * fade)))
            } else if cycle >= 0.70 && cycle < 0.79 {
                ctx.fill(Path(ellipseIn: CGRect(x: x - 3.8, y: y - 3.8, width: 7.6, height: 7.6)),
                         with: .radialGradient(Gradient(colors: [Color.white.opacity(0.78 * fade), Color(red: 0.78, green: 0.90, blue: 1.0).opacity(0.24 * fade), Color.clear]), center: CGPoint(x: x, y: y), startRadius: 0.3, endRadius: 3.8))
            }
        } else {
            let flare = 0.62 + 0.38 * sin(u * .pi)
            let haloR: CGFloat = 5.0 + CGFloat(flare) * 2.0
            ctx.fill(Path(ellipseIn: CGRect(x: x - haloR, y: y - haloR, width: haloR * 2, height: haloR * 2)),
                     with: .radialGradient(Gradient(colors: [Color(red: 0.88, green: 0.95, blue: 1.00).opacity(0.52 * flare * fade), Color.clear]), center: CGPoint(x: x, y: y), startRadius: 0.5, endRadius: haloR))
            let r: CGFloat = 1.8 + CGFloat(flare) * 0.55
            ctx.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)), with: .color(Color.white.opacity(0.90 * fade)))
        }
    }

    private func drawShootingStar(ctx: GraphicsContext, size: CGSize, visit: ShootingStarVisit, elapsed: Double) {
        let u = max(0.0, min(1.0, elapsed / visit.duration))
        let fade = sin(u * .pi)
        let tailU = max(0.0, u - 0.30)
        let head = CGPoint(x: CGFloat(visit.startX + (visit.endX - visit.startX) * u) * size.width, y: CGFloat(visit.startY + (visit.endY - visit.startY) * u) * size.height)
        let tail = CGPoint(x: CGFloat(visit.startX + (visit.endX - visit.startX) * tailU) * size.width, y: CGFloat(visit.startY + (visit.endY - visit.startY) * tailU) * size.height)
        let sc = CGFloat(visit.depthScale)
        var streak = Path()
        streak.move(to: tail); streak.addLine(to: head)
        ctx.stroke(streak, with: .linearGradient(Gradient(colors: [Color.white.opacity(0.0), Color(red: 0.76, green: 0.90, blue: 1.0).opacity(0.42 * fade), Color(red: 1.00, green: 0.98, blue: 0.90).opacity(0.95 * fade)]), startPoint: tail, endPoint: head), style: StrokeStyle(lineWidth: max(1.2, 2.8 * sc), lineCap: .round))
        let hr = max(4.0, 9.0 * sc)
        ctx.fill(Path(ellipseIn: CGRect(x: head.x - hr, y: head.y - hr, width: hr * 2, height: hr * 2)),
                 with: .radialGradient(Gradient(colors: [Color.white.opacity(0.95 * fade), Color(red: 0.78, green: 0.92, blue: 1.0).opacity(0.35 * fade), Color.clear]), center: head, startRadius: 0.5, endRadius: hr))
    }

    private func drawCachedCloudBank(ctx: GraphicsContext, size: CGSize, t: TimeInterval, isNight: Bool, isSnowy: Bool) {
        guard let cg = ForestCloudCache.puff(isNight: isNight, isSnowy: isSnowy) else { return }
        let resolved = ctx.resolve(Image(decorative: cg, scale: 1.0, orientation: .up))
        let w = size.width
        let h = size.height
        let dense = isSnowy
        let clouds: [(Double, Double, Double, Double, Double)] = dense
            ? [(0.14, 0.12, 0.44, 0.22, 0.012), (0.46, 0.08, 0.52, 0.24, -0.010), (0.82, 0.14, 0.46, 0.22, 0.014), (0.28, 0.24, 0.48, 0.18, 0.009), (0.68, 0.22, 0.50, 0.20, -0.011), (0.08, 0.34, 0.40, 0.16, 0.008), (0.92, 0.32, 0.42, 0.16, -0.009)]
            : [(0.20, 0.16, 0.28, 0.09, 0.014), (0.56, 0.12, 0.32, 0.08, -0.011), (0.86, 0.28, 0.24, 0.07, 0.012)]
        for (cxN, cyN, cwN, chN, spd) in clouds {
            let cx = CGFloat(cxN) * w + CGFloat(sin(t * 0.16 + cxN * 6.0) * spd) * w
            let cy = CGFloat(cyN) * h
            let cw = CGFloat(cwN) * w
            let ch = CGFloat(chN) * h
            ctx.draw(resolved, in: CGRect(x: cx - cw * 0.5, y: cy - ch * 0.5, width: cw, height: ch))
        }
    }

    private func drawGarlandBulbs(ctx: GraphicsContext, cx: CGFloat, baseY: CGFloat, treeW: CGFloat, treeH: CGFloat, t: TimeInterval, isNight: Bool) {
        let paletteResolved = ForestTreeArtData.garlandPaletteRGB.map { rgb in
            (Color(red: rgb.0, green: rgb.1, blue: rgb.2),
             GlowSpriteCache.radialGlow(r: rgb.0, g: rgb.1, b: rgb.2, innerA: 0.72, midA: 0.22).map { ctx.resolve(Image(decorative: $0, scale: 1.0, orientation: .up)) })
        }
        let glowBoost: Double = isNight ? 1.0 : 0.35
        let bulbR = max(2.8, treeW * 0.013)
        var idx = 0
        for (yFrac, hwFrac, sagFrac, bulbCount) in ForestTreeArtData.garlandArcs {
            let y0 = baseY - treeH * yFrac, hw = treeW * hwFrac
            let p0 = CGPoint(x: cx - hw, y: y0), pc = CGPoint(x: cx, y: y0 + treeH * sagFrac), p1 = CGPoint(x: cx + hw, y: y0)
            for b in 0..<bulbCount {
                let u = CGFloat(b + 1) / CGFloat(bulbCount + 1)
                let bx = (1 - u) * (1 - u) * p0.x + 2 * (1 - u) * u * pc.x + u * u * p1.x
                let by = (1 - u) * (1 - u) * p0.y + 2 * (1 - u) * u * pc.y + u * u * p1.y
                let palIdx: Int
                if let ov = ForestTreeArtData.garlandOverridesRGB[idx],
                   let found = ForestTreeArtData.garlandPaletteRGB.firstIndex(where: { abs($0.0 - ov.0) < 0.01 && abs($0.1 - ov.1) < 0.01 && abs($0.2 - ov.2) < 0.01 }) {
                    palIdx = found
                } else { palIdx = idx % paletteResolved.count }
                let (col, haloOpt) = paletteResolved[palIdx]
                let twinkle = 0.50 + 0.50 * (0.5 + 0.5 * sin(t * (1.55 + Double(idx % 5) * 0.38) + Double(idx) * 1.15))
                if let halo = haloOpt {
                    let glowR = bulbR * (3.6 + CGFloat(twinkle) * 1.8)
                    var gCtx = ctx; gCtx.opacity = twinkle * glowBoost
                    gCtx.draw(halo, in: CGRect(x: bx - glowR, y: by - glowR, width: glowR * 2, height: glowR * 2))
                }
                ctx.fill(Path(ellipseIn: CGRect(x: bx - bulbR, y: by - bulbR, width: bulbR * 2, height: bulbR * 2)), with: .color(col.opacity(0.86 + 0.14 * twinkle)))
                idx += 1
            }
        }
    }

    private func drawRedStar(ctx: GraphicsContext, center: CGPoint, radius: CGFloat, t: TimeInterval, isNight: Bool) {
        let blink = 0.70 + 0.30 * (0.5 + 0.5 * sin(t * 1.45))
        let glowR = radius * CGFloat(2.4 + 1.15 * blink)
        let nightBoost: Double = isNight ? 1.0 : 0.38
        ctx.fill(Path(ellipseIn: CGRect(x: center.x - glowR, y: center.y - glowR, width: glowR * 2, height: glowR * 2)),
                 with: .radialGradient(Gradient(colors: [Color(red: 1.00, green: 0.36, blue: 0.30).opacity(0.78 * blink * nightBoost), Color(red: 0.92, green: 0.10, blue: 0.15).opacity(0.32 * blink * nightBoost), Color.clear]), center: center, startRadius: radius * 0.18, endRadius: glowR))
        var star = Path()
        let innerR = radius * 0.43
        for i in 0..<10 {
            let ang = Double(i) * .pi / 5.0 - .pi / 2.0
            let r = (i % 2 == 0) ? radius : innerR
            let pt = CGPoint(x: center.x + CGFloat(cos(ang)) * r, y: center.y + CGFloat(sin(ang)) * r)
            if i == 0 { star.move(to: pt) } else { star.addLine(to: pt) }
        }
        star.closeSubpath()
        ctx.fill(star, with: .radialGradient(Gradient(colors: [Color(red: 1.00, green: 0.62 * blink + 0.18, blue: 0.48 * blink + 0.16), Color(red: 0.95, green: 0.12 + 0.08 * blink, blue: 0.16), Color(red: 0.56, green: 0.03, blue: 0.06)]), center: CGPoint(x: center.x - radius * 0.12, y: center.y - radius * 0.14), startRadius: 2, endRadius: radius * 1.15))
        ctx.stroke(star, with: .color(Color(red: 1.00, green: 0.78, blue: 0.62).opacity(0.32 + 0.36 * blink)), lineWidth: max(0.9, radius * 0.04))
    }

    private static func mixHash(_ seed: UInt64) -> Double {
        var z = seed &+ 0x9E3779B97F4A7C15
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return Double((z ^ (z >> 31)) >> 11) / Double(1 << 53)
    }

    // Ultra-fast smooth snowfall (no per-flake radialGradient shaders!)
    private func drawSnowLayer(ctx: GraphicsContext, size: CGSize, t: TimeInterval, targetLayer: Int) {
        let count = mgr.snowAmount.flakeCount
        let speedScale = mgr.snowAmount.speedScale
        let w = Double(size.width), h = Double(size.height)
        let limit = min(count, Self.allFlakes.count)
        let gustMult = targetLayer == 0 ? 0.015 : (targetLayer == 1 ? 0.030 : 0.048)
        let latMult = targetLayer == 0 ? 0.008 : (targetLayer == 1 ? 0.014 : 0.022)
        if targetLayer == 2 {
            var halos = [Path(), Path(), Path()], cores = [Path(), Path(), Path()]
            for i in 0..<limit {
                let fl = Self.allFlakes[i]; guard fl.layer == 2 else { continue }
                let rawProg = fl.y0 + t * fl.speed * speedScale, cycle = floor(rawProg), yNorm = rawProg - cycle
                let cSeed = (UInt64(i) &* 0x9E3779B97F4A7C15) ^ (UInt64(bitPattern: Int64(cycle)) &* 0xD6E8FEB86659FD93)
                let baseX = Self.mixHash(cSeed)
                let freqScale = 0.72 + Self.mixHash(cSeed ^ 0xA5A5A5A5A5A5A5A5) * 0.68
                let phaseShift = Self.mixHash(cSeed ^ 0x517CC1B727220A95) * (.pi * 2.0)
                let sizeJitter = 0.82 + Self.mixHash(cSeed ^ 0x94D049BB133111EB) * 0.36
                let wt = t * fl.swayFreq * freqScale + fl.phase + phaseShift
                let flutter = (sin(wt) * 0.56 + sin(wt * 1.6180339 + 1.3) * 0.30 + sin(wt * 2.7182818 + 2.7) * 0.14) * (fl.swayAmp * 1.45)
                let rawX = baseX + flutter + windGust(t, xFrac: baseX) * gustMult + latMult * (yNorm - 0.5) * (sin(phaseShift) * 1.6)
                let xNorm = ((rawX.truncatingRemainder(dividingBy: 1.0)) + 1.0).truncatingRemainder(dividingBy: 1.0)
                let fx = xNorm * w, fy = yNorm * (h + 28.0) - 14.0, r = fl.radius * sizeJitter
                let a = fl.alpha * (0.86 + 0.14 * sin(wt * 1.4142135))
                let bIdx = a < 0.72 ? 0 : (a < 0.84 ? 1 : 2)
                halos[bIdx].addEllipse(in: CGRect(x: fx - r * 1.45, y: fy - r * 1.45, width: r * 2.9, height: r * 2.9))
                cores[bIdx].addEllipse(in: CGRect(x: fx - r * 0.88, y: fy - r * 0.88, width: r * 1.76, height: r * 1.76))
            }
            let alphas = [0.68, 0.78, 0.88]
            for b in 0..<3 {
                if !halos[b].isEmpty { ctx.fill(halos[b], with: .color(Color.white.opacity(alphas[b] * 0.30))) }
                if !cores[b].isEmpty { ctx.fill(cores[b], with: .color(Color.white.opacity(alphas[b] * 0.90))) }
            }
        } else {
            let snowColor = Color(red: 0.94, green: 0.98, blue: 1.0)
            var buckets = [Path(), Path(), Path()]
            let t1 = targetLayer == 0 ? 0.39 : 0.58, t2 = targetLayer == 0 ? 0.48 : 0.69
            for i in 0..<limit {
                let fl = Self.allFlakes[i]; guard fl.layer == targetLayer else { continue }
                let rawProg = fl.y0 + t * fl.speed * speedScale, cycle = floor(rawProg), yNorm = rawProg - cycle
                let cSeed = (UInt64(i) &* 0x9E3779B97F4A7C15) ^ (UInt64(bitPattern: Int64(cycle)) &* 0xD6E8FEB86659FD93)
                let baseX = Self.mixHash(cSeed)
                let freqScale = 0.72 + Self.mixHash(cSeed ^ 0xA5A5A5A5A5A5A5A5) * 0.68
                let phaseShift = Self.mixHash(cSeed ^ 0x517CC1B727220A95) * (.pi * 2.0)
                let sizeJitter = 0.82 + Self.mixHash(cSeed ^ 0x94D049BB133111EB) * 0.36
                let wt = t * fl.swayFreq * freqScale + fl.phase + phaseShift
                let flutter = (sin(wt) * 0.56 + sin(wt * 1.6180339 + 1.3) * 0.30 + sin(wt * 2.7182818 + 2.7) * 0.14) * (fl.swayAmp * 1.45)
                let rawX = baseX + flutter + windGust(t, xFrac: baseX) * gustMult + latMult * (yNorm - 0.5) * (sin(phaseShift) * 1.6)
                let xNorm = ((rawX.truncatingRemainder(dividingBy: 1.0)) + 1.0).truncatingRemainder(dividingBy: 1.0)
                let fx = xNorm * w, fy = yNorm * (h + 28.0) - 14.0, r = fl.radius * sizeJitter
                let a = fl.alpha * (0.86 + 0.14 * sin(wt * 1.4142135))
                buckets[a < t1 ? 0 : (a < t2 ? 1 : 2)].addEllipse(in: CGRect(x: fx - r, y: fy - r, width: r * 2, height: r * 2))
            }
            let alphas = targetLayer == 0 ? [0.35, 0.44, 0.54] : [0.53, 0.64, 0.75]
            for b in 0..<3 where !buckets[b].isEmpty { ctx.fill(buckets[b], with: .color(snowColor.opacity(alphas[b]))) }
        }
    }
}
