import SwiftUI

enum StoryRenderLayer {
    case behindSidePines
    case behindHeroTree
    case foreground
}

enum ForestStory {
    private static func smooth(_ x: Double) -> Double {
        let c = max(0.0, min(1.0, x))
        return c * c * (3.0 - 2.0 * c)
    }

    static func boxMetrics(index: Int, mgr: HolidayForestController, treeCX: CGFloat, treeBaseY: CGFloat, treeW: CGFloat, treeH: CGFloat) -> (pos: CGPoint, w: CGFloat, h: CGFloat) {
        let spec = ForestArt.boxSpecs[index]
        let ox = mgr.boxOffsetsX.indices.contains(index) ? mgr.boxOffsetsX[index] : spec.groundOffsetX
        let oy = mgr.boxOffsetsY.indices.contains(index) ? mgr.boxOffsetsY[index] : spec.groundOffsetY
        let pos = CGPoint(x: treeCX + ox * treeW, y: treeBaseY + oy * treeH)
        return (pos, spec.wFrac * treeH, spec.hFrac * treeH)
    }

    private static func clearFrontLaneY(mgr: HolidayForestController, treeBaseY: CGFloat, treeH: CGFloat, fallbackY: CGFloat) -> CGFloat {
        var maxY = fallbackY
        for idx in mgr.presentBoxes {
            if mgr.boxOffsetsY.indices.contains(idx) {
                let by = treeBaseY + mgr.boxOffsetsY[idx] * treeH
                if by > maxY { maxY = by }
            }
        }
        return maxY + treeH * 0.050
    }

    private static func thiefTimingParams(kind: ThiefKind, animalScale: CGFloat) -> (snoutReach: CGFloat, bendPitch: Double, carryPitch: Double, strideFreq: Double, gaitAmp: CGFloat) {
        switch kind {
        case .bear: return (animalScale * 0.96, 0.26,  0.00,  4.8, animalScale * 0.020)
        case .boar: return (animalScale * 0.72, 0.16, -0.08, 10.0, animalScale * 0.022)
        case .fox:  return (animalScale * 0.70, 0.18, -0.10,  7.5, animalScale * 0.022)
        case .wolf: return (animalScale * 0.78, 0.18, -0.10,  8.5, animalScale * 0.024)
        }
    }

    private static func thiefKind(for actor: StoryActor) -> ThiefKind? {
        switch actor {
        case .fox:  return .fox
        case .wolf: return .wolf
        case .boar: return .boar
        case .bear: return .bear
        default:    return nil
        }
    }

    // Current physical Y coordinate of the foreground hero for true depth-sorted rendering!
    private static func activeActorGroundY(mgr: HolidayForestController, scene: ActiveStoryScene, elapsed: Double, treeCX: CGFloat, treeBaseY: CGFloat, treeW: CGFloat, treeH: CGFloat) -> CGFloat {
        if scene.actor == .santa {
            return treeBaseY + treeH * 0.058
        }
        if scene.actor == .hareFamily {
            let boxY = boxMetrics(index: 4, mgr: mgr, treeCX: treeCX, treeBaseY: treeBaseY, treeW: treeW, treeH: treeH).pos.y
            return elapsed < scene.grabTime ? clearFrontLaneY(mgr: mgr, treeBaseY: treeBaseY, treeH: treeH, fallbackY: boxY) : boxY
        }
        guard let boxIndex = scene.actor.targetBoxIndex, thiefKind(for: scene.actor) != nil else {
            return treeBaseY
        }
        let m = boxMetrics(index: boxIndex, mgr: mgr, treeCX: treeCX, treeBaseY: treeBaseY, treeW: treeW, treeH: treeH)
        let hasOtherBoxes = mgr.presentBoxes.contains { $0 != boxIndex }
        return hasOtherBoxes ? clearFrontLaneY(mgr: mgr, treeBaseY: treeBaseY, treeH: treeH, fallbackY: m.pos.y) : m.pos.y
    }

    static func drawGiftPile(ctx: GraphicsContext, mgr: HolidayForestController, treeCX: CGFloat, treeBaseY: CGFloat, treeW: CGFloat, treeH: CGFloat) {
        let sortedByDepth = [0, 1, 2, 3, 4].sorted { a, b in
            let ya = mgr.boxOffsetsY.indices.contains(a) ? mgr.boxOffsetsY[a] : 0
            let yb = mgr.boxOffsetsY.indices.contains(b) ? mgr.boxOffsetsY[b] : 0
            return ya < yb
        }
        for idx in sortedByDepth {
            guard mgr.presentBoxes.contains(idx) else { continue }
            let m = boxMetrics(index: idx, mgr: mgr, treeCX: treeCX, treeBaseY: treeBaseY, treeW: treeW, treeH: treeH)
            ForestArt.drawGiftBox(ctx: ctx, bottomCenter: m.pos, width: m.w, height: m.h, isNight: mgr.isNight)
        }
    }

    // True Painter's Algorithm: boxes further back draw behind the hero, boxes closer draw in front!
    static func drawGiftPileAndScene(ctx: GraphicsContext, mgr: HolidayForestController, size: CGSize, treeCX: CGFloat, treeBaseY: CGFloat, treeW: CGFloat, treeH: CGFloat, t: TimeInterval, isNight: Bool) {
        let sortedByDepth = [0, 1, 2, 3, 4].sorted { a, b in
            let ya = mgr.boxOffsetsY.indices.contains(a) ? mgr.boxOffsetsY[a] : 0
            let yb = mgr.boxOffsetsY.indices.contains(b) ? mgr.boxOffsetsY[b] : 0
            return ya < yb
        }

        guard let scene = mgr.activeScene else {
            drawGiftPile(ctx: ctx, mgr: mgr, treeCX: treeCX, treeBaseY: treeBaseY, treeW: treeW, treeH: treeH)
            return
        }
        let elapsed = t - scene.startTime.timeIntervalSinceReferenceDate
        guard elapsed >= 0 && elapsed < scene.duration else {
            drawGiftPile(ctx: ctx, mgr: mgr, treeCX: treeCX, treeBaseY: treeBaseY, treeW: treeW, treeH: treeH)
            return
        }

        let actorY = activeActorGroundY(mgr: mgr, scene: scene, elapsed: elapsed, treeCX: treeCX, treeBaseY: treeBaseY, treeW: treeW, treeH: treeH)

        // 1. Boxes behind (or level with) the actor
        for idx in sortedByDepth {
            guard mgr.presentBoxes.contains(idx) else { continue }
            let m = boxMetrics(index: idx, mgr: mgr, treeCX: treeCX, treeBaseY: treeBaseY, treeW: treeW, treeH: treeH)
            if m.pos.y <= actorY + 0.5 {
                ForestArt.drawGiftBox(ctx: ctx, bottomCenter: m.pos, width: m.w, height: m.h, isNight: isNight)
            }
        }

        // 2. Active hero & carried box
        drawActiveStoryScene(ctx: ctx, mgr: mgr, scene: scene, layer: .foreground, elapsed: elapsed, size: size,
                             treeCX: treeCX, treeBaseY: treeBaseY, treeW: treeW, treeH: treeH, t: t, isNight: isNight)

        // 3. Boxes strictly closer to the viewer stay solid in front of the hero!
        for idx in sortedByDepth {
            guard mgr.presentBoxes.contains(idx) else { continue }
            let m = boxMetrics(index: idx, mgr: mgr, treeCX: treeCX, treeBaseY: treeBaseY, treeW: treeW, treeH: treeH)
            if m.pos.y > actorY + 0.5 {
                ForestArt.drawGiftBox(ctx: ctx, bottomCenter: m.pos, width: m.w, height: m.h, isNight: isNight)
            }
        }
    }

    static func drawUFOVisit(ctx: GraphicsContext, size: CGSize, ufo: UFOVisit, elapsed: Double, t: TimeInterval, isNight: Bool) {
        let w = size.width
        let h = size.height

        let hoverX = CGFloat(ufo.hoverX) * w
        let hoverY = CGFloat(ufo.hoverY) * h
        let entryX = CGFloat(ufo.entryX) * w
        let entryY = CGFloat(ufo.entryY) * h
        let exitX = CGFloat(ufo.exitX) * w
        let exitY = CGFloat(ufo.exitY) * h
        let groundY = CGFloat(ufo.animalGroundY) * h
        let animalS = max(11.0, min(19.0, h * CGFloat(ufo.animalScaleFrac)))
        let maxR = max(20.0, min(38.0, min(w, h) * 0.044))

        let saucerX: CGFloat
        let saucerY: CGFloat
        let depth: Double
        let beamAlpha: Double
        let tilt: Double
        var trailInfo: (CGPoint, CGPoint, Double, CGFloat)? = nil

        if elapsed < ufo.approachDur {
            let u = smooth(elapsed / max(0.1, ufo.approachDur))
            saucerX = entryX + (hoverX - entryX) * CGFloat(u)
            let arcLift = CGFloat(sin(u * .pi) * h * 0.03)
            saucerY = entryY + (hoverY - entryY) * CGFloat(u) - arcLift
            depth = 0.05 + 0.95 * pow(u, 1.85)
            beamAlpha = 0.0
            // Strictly fades to 0.0 with zero slope at arrival (no jerk!)
            tilt = (ufo.hoverX >= ufo.entryX ? 0.08 : -0.08) * (1.0 - u)
        } else if elapsed < ufo.beamEnd {
            let hoverT = max(0.0, elapsed - ufo.approachDur)
            let hoverEnv = smooth(hoverT / 0.95)
            let hoverBob = CGFloat(sin(hoverT * 2.4) * 2.4 * hoverEnv)
            saucerX = hoverX
            saucerY = hoverY + hoverBob
            depth = 1.0
            tilt = sin(hoverT * 1.6) * 0.018 * hoverEnv
            if elapsed < ufo.beamStart + 0.40 {
                beamAlpha = smooth((elapsed - ufo.beamStart) / 0.40)
            } else if elapsed < ufo.liftEnd {
                beamAlpha = 0.92 + 0.08 * sin(elapsed * 9.0)
            } else {
                beamAlpha = max(0.0, 1.0 - smooth((elapsed - ufo.liftEnd) / max(0.1, ufo.beamEnd - ufo.liftEnd)))
            }
        } else {
            let stopDur = max(0.0, ufo.beamEnd - ufo.approachDur)
            let stopEnv = smooth(stopDur / 0.95)
            let startBob = CGFloat(sin(stopDur * 2.4) * 2.4 * stopEnv)
            let startTilt = sin(stopDur * 1.6) * 0.018 * stopEnv
            let exitDur = max(0.1, ufo.duration - ufo.beamEnd)
            let eu = max(0.0, min(1.0, (elapsed - ufo.beamEnd) / exitDur))
            let zipU = pow(eu, 2.35)
            let tailU = pow(max(0.0, eu - 0.36), 2.35)
            saucerX = hoverX + (exitX - hoverX) * CGFloat(zipU)
            saucerY = hoverY + startBob * CGFloat(1.0 - zipU) + (exitY - hoverY) * CGFloat(zipU)
            let tailX = hoverX + (exitX - hoverX) * CGFloat(tailU)
            let tailY = hoverY + startBob * CGFloat(1.0 - tailU) + (exitY - hoverY) * CGFloat(tailU)
            let trailFade = eu < 0.72 ? 1.0 : max(0.0, 1.0 - (eu - 0.72) / 0.28)
            trailInfo = (CGPoint(x: tailX, y: tailY), CGPoint(x: saucerX, y: saucerY), trailFade, CGFloat(max(3.0, Double(maxR) * 0.30 * (1.0 - eu * 0.6))))
            depth = max(0.08, 1.0 - zipU * 0.92)
            beamAlpha = 0.0
            tilt = startTilt * (1.0 - eu) + (exitX >= hoverX ? -0.22 : 0.22) * eu
        }

        let r = max(2.2, maxR * CGFloat(depth))
        let hatchY = saucerY + r * 0.14

        // 1. Beam behind lifted animal
        ForestArt.drawUFOBeam(ctx: ctx, x: saucerX, y: saucerY, radius: r, beamAlpha: beamAlpha, beamBottomY: groundY)

        // 2. Distant animal (clipped strictly BELOW hatchY while lifted so it vanishes INSIDE the saucer!)
        let animalRunStart = max(0.0, ufo.freezeStart - 4.2)
        if elapsed >= animalRunStart && elapsed < ufo.liftEnd {
            let startAX: CGFloat = ufo.hoverX < 0.5
                ? (ufo.animalEnterFromLeft ? -0.04 * w : 0.48 * w)
                : (ufo.animalEnterFromLeft ? 0.52 * w : 1.04 * w)
            if elapsed < ufo.freezeStart {
                let ru = smooth((elapsed - animalRunStart) / max(0.1, ufo.freezeStart - animalRunStart))
                let ax = startAX + (hoverX - startAX) * CGFloat(ru)
                ForestArt.drawDistantAnimal(ctx: ctx, x: ax, y: groundY, s: animalS, facingRight: ufo.animalEnterFromLeft, phase: elapsed, isNight: isNight, idle: false, lookUp: 0.0, beamLift: 0.0, opacity: 1.0)
            } else if elapsed < ufo.beamStart {
                let lu = smooth((elapsed - ufo.freezeStart) / 0.65)
                ForestArt.drawDistantAnimal(ctx: ctx, x: hoverX, y: groundY, s: animalS, facingRight: ufo.animalEnterFromLeft, phase: elapsed, isNight: isNight, idle: true, lookUp: lu, beamLift: 0.0, opacity: 1.0)
            } else {
                let bu = smooth((elapsed - ufo.beamStart) / max(0.1, ufo.liftEnd - ufo.beamStart))
                let ay = groundY + (hatchY + animalS * 0.05 - groundY) * CGFloat(bu)
                let shrink = CGFloat(1.0 - bu * 0.42)
                var clipped = ctx
                clipped.clip(to: Path(CGRect(x: 0, y: hatchY - 2, width: w, height: max(0, h - hatchY + 2))))
                ForestArt.drawDistantAnimal(ctx: clipped, x: hoverX, y: ay, s: animalS * shrink, facingRight: ufo.animalEnterFromLeft, phase: elapsed, isNight: isNight, idle: true, lookUp: 1.0, beamLift: bu, opacity: 1.0)
            }
        }

        // 3. Exit trail & solid saucer hull ON TOP (always covers the underside hatch!)
        if let tr = trailInfo {
            ForestArt.drawUFOTrail(ctx: ctx, from: tr.0, to: tr.1, alpha: tr.2, width: tr.3)
        }
        ForestArt.drawUFO(ctx: ctx, x: saucerX, y: saucerY, radius: r, t: t, depth: depth, beamAlpha: 0.0, beamBottomY: groundY, tilt: tilt, aliensHappy: false, showBeam: false)
    }

    static func drawDistantAnimalVisit(ctx: GraphicsContext, size: CGSize, visit: DistantAnimalVisit, elapsed: Double, isNight: Bool) {
        let u = max(0.0, min(1.0, elapsed / max(0.1, visit.duration)))
        let xN = visit.startXFrac + (visit.endXFrac - visit.startXFrac) * u
        let x = CGFloat(xN) * size.width
        let y = CGFloat(visit.yFrac) * size.height
        let s = max(9.0, min(18.0, size.height * CGFloat(visit.scaleFrac)))
        ForestArt.drawDistantAnimal(ctx: ctx, x: x, y: y, s: s, facingRight: visit.fromLeft, phase: elapsed, isNight: isNight)
    }

    static func drawOwlVisit(ctx: GraphicsContext, owl: OwlVisit, elapsed: Double, size: CGSize, treeCX: CGFloat, treeBaseY: CGFloat, treeW: CGFloat, treeH: CGFloat, swayOffset: CGFloat = 0.0) {
        let w = size.width
        let h = size.height
        let perchX: CGFloat
        let perchY: CGFloat
        let s: CGFloat
        if owl.isDistant {
            perchX = CGFloat(owl.perchXFrac) * w + swayOffset
            perchY = CGFloat(owl.perchYFrac) * h
            s = max(9.0, min(24.0, h * CGFloat(owl.scaleFrac)))
        } else {
            perchX = treeCX + CGFloat(owl.perchXFrac) * treeW
            perchY = treeBaseY - CGFloat(owl.perchYFrac) * treeH
            s = max(18.0, treeH * CGFloat(owl.scaleFrac))
        }

        let startX = owl.fromLeft ? -0.06 * w : 1.06 * w
        let startY = perchY - h * (owl.isDistant ? 0.14 : 0.18)
        let exitX = owl.exitLeft ? -0.06 * w : 1.06 * w
        let exitY = perchY - h * (owl.isDistant ? 0.16 : 0.21)

        if elapsed < owl.flyInDur {
            let u = smooth(elapsed / max(0.1, owl.flyInDur))
            let px = startX + (perchX - startX) * CGFloat(u)
            let py = startY + (perchY - startY) * CGFloat(u) - CGFloat(sin(u * .pi) * (owl.isDistant ? 18.0 : 28.0)) - CGFloat(sin(elapsed * 11.0) * (owl.isDistant ? 1.8 : 3.2))
            ForestArt.drawOwl(ctx: ctx, x: px, y: py, s: s, flying: true, flapPhase: elapsed, lookDir: 0, blinking: false, facingRight: owl.fromLeft, isDistant: owl.isDistant)
        } else if elapsed < owl.perchEnd {
            let pt = elapsed - owl.flyInDur
            let look = sin(pt * 1.15)
            let blink = (pt.truncatingRemainder(dividingBy: 2.8) > 2.60)
            ForestArt.drawOwl(ctx: ctx, x: perchX, y: perchY, s: s, flying: false, flapPhase: 0, lookDir: look, blinking: blink, facingRight: true, isDistant: owl.isDistant)
        } else {
            let u = smooth((elapsed - owl.perchEnd) / max(0.1, owl.duration - owl.perchEnd))
            let px = perchX + (exitX - perchX) * CGFloat(u)
            let py = perchY + (exitY - perchY) * CGFloat(u) - CGFloat(sin(u * .pi) * (owl.isDistant ? 14.0 : 22.0)) - CGFloat(sin(elapsed * 11.0) * (owl.isDistant ? 1.6 : 2.8))
            ForestArt.drawOwl(ctx: ctx, x: px, y: py, s: s, flying: true, flapPhase: elapsed, lookDir: 0, blinking: false, facingRight: !owl.exitLeft, isDistant: owl.isDistant)
        }
    }

    static func drawActiveStoryScene(ctx: GraphicsContext, mgr: HolidayForestController, scene: ActiveStoryScene, layer: StoryRenderLayer, elapsed: Double, size: CGSize, treeCX: CGFloat, treeBaseY: CGFloat, treeW: CGFloat, treeH: CGFloat, t: TimeInterval, isNight: Bool) {
        switch scene.actor {
        case .santa:
            if layer == .foreground {
                drawSantaScene(ctx: ctx, scene: scene, elapsed: elapsed, size: size, treeCX: treeCX, treeBaseY: treeBaseY, treeH: treeH, treeW: treeW, t: t, isNight: isNight)
            }
        case .fox:
            drawThiefDispatch(ctx: ctx, mgr: mgr, scene: scene, layer: layer, boxIndex: 2, elapsed: elapsed,
                              size: size, treeCX: treeCX, treeBaseY: treeBaseY, treeW: treeW, treeH: treeH, isNight: isNight, kind: .fox)
        case .wolf:
            drawThiefDispatch(ctx: ctx, mgr: mgr, scene: scene, layer: layer, boxIndex: 3, elapsed: elapsed,
                              size: size, treeCX: treeCX, treeBaseY: treeBaseY, treeW: treeW, treeH: treeH, isNight: isNight, kind: .wolf)
        case .boar:
            drawThiefDispatch(ctx: ctx, mgr: mgr, scene: scene, layer: layer, boxIndex: 1, elapsed: elapsed,
                              size: size, treeCX: treeCX, treeBaseY: treeBaseY, treeW: treeW, treeH: treeH, isNight: isNight, kind: .boar)
        case .bear:
            drawThiefDispatch(ctx: ctx, mgr: mgr, scene: scene, layer: layer, boxIndex: 0, elapsed: elapsed,
                              size: size, treeCX: treeCX, treeBaseY: treeBaseY, treeW: treeW, treeH: treeH, isNight: isNight, kind: .bear)
        case .hareFamily:
            if layer == .behindHeroTree {
                drawHareFamilyUFOBehindTree(ctx: ctx, mgr: mgr, scene: scene, elapsed: elapsed, size: size, treeCX: treeCX, treeBaseY: treeBaseY, treeW: treeW, treeH: treeH, t: t, isNight: isNight)
            } else if layer == .foreground {
                drawHareFamilyScene(ctx: ctx, mgr: mgr, scene: scene, elapsed: elapsed, size: size, treeCX: treeCX, treeBaseY: treeBaseY, treeW: treeW, treeH: treeH, t: t, isNight: isNight)
            }
        }
    }

    private enum ThiefKind { case fox, wolf, boar, bear }

    private static func drawThiefDispatch(ctx: GraphicsContext, mgr: HolidayForestController, scene: ActiveStoryScene, layer: StoryRenderLayer, boxIndex: Int, elapsed: Double, size: CGSize, treeCX: CGFloat, treeBaseY: CGFloat, treeW: CGFloat, treeH: CGFloat, isNight: Bool, kind: ThiefKind) {
        if layer == .foreground {
            drawStealScene(ctx: ctx, mgr: mgr, scene: scene, boxIndex: boxIndex, elapsed: elapsed,
                           size: size, treeCX: treeCX, treeBaseY: treeBaseY, treeW: treeW, treeH: treeH, isNight: isNight, kind: kind)
        }
    }

    private static func drawThiefBody(ctx: GraphicsContext, kind: ThiefKind, x: CGFloat, y: CGFloat, s: CGFloat, facingRight: Bool, phase: Double, crouch: Double, isNight: Bool, pitch: Double = 0.0, jawOpen: Double = 0.0, turnScaleX: CGFloat? = nil) {
        switch kind {
        case .fox:  ForestArt.drawFox(ctx: ctx, x: x, y: y, s: s, facingRight: facingRight, phase: phase, crouch: crouch, isNight: isNight, pitch: pitch, jawOpen: jawOpen, turnScaleX: turnScaleX)
        case .wolf: ForestArt.drawWolf(ctx: ctx, x: x, y: y, s: s, facingRight: facingRight, phase: phase, isNight: isNight, pitch: pitch, jawOpen: jawOpen, turnScaleX: turnScaleX)
        case .boar: ForestArt.drawBoar(ctx: ctx, x: x, y: y, s: s, facingRight: facingRight, phase: phase, isNight: isNight, pitch: pitch, jawOpen: jawOpen, turnScaleX: turnScaleX)
        case .bear: ForestArt.drawBear(ctx: ctx, x: x, y: y, s: s, facingRight: facingRight, phase: phase, isNight: isNight, pitch: pitch, jawOpen: jawOpen, turnScaleX: turnScaleX)
        }
    }

    private static func baseScale(for kind: ThiefKind, treeH: CGFloat) -> CGFloat {
        switch kind {
        case .fox:  return max(24.0, treeH * 0.105)
        case .wolf: return max(30.0, treeH * 0.128)
        case .boar: return max(26.0, treeH * 0.112)
        case .bear: return max(44.0, treeH * 0.188)
        }
    }

    private static func drawSantaScene(ctx: GraphicsContext, scene: ActiveStoryScene, elapsed: Double, size: CGSize, treeCX: CGFloat, treeBaseY: CGFloat, treeH: CGFloat, treeW: CGFloat, t: TimeInterval, isNight: Bool) {
        let w = size.width
        // Santa glides cleanly IN FRONT of the tree & gifts (never clips through boxes!)
        let groundY = treeBaseY + treeH * 0.058
        let s = max(56.0, min(104.0, size.height * 0.112))
        let stopX = scene.fromLeft ? (treeCX - treeW * 0.02) : (treeCX + treeW * 0.02)
        let startX = scene.fromLeft ? -0.26 * w : 1.26 * w
        let endX = scene.exitLeft ? -0.28 * w : 1.28 * w

        let arriveEnd = scene.grabTime * 0.77
        let leaveStart = scene.grabTime + 2.0

        let x: CGFloat
        let facingRight: Bool
        let standing: Bool
        let waving: Bool
        let phase: Double
        if elapsed < arriveEnd {
            let u = smooth(elapsed / max(0.1, arriveEnd))
            x = startX + (stopX - startX) * CGFloat(u)
            facingRight = scene.fromLeft
            standing = false; waving = false; phase = elapsed
        } else if elapsed < leaveStart {
            x = stopX
            facingRight = scene.fromLeft
            standing = true; waving = (elapsed > scene.grabTime + 0.2); phase = 0
        } else {
            let u = smooth((elapsed - leaveStart) / max(0.1, scene.duration - leaveStart))
            x = stopX + (endX - stopX) * CGFloat(u)
            facingRight = !scene.exitLeft
            standing = false; waving = (elapsed < leaveStart + 1.8); phase = elapsed
        }

        let hasGifts = elapsed < scene.grabTime
        if facingRight {
            ForestArt.drawSantaSleigh(ctx: ctx, x: x, y: groundY, s: s, phase: phase, hasGifts: hasGifts, standing: standing, waving: waving, t: t, isNight: isNight)
        } else {
            var sc = ctx
            sc.translateBy(x: x, y: groundY)
            sc.scaleBy(x: -1.0, y: 1.0)
            ForestArt.drawSantaSleigh(ctx: sc, x: 0, y: 0, s: s, phase: phase, hasGifts: hasGifts, standing: standing, waving: waving, t: t, isNight: isNight)
        }
    }

    private static func drawStealScene(ctx: GraphicsContext, mgr: HolidayForestController, scene: ActiveStoryScene, boxIndex: Int, elapsed: Double, size: CGSize, treeCX: CGFloat, treeBaseY: CGFloat, treeW: CGFloat, treeH: CGFloat, isNight: Bool, kind: ThiefKind) {
        let w = size.width
        let m = boxMetrics(index: boxIndex, mgr: mgr, treeCX: treeCX, treeBaseY: treeBaseY, treeW: treeW, treeH: treeH)
        let animalScale = baseScale(for: kind, treeH: treeH)
        let startX = scene.fromLeft ? -0.10 * w : 1.10 * w
        let exitX = scene.exitLeft ? -0.14 * w : 1.14 * w

        let p = thiefTimingParams(kind: kind, animalScale: animalScale)
        let fromDir: CGFloat = scene.fromLeft ? 1.0 : -1.0
        let exitDir: CGFloat = scene.exitLeft ? -1.0 : 1.0
        let stopX = m.pos.x - fromDir * (p.snoutReach + m.w * 0.14)

        // When any other gift box remains, stay strictly on the clear foreground snow band (zero overlap, above Dock!)
        let hasOtherBoxes = mgr.presentBoxes.contains { $0 != boxIndex }
        let laneY = hasOtherBoxes ? clearFrontLaneY(mgr: mgr, treeBaseY: treeBaseY, treeH: treeH, fallbackY: m.pos.y) : m.pos.y

        let grabTime = scene.grabTime
        let pauseDur = scene.pauseDur
        let liftDur = 0.52
        let needTurn = (scene.fromLeft == scene.exitLeft)
        let turnDur = needTurn ? 0.44 : 0.0
        let turnEnd = grabTime + liftDur + turnDur

        let x: CGFloat
        let curY: CGFloat = laneY
        let turnScaleX: CGFloat
        let carrying: Bool
        let phase: Double
        let pitch: Double
        let liftU: Double

        if elapsed < grabTime - pauseDur {
            // Walk smoothly along the clear foreground snowy lane
            let u = smooth(elapsed / max(0.1, grabTime - pauseDur))
            x = startX + (stopX - startX) * CGFloat(u)
            turnScaleX = fromDir
            carrying = false
            phase = elapsed
            pitch = 0.0
            liftU = 0.0
        } else if elapsed < grabTime {
            // Stand still facing the gift and gently lean forward toward it
            let gu = smooth((elapsed - (grabTime - pauseDur)) / max(0.1, pauseDur))
            x = stopX
            turnScaleX = fromDir
            carrying = false
            phase = 0
            pitch = p.bendPitch * gu
            liftU = 0.0
        } else if elapsed < grabTime + liftDur {
            // Lift gift straight up IN PLACE before turning or walking (zero flying box!)
            let afterGrab = max(0.0, elapsed - grabTime)
            liftU = smooth(afterGrab / liftDur)
            x = stopX
            turnScaleX = fromDir
            carrying = true
            phase = 0
            pitch = p.bendPitch * (1.0 - liftU) + p.carryPitch * liftU
        } else if needTurn && elapsed < turnEnd {
            // Smooth 3D horizontal turn WITH the gift box locked in front of the snout (no teleport!)
            let tu = smooth((elapsed - (grabTime + liftDur)) / max(0.1, turnDur))
            x = stopX
            turnScaleX = fromDir * CGFloat(cos(tu * .pi))
            carrying = true
            phase = 0
            pitch = p.carryPitch
            liftU = 1.0
        } else {
            // Smoothly walk away along the clear snow lane
            let walkElapsed = max(0.0, elapsed - turnEnd)
            let walkDur = max(0.1, scene.duration - turnEnd)
            let u = smooth(walkElapsed / walkDur)
            x = stopX + (exitX - stopX) * CGFloat(u)
            turnScaleX = exitDir
            carrying = true
            phase = walkElapsed
            pitch = p.carryPitch
            liftU = 1.0
        }

        drawThiefBody(ctx: ctx, kind: kind, x: x, y: curY, s: animalScale, facingRight: turnScaleX >= 0,
                      phase: phase, crouch: carrying ? 0.35 : 0.78, isNight: isNight, pitch: pitch, jawOpen: 0.0, turnScaleX: turnScaleX)

        if carrying {
            let strideBob = CGFloat(abs(sin(phase * p.strideFreq))) * p.gaitAmp
            let mouthOffset: CGFloat
            let targetY: CGFloat
            switch kind {
            case .bear:
                mouthOffset = animalScale * 0.94 + m.w * 0.24
                targetY = curY - animalScale * 0.72 + m.h * 0.42 - strideBob
            case .boar:
                mouthOffset = animalScale * 0.70 + m.w * 0.34
                targetY = curY - animalScale * 0.08 - strideBob
            case .fox:
                mouthOffset = animalScale * 0.66 + m.w * 0.30
                targetY = curY - animalScale * 0.08 - strideBob
            case .wolf:
                mouthOffset = animalScale * 0.76 + m.w * 0.24
                targetY = curY - animalScale * 0.07 - strideBob
            }

            // Box swings seamlessly with turnScaleX during 3D turn!
            let targetX = x + turnScaleX * mouthOffset
            let lu = CGFloat(liftU)
            let bx = m.pos.x + (targetX - m.pos.x) * lu
            let by = m.pos.y + (targetY - m.pos.y) * lu
            let shadowY = m.pos.y + (curY - m.pos.y) * lu
            let liftH = max(0.0, shadowY - by)
            let liftNorm = max(0.0, min(1.0, Double(liftH / max(1.0, animalScale * 0.85))))
            let shW = max(10.0, m.w * CGFloat(1.02 + liftNorm * 0.14))
            let shH = max(4.5, m.h * CGFloat(0.18 + liftNorm * 0.05))
            let shAlpha = (isNight ? 0.44 : 0.25) * (1.0 - liftNorm * 0.28)
            ctx.fill(
                Path(ellipseIn: CGRect(x: bx - shW * 0.5, y: shadowY - shH * 0.45, width: shW, height: shH)),
                with: .radialGradient(
                    Gradient(colors: [Color(red: 0.05, green: 0.11, blue: 0.24).opacity(shAlpha), Color.clear]),
                    center: CGPoint(x: bx, y: shadowY), startRadius: 1, endRadius: shW * 0.50
                )
            )
            let carryTilt = Double(turnScaleX) * (0.07 + 0.03 * sin(phase * p.strideFreq)) * liftU
            ForestArt.drawGiftBox(ctx: ctx, bottomCenter: CGPoint(x: bx, y: by), width: m.w, height: m.h, isNight: isNight, tilt: carryTilt, drawShadow: false)
        }
    }

    private static func hareAbductTiming(_ dur: TimeInterval) -> (t1: Double, t2: Double, t3: Double, ufoStart: Double, ufoHover: Double, beamStart: Double, liftStart: Double, liftEnd: Double, returnStart: Double, returnLand: Double, beamEnd: Double, giftStart: Double, zipStart: Double) {
        let s = dur / 32.0
        return (
            t1: 3.2 * s,           // Dad hops in to back/push side
            t2: 5.8 * s,           // Dad struggles pushing; Wife & Daughter run in
            t3: 8.2 * s,           // All 3 hitch up & haul at CONSTANT steady pace!
            ufoStart: 10.6 * s,    // UFO appears early far away while they are actively pulling
            ufoHover: 17.6 * s,    // 7.0s silky glide arriving cleanly right ahead of them
            beamStart: 17.8 * s,   // Beam strikes MID-HAUL -> stops them dead before they escape!
            liftStart: 18.4 * s,   // Box + daughter rise cleanly INTO the glowing hatch
            liftEnd: 21.4 * s,     // Both safely inside; beam STAYS ON
            returnStart: 23.4 * s, // Saucer gently lowers daughter back down
            returnLand: 25.7 * s,  // Daughter lands safely in Mom's paws
            beamEnd: 26.1 * s,     // Beam turns off cleanly
            giftStart: 26.2 * s,   // Inside 3 round portholes, aliens calmly show orange/chocolate/candies!
            zipStart: 30.8 * s     // Instant high-speed warp exit with plasma trail
        )
    }

    private static func hareAbductSpot(boxPos: CGPoint, moveDir: CGFloat, w: CGFloat, treeCX: CGFloat, treeTopY: CGFloat, treeH: CGFloat, maxR: CGFloat) -> (abductX: CGFloat, hoverY: CGFloat) {
        // Place abduction practically at the far edge while keeping the whole giant saucer & all 3 portholes inside the screen!
        let edgeMargin = maxR * 1.12
        let abductX: CGFloat = moveDir < 0
            ? max(0.115 * w, edgeMargin)
            : min(0.885 * w, w - edgeMargin)
        let hoverY = treeTopY + treeH * 0.24
        return (abductX, hoverY)
    }

    private typealias HareUFOState = (x: CGFloat, y: CGFloat, r: CGFloat, depth: Double, beamAlpha: Double, tilt: Double, happy: Bool, giftReveal: Double, trail: (CGPoint, CGPoint, Double, CGFloat)?)

    private static func computeHareUFOState(scene: ActiveStoryScene, elapsed: Double, w: CGFloat, h: CGFloat, abductX: CGFloat, hoverY: CGFloat, maxR: CGFloat) -> HareUFOState? {
        let tm = hareAbductTiming(scene.duration)
        guard elapsed >= tm.ufoStart else { return nil }
        if elapsed < tm.ufoHover {
            let u = smooth((elapsed - tm.ufoStart) / max(0.1, tm.ufoHover - tm.ufoStart))
            let sx = CGFloat(scene.ufoEntryX) * w + (abductX - CGFloat(scene.ufoEntryX) * w) * CGFloat(u)
            let sy = CGFloat(scene.ufoEntryY) * h + (hoverY - CGFloat(scene.ufoEntryY) * h) * CGFloat(u) - CGFloat(sin(u * .pi) * h * 0.035)
            let depth = 0.04 + 0.96 * pow(u, 2.05)
            let tilt = (abductX >= CGFloat(scene.ufoEntryX) * w ? 0.08 : -0.08) * (1.0 - u)
            return (sx, sy, max(2.2, maxR * CGFloat(depth)), depth, 0.0, tilt, false, 0.0, nil)
        } else if elapsed < tm.zipStart {
            let hoverT = max(0.0, elapsed - tm.ufoHover)
            let hoverEnv = smooth(hoverT / 0.95)
            let hoverBob = CGFloat(sin(hoverT * 2.4) * 2.4 * hoverEnv)
            let sx = abductX
            let sy = hoverY + hoverBob
            let beamAlpha: Double
            if elapsed < tm.beamStart {
                beamAlpha = 0.0
            } else if elapsed < tm.beamStart + 0.32 {
                beamAlpha = smooth((elapsed - tm.beamStart) / 0.32)
            } else if elapsed < tm.returnLand {
                beamAlpha = 0.90 + 0.08 * sin(elapsed * 7.5)
            } else {
                beamAlpha = max(0.0, 1.0 - smooth((elapsed - tm.returnLand) / max(0.1, tm.beamEnd - tm.returnLand)))
            }
            let happy = (elapsed >= tm.giftStart)
            let giftRev = happy ? smooth((elapsed - tm.giftStart) / 0.95) : 0.0
            return (sx, sy, maxR, 1.0, beamAlpha, sin(hoverT * 1.6) * 0.018 * hoverEnv, happy, giftRev, nil)
        } else {
            let stopDur = max(0.0, tm.zipStart - tm.ufoHover)
            let stopEnv = smooth(stopDur / 0.95)
            let startBob = CGFloat(sin(stopDur * 2.4) * 2.4 * stopEnv)
            let startTilt = sin(stopDur * 1.6) * 0.018 * stopEnv
            let exitDur = max(0.1, scene.duration - tm.zipStart)
            let eu = max(0.0, min(1.0, (elapsed - tm.zipStart) / exitDur))
            let zipU = pow(eu, 2.35)
            let tailU = pow(max(0.0, eu - 0.36), 2.35)
            let eX = CGFloat(scene.ufoExitX) * w
            let eY = CGFloat(scene.ufoExitY) * h
            let sx = abductX + (eX - abductX) * CGFloat(zipU)
            let sy = hoverY + startBob * CGFloat(1.0 - zipU) + (eY - hoverY) * CGFloat(zipU)
            let tx = abductX + (eX - abductX) * CGFloat(tailU)
            let ty = hoverY + startBob * CGFloat(1.0 - tailU) + (eY - hoverY) * CGFloat(tailU)
            let trFade = eu < 0.72 ? 1.0 : max(0.0, 1.0 - (eu - 0.72) / 0.28)
            let depth = max(0.08, 1.0 - zipU * 0.92)
            let tr = (CGPoint(x: tx, y: ty), CGPoint(x: sx, y: sy), trFade, CGFloat(max(6.0, Double(maxR) * 0.24 * (1.0 - eu * 0.55))))
            let exitTilt = startTilt * (1.0 - eu) + (eX >= abductX ? -0.22 : 0.22) * eu
            return (sx, sy, max(2.4, maxR * CGFloat(depth)), depth, 0.0, exitTilt, true, 1.0, tr)
        }
    }

    private static func drawHareFamilyUFOBehindTree(ctx: GraphicsContext, mgr: HolidayForestController, scene: ActiveStoryScene, elapsed: Double, size: CGSize, treeCX: CGFloat, treeBaseY: CGFloat, treeW: CGFloat, treeH: CGFloat, t: TimeInterval, isNight: Bool) {
        guard isNight && !mgr.showSnow else { return }
        let w = size.width
        let h = size.height
        let m = boxMetrics(index: 4, mgr: mgr, treeCX: treeCX, treeBaseY: treeBaseY, treeW: treeW, treeH: treeH)
        let groundY = m.pos.y
        let treeTopY = treeBaseY - treeH
        let dadS = max(22.0, treeH * 0.098)
        let wifeS = dadS * 0.90
        let kidS = dadS * 0.66
        let maxR = max(78.0, min(146.0, min(w, h) * 0.146))
        let moveDir: CGFloat = scene.exitLeft ? -1.0 : 1.0
        let faceRight = !scene.exitLeft
        let spot = hareAbductSpot(boxPos: m.pos, moveDir: moveDir, w: w, treeCX: treeCX, treeTopY: treeTopY, treeH: treeH, maxR: maxR)
        let abductX = spot.abductX
        let hoverY = spot.hoverY
        let tm = hareAbductTiming(scene.duration)
        guard let ufo = computeHareUFOState(scene: scene, elapsed: elapsed, w: w, h: h, abductX: abductX, hoverY: hoverY, maxR: maxR) else { return }
        let hatchY = ufo.y + ufo.r * 0.14

        // Beam behind lifted box & daughter hare
        if ufo.beamAlpha > 0.01 {
            ForestArt.drawUFOBeam(ctx: ctx, x: ufo.x, y: ufo.y, radius: ufo.r, beamAlpha: ufo.beamAlpha, beamBottomY: groundY)
        }
        // Lifted gift box inside beam
        if elapsed >= tm.liftStart && elapsed < tm.liftEnd {
            let bu = smooth((elapsed - tm.liftStart) / max(0.1, tm.liftEnd - tm.liftStart))
            let by = groundY + (hatchY - groundY) * CGFloat(bu)
            let sc = CGFloat(1.0 - bu * 0.48)
            var clipped = ctx
            clipped.clip(to: Path(CGRect(x: 0, y: hatchY - 2, width: w, height: max(0, h - hatchY + 2))))
            ForestArt.drawGiftBox(ctx: clipped, bottomCenter: CGPoint(x: abductX, y: by), width: m.w * sc, height: m.h * sc, isNight: isNight, tilt: sin(elapsed * 3.8) * 0.06 * bu, drawShadow: false)
        }
        // Lifted / returned daughter hare inside beam
        if elapsed >= tm.liftStart && elapsed < tm.liftEnd {
            let bu = smooth((elapsed - tm.liftStart) / max(0.1, tm.liftEnd - tm.liftStart))
            let ky = groundY - m.h * 0.16 + (hatchY - (groundY - m.h * 0.16)) * CGFloat(bu)
            let kx = abductX + moveDir * (m.w * 0.32 * CGFloat(1.0 - bu))
            let sc = CGFloat(1.0 - bu * 0.42)
            var clipped = ctx
            clipped.clip(to: Path(CGRect(x: 0, y: hatchY - 2, width: w, height: max(0, h - hatchY + 2))))
            ForestArt.drawHare(ctx: clipped, x: kx, y: ky, s: kidS * sc, facingRight: faceRight, isHopping: false, hopPhase: 0, isDaughter: true, isNight: isNight, lookUp: 0.4)
        } else if elapsed >= tm.returnStart && elapsed < tm.returnLand {
            let wifeLookX = abductX + moveDir * (wifeS * 0.52)
            let ru = smooth((elapsed - tm.returnStart) / max(0.1, tm.returnLand - tm.returnStart))
            let ky = hatchY + (groundY - wifeS * 0.24 - hatchY) * CGFloat(ru)
            let kx = abductX + (wifeLookX - abductX) * CGFloat(ru * 0.75)
            let sc = CGFloat(0.58 + ru * 0.42)
            var clipped = ctx
            clipped.clip(to: Path(CGRect(x: 0, y: hatchY - 2, width: w, height: max(0, h - hatchY + 2))))
            ForestArt.drawHare(ctx: clipped, x: kx, y: ky, s: kidS * sc, facingRight: faceRight, isHopping: false, hopPhase: 0, isDaughter: true, isNight: isNight, lookUp: 0.2)
        }
        // Exit trail & solid saucer hull (in front of Moon, side pines & snowdrifts, BEHIND Hero Tree!)
        if let tr = ufo.trail {
            ForestArt.drawUFOTrail(ctx: ctx, from: tr.0, to: tr.1, alpha: tr.2, width: tr.3)
        }
        ForestArt.drawUFO(ctx: ctx, x: ufo.x, y: ufo.y, radius: ufo.r, t: t, depth: ufo.depth, beamAlpha: 0.0, beamBottomY: groundY, tilt: ufo.tilt, aliensHappy: ufo.happy, showBeam: false, giftReveal: ufo.giftReveal)
    }

    private static func drawHareFamilyScene(ctx: GraphicsContext, mgr: HolidayForestController, scene: ActiveStoryScene, elapsed: Double, size: CGSize, treeCX: CGFloat, treeBaseY: CGFloat, treeW: CGFloat, treeH: CGFloat, t: TimeInterval, isNight: Bool) {
        let w = size.width
        let h = size.height
        let m = boxMetrics(index: 4, mgr: mgr, treeCX: treeCX, treeBaseY: treeBaseY, treeW: treeW, treeH: treeH)
        let groundY = m.pos.y
        let laneY = clearFrontLaneY(mgr: mgr, treeBaseY: treeBaseY, treeH: treeH, fallbackY: groundY)
        let treeTopY = treeBaseY - treeH
        let dadS = max(22.0, treeH * 0.098)
        let wifeS = dadS * 0.90
        let kidS = dadS * 0.66
        let maxR = max(78.0, min(146.0, min(w, h) * 0.146))

        // Strictly straight across in ONE direction (zero U-turns ever!): +1 = RIGHT, -1 = LEFT
        let moveDir: CGFloat = scene.exitLeft ? -1.0 : 1.0
        let faceRight = !scene.exitLeft
        let entryEdgeX: CGFloat = scene.fromLeft ? -0.10 * w : 1.10 * w
        let exitEdgeX: CGFloat = scene.exitLeft ? -0.18 * w : 1.18 * w

        let dadOffset = m.w * 0.71
        let wifeOffset = m.w * 0.72
        let kidOffset = m.w * 1.14

        let dadStopX = m.pos.x - moveDir * dadOffset
        let nudgeX = m.pos.x + moveDir * 0.04 * w
        let spot = hareAbductSpot(boxPos: m.pos, moveDir: moveDir, w: w, treeCX: treeCX, treeTopY: treeTopY, treeH: treeH, maxR: maxR)
        let abductX = spot.abductX

        // Day OR snowy weather: clean straight push & pull off-screen (NO UFO, NO aliens!)
        if !isNight || mgr.showSnow {
            let t1 = scene.grabTime
            let t2 = t1 + 2.8
            let t3 = t2 + 2.6
            func drawPlainBoxShadow(bx: CGFloat) {
                let shW = m.w * 0.94
                let shH = max(3.5, m.h * 0.16)
                ctx.fill(
                    Path(ellipseIn: CGRect(x: bx - shW * 0.5, y: groundY - shH * 0.42, width: shW, height: shH)),
                    with: .color(Color(red: 0.05, green: 0.11, blue: 0.24).opacity(isNight ? 0.46 : 0.26))
                )
            }
            if elapsed < t1 {
                let u = smooth(elapsed / max(0.1, t1))
                let hx = entryEdgeX + (dadStopX - entryEdgeX) * CGFloat(u)
                let hopP = (u * 5.0).truncatingRemainder(dividingBy: 1.0)
                ForestArt.drawHare(ctx: ctx, x: hx, y: groundY - CGFloat(sin(hopP * .pi)) * dadS * 0.50, s: dadS, facingRight: faceRight, isHopping: true, hopPhase: hopP, isNight: isNight)
            } else if elapsed < t2 {
                let u = smooth((elapsed - t1) / max(0.1, t2 - t1))
                let bx = m.pos.x + (nudgeX - m.pos.x) * CGFloat(u)
                drawPlainBoxShadow(bx: bx)
                ForestArt.drawGiftBox(ctx: ctx, bottomCenter: CGPoint(x: bx, y: groundY), width: m.w, height: m.h, isNight: isNight, tilt: sin(elapsed * 9.5) * 0.018, drawShadow: false)
                ForestArt.drawHare(ctx: ctx, x: bx - moveDir * dadOffset, y: groundY, s: dadS, facingRight: faceRight, isHopping: false, hopPhase: 0, straining: true, isNight: isNight)
            } else if elapsed < t3 {
                drawPlainBoxShadow(bx: nudgeX)
                ForestArt.drawGiftBox(ctx: ctx, bottomCenter: CGPoint(x: nudgeX, y: groundY), width: m.w, height: m.h, isNight: isNight, tilt: sin(elapsed * 10.5) * 0.014, drawShadow: false)
                ForestArt.drawHare(ctx: ctx, x: nudgeX - moveDir * dadOffset, y: groundY, s: dadS, facingRight: faceRight, isHopping: false, hopPhase: 0, straining: true, isNight: isNight)
                let hu = smooth((elapsed - t2) / max(0.1, t3 - t2))
                let hopP = (hu * 4.5).truncatingRemainder(dividingBy: 1.0)
                let wifeTargetX = nudgeX + moveDir * wifeOffset
                let kidTargetX = nudgeX + moveDir * kidOffset
                let wx = entryEdgeX + (wifeTargetX - entryEdgeX) * CGFloat(hu)
                let kx = (entryEdgeX - moveDir * 0.05 * w) + (kidTargetX - (entryEdgeX - moveDir * 0.05 * w)) * CGFloat(hu)
                let wyCurve = smooth((hu - 0.72) / 0.28)
                let wBaseY = laneY + (groundY - laneY) * CGFloat(wyCurve)
                ForestArt.drawHare(ctx: ctx, x: wx, y: wBaseY - CGFloat(sin(hopP * .pi)) * wifeS * 0.44, s: wifeS, facingRight: faceRight, isHopping: hu < 0.96, hopPhase: hopP, isWife: true, isNight: isNight)
                ForestArt.drawHare(ctx: ctx, x: kx, y: wBaseY - CGFloat(sin(hopP * .pi)) * kidS * 0.46, s: kidS, facingRight: faceRight, isHopping: hu < 0.96, hopPhase: hopP, isDaughter: true, isNight: isNight)
            } else {
                let u = smooth((elapsed - t3) / max(0.1, scene.duration - t3))
                let bx = nudgeX + (exitEdgeX - nudgeX) * CGFloat(u)
                let strideLen = Double(max(14.0, dadS * 1.15))
                let hopP = (Double(abs(bx - nudgeX)) / strideLen).truncatingRemainder(dividingBy: 1.0)
                let bounce = CGFloat(sin(hopP * .pi) * 2.0)
                drawPlainBoxShadow(bx: bx)
                ForestArt.drawGiftBox(ctx: ctx, bottomCenter: CGPoint(x: bx, y: groundY - bounce), width: m.w, height: m.h, isNight: isNight, tilt: sin(elapsed * 5.0) * 0.014, drawShadow: false)
                ForestArt.drawHare(ctx: ctx, x: bx - moveDir * dadOffset, y: groundY, s: dadS, facingRight: faceRight, isHopping: true, hopPhase: hopP, straining: true, isNight: isNight)
                ForestArt.drawHare(ctx: ctx, x: bx + moveDir * wifeOffset, y: groundY, s: wifeS, facingRight: faceRight, isHopping: true, hopPhase: (hopP + 0.3).truncatingRemainder(dividingBy: 1.0), isWife: true, isNight: isNight)
                ForestArt.drawHare(ctx: ctx, x: bx + moveDir * kidOffset, y: groundY + 1, s: kidS, facingRight: faceRight, isHopping: true, hopPhase: (hopP + 0.6).truncatingRemainder(dividingBy: 1.0), isDaughter: true, isNight: isNight)
            }
            return
        }

        let tm = hareAbductTiming(scene.duration)

        func drawBoxFlatShadow(bx: CGFloat) {
            let shW = m.w * 0.94
            let shH = max(3.5, m.h * 0.16)
            ctx.fill(
                Path(ellipseIn: CGRect(x: bx - shW * 0.5, y: groundY - shH * 0.42, width: shW, height: shH)),
                with: .color(Color(red: 0.05, green: 0.11, blue: 0.24).opacity(isNight ? 0.46 : 0.26))
            )
        }

        // LAYER 2: Gift box
        //   t3 ..< beamStart: continuous steady forward haul (ZERO early stop, ZERO skidding!)
        //   beamStart ..< liftStart: sharp STOP the instant the white beam lights them up!
        var curBoxX = m.pos.x
        if elapsed < scene.grabTime {
            curBoxX = m.pos.x
        } else if elapsed < tm.t2 {
            let u = smooth((elapsed - scene.grabTime) / max(0.1, tm.t2 - scene.grabTime))
            curBoxX = m.pos.x + (nudgeX - m.pos.x) * CGFloat(u)
            drawBoxFlatShadow(bx: curBoxX)
            ForestArt.drawGiftBox(ctx: ctx, bottomCenter: CGPoint(x: curBoxX, y: groundY), width: m.w, height: m.h, isNight: isNight, tilt: sin(elapsed * 9.5) * 0.018, drawShadow: false)
        } else if elapsed < tm.t3 {
            // Dad holds at nudgeX while Wife & Daughter run in to hitch up
            curBoxX = nudgeX
            drawBoxFlatShadow(bx: curBoxX)
            ForestArt.drawGiftBox(ctx: ctx, bottomCenter: CGPoint(x: curBoxX, y: groundY), width: m.w, height: m.h, isNight: isNight, tilt: sin(elapsed * 10.5) * 0.014, drawShadow: false)
        } else if elapsed < tm.beamStart {
            // Strictly monotonic forward hauling ALL THE WAY until the exact instant the beam hits!
            // Pure constant steady hauling speed right until the beam interrupts them (zero slowdown, zero waiting!)
            let hu = max(0.0, min(1.0, (elapsed - tm.t3) / max(0.1, tm.beamStart - tm.t3)))
            curBoxX = nudgeX + (abductX - nudgeX) * CGFloat(hu)
            drawBoxFlatShadow(bx: curBoxX)
            ForestArt.drawGiftBox(ctx: ctx, bottomCenter: CGPoint(x: curBoxX, y: groundY), width: m.w, height: m.h, isNight: isNight, tilt: sin(elapsed * 5.2) * 0.012, drawShadow: false)
        } else if elapsed < tm.liftStart {
            // Beam just struck -> box freezes sharply on the spot with a gentle pre-lift hum
            curBoxX = abductX
            drawBoxFlatShadow(bx: curBoxX)
            ForestArt.drawGiftBox(ctx: ctx, bottomCenter: CGPoint(x: curBoxX, y: groundY), width: m.w, height: m.h, isNight: isNight, tilt: sin(elapsed * 15.0) * 0.012, drawShadow: false)
        }

        // LAYER 3: Hare family (hop phase locked to REAL distance traveled -> ZERO skidding, sharp stop on beam!)
        if elapsed < scene.grabTime {
            let u = smooth(elapsed / max(0.1, scene.grabTime))
            let hx = entryEdgeX + (dadStopX - entryEdgeX) * CGFloat(u)
            let hopP = (u * 5.0).truncatingRemainder(dividingBy: 1.0)
            let hy = groundY - CGFloat(sin(hopP * .pi)) * dadS * 0.50
            ForestArt.drawHare(ctx: ctx, x: hx, y: hy, s: dadS, facingRight: faceRight, isHopping: true, hopPhase: hopP, isNight: isNight)
        } else if elapsed < tm.t2 {
            ForestArt.drawHare(ctx: ctx, x: curBoxX - moveDir * dadOffset, y: groundY, s: dadS, facingRight: faceRight, isHopping: false, hopPhase: 0, straining: true, isNight: isNight)
        } else if elapsed < tm.t3 {
            ForestArt.drawHare(ctx: ctx, x: curBoxX - moveDir * dadOffset, y: groundY, s: dadS, facingRight: faceRight, isHopping: false, hopPhase: 0, straining: true, isNight: isNight)

            let hu = smooth((elapsed - tm.t2) / max(0.1, tm.t3 - tm.t2))
            let hopP = (hu * 4.5).truncatingRemainder(dividingBy: 1.0)
            let wifeTargetX = curBoxX + moveDir * wifeOffset
            let kidTargetX = curBoxX + moveDir * kidOffset
            let wx = entryEdgeX + (wifeTargetX - entryEdgeX) * CGFloat(hu)
            let kx = (entryEdgeX - moveDir * 0.05 * w) + (kidTargetX - (entryEdgeX - moveDir * 0.05 * w)) * CGFloat(hu)
            let wyCurve = smooth((hu - 0.72) / 0.28)
            let wBaseY = laneY + (groundY - laneY) * CGFloat(wyCurve)
            let wy = wBaseY - CGFloat(sin(hopP * .pi)) * wifeS * 0.44
            let ky = wBaseY - CGFloat(sin(hopP * .pi)) * kidS * 0.46
            ForestArt.drawHare(ctx: ctx, x: wx, y: wy, s: wifeS, facingRight: faceRight, isHopping: hu < 0.96, hopPhase: hopP, isWife: true, isNight: isNight)
            ForestArt.drawHare(ctx: ctx, x: kx, y: ky, s: kidS, facingRight: faceRight, isHopping: hu < 0.96, hopPhase: hopP, isDaughter: true, isNight: isNight)
        } else if elapsed < tm.beamStart {
            // Keep moving forward continuously RIGHT UNTIL the beam hits them!
            // Hop phase is strictly synced to distance traveled so feet NEVER skid on the snow!
            let traveled = Double(abs(curBoxX - nudgeX))
            let strideLen = Double(max(14.0, dadS * 1.15))
            let hopP = (traveled / strideLen).truncatingRemainder(dividingBy: 1.0)
            ForestArt.drawHare(ctx: ctx, x: curBoxX - moveDir * dadOffset, y: groundY, s: dadS, facingRight: faceRight, isHopping: true, hopPhase: hopP, straining: true, isNight: isNight)
            ForestArt.drawHare(ctx: ctx, x: curBoxX + moveDir * wifeOffset, y: groundY, s: wifeS, facingRight: faceRight, isHopping: true, hopPhase: (hopP + 0.3).truncatingRemainder(dividingBy: 1.0), isWife: true, isNight: isNight)
            ForestArt.drawHare(ctx: ctx, x: curBoxX + moveDir * kidOffset, y: groundY + 1, s: kidS, facingRight: faceRight, isHopping: true, hopPhase: (hopP + 0.6).truncatingRemainder(dividingBy: 1.0), isDaughter: true, isNight: isNight)
        } else if elapsed < tm.liftStart {
            // Beam just illuminated them -> sharp STOP in place, startled gaze straight UP into the white light!
            let lookAmt = smooth((elapsed - tm.beamStart) / 0.35) * 0.92
            ForestArt.drawHare(ctx: ctx, x: abductX - moveDir * dadOffset, y: groundY, s: dadS, facingRight: faceRight, isHopping: false, hopPhase: 0, isNight: isNight, lookUp: lookAmt)
            ForestArt.drawHare(ctx: ctx, x: abductX + moveDir * wifeOffset, y: groundY, s: wifeS, facingRight: faceRight, isHopping: false, hopPhase: 0, isWife: true, isNight: isNight, lookUp: lookAmt)
            ForestArt.drawHare(ctx: ctx, x: abductX + moveDir * kidOffset, y: groundY + 1, s: kidS, facingRight: faceRight, isHopping: false, hopPhase: 0, isDaughter: true, isNight: isNight, lookUp: lookAmt)
        } else if elapsed < tm.returnLand {
            let startDadX = abductX - moveDir * dadOffset
            let startWifeX = abductX + moveDir * wifeOffset
            let dadLookX = abductX - moveDir * (dadS * 0.56)
            let wifeLookX = abductX + moveDir * (wifeS * 0.52)
            let rushU = smooth((elapsed - tm.liftStart) / 1.1)
            let dx = startDadX + (dadLookX - startDadX) * CGFloat(rushU)
            let wx = startWifeX + (wifeLookX - startWifeX) * CGFloat(rushU)
            let lookUpAmt = 0.92 + 0.08 * smooth((elapsed - tm.liftStart) / 0.5)

            ForestArt.drawHare(ctx: ctx, x: dx, y: groundY, s: dadS, facingRight: faceRight, isHopping: rushU < 0.95, hopPhase: (elapsed * 2.0).truncatingRemainder(dividingBy: 1.0), isNight: isNight, lookUp: lookUpAmt)
            ForestArt.drawHare(ctx: ctx, x: wx, y: groundY, s: wifeS, facingRight: faceRight, isHopping: rushU < 0.95, hopPhase: (elapsed * 2.0 + 0.3).truncatingRemainder(dividingBy: 1.0), isWife: true, isNight: isNight, lookUp: lookUpAmt)
        } else {
            let fleeDur = max(0.1, (tm.zipStart - 1.4) - tm.returnLand)
            let fu = smooth((elapsed - tm.returnLand) / fleeDur)
            if fu < 1.0 {
                let startDadX = abductX - moveDir * (dadS * 0.56)
                let startWifeX = abductX + moveDir * (wifeS * 0.52)
                let dx = startDadX + (exitEdgeX - startDadX) * CGFloat(fu)
                let wx = startWifeX + ((exitEdgeX + moveDir * 0.06 * w) - startWifeX) * CGFloat(fu)
                let hp = (elapsed * 2.6).truncatingRemainder(dividingBy: 1.0)
                let db = CGFloat(sin(hp * .pi)) * dadS * 0.42
                let wb = CGFloat(sin(((hp + 0.35).truncatingRemainder(dividingBy: 1.0)) * .pi)) * wifeS * 0.38
                ForestArt.drawHare(ctx: ctx, x: dx, y: groundY - db, s: dadS, facingRight: faceRight, isHopping: true, hopPhase: hp, isNight: isNight)
                ForestArt.drawHare(ctx: ctx, x: wx, y: groundY - wb, s: wifeS, facingRight: faceRight, isHopping: true, hopPhase: (hp + 0.35).truncatingRemainder(dividingBy: 1.0), isWife: true, isNight: isNight, holdingKid: true)
            }
        }


    }
}
