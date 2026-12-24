import Cocoa
import SwiftUI
import ServiceManagement

private struct ForestChaosRNG {
    private var state: UInt64
    private var counter: UInt64 = 0

    init() {
        let nanos = UInt64(Date().timeIntervalSinceReferenceDate * 1_000_000_000.0)
        state = nanos ^ UInt64.random(in: 0...UInt64.max) ^ 0x9E3779B97F4A7C15
    }

    mutating func nextUInt64() -> UInt64 {
        counter &+= 1
        let liveEntropy = UInt64.random(in: 0...UInt64.max)
        state &+= 0x9E3779B97F4A7C15
        var z = state ^ (liveEntropy &+ (counter &* 0xBF58476D1CE4E5B9))
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }

    mutating func nextUnit() -> Double {
        Double(nextUInt64() >> 11) / Double(1 << 53)
    }

    mutating func bool(_ trueProb: Double = 0.5) -> Bool {
        nextUnit() < trueProb
    }

    mutating func range(_ lo: Double, _ hi: Double) -> Double {
        lo + (hi - lo) * nextUnit()
    }

    mutating func shuffledIndices(count: Int, avoidingFirst last: Int?) -> [Int] {
        var arr = Array(0..<count)
        guard count > 1 else { return arr }
        for i in stride(from: count - 1, through: 1, by: -1) {
            let j = Int(nextUInt64() % UInt64(i + 1))
            arr.swapAt(i, j)
        }
        if let last = last, arr.first == last {
            let swapIdx = 1 + Int(nextUInt64() % UInt64(count - 1))
            arr.swapAt(0, swapIdx)
        }
        return arr
    }

    mutating func pickIndex(count: Int, avoiding last: Int?) -> Int {
        guard count > 1 else { return 0 }
        var idx = Int(nextUInt64() % UInt64(count))
        if let last = last, idx == last {
            idx = (idx + 1 + Int(nextUInt64() % UInt64(count - 1))) % count
        }
        return idx
    }
}

private enum CycleStep: Int, CaseIterable {
    case santa = 0       // ~12s
    case fox = 1         // ~10s
    case ufo1 = 2        // ~16s
    case wolf = 3        // ~9s
    case boar = 4        // ~9s
    case bear = 5        // ~11s
    case hareFamily = 6  // ~32s (night+clear)

    var nextStep: CycleStep {
        let all = Self.allCases
        return all[(rawValue + 1) % all.count]
    }
}

private enum ScheduledPauseKind {
    case plane
    case mysteriousStar
    case mainOwl
    case distantOwl
    case distantAnimal
}

private struct ScheduledPauseEvent {
    let kind: ScheduledPauseKind
    var fireDate: Date
    let fractionOfPause: Double
}

final class HolidayForestController: ObservableObject {
    @Published var appLanguage: AppLanguage = .en
    @Published var timeOfDay: TimeOfDay = .night
    @Published var weatherMode: WeatherMode = .snowy
    @Published var showGarlands: Bool = true
    @Published var showRedStar: Bool = true
    @Published var shootingStarsEnabled: Bool = true
    @Published var showDesktopWallpaper: Bool = true
    @Published var snowAmount: SnowAmount = .normal

    @Published var heroesEnabled: Bool = true
    // Continuous intensity slider: 0.0 = 12 hours (min), 0.5 = ~1h 33m (default), 1.0 = 12 minutes (max)
    @Published var forestIntensity: Double = 0.5

    // Indices of red gift boxes currently sitting on the snow (0=tiny .. 4=huge)
    @Published var presentBoxes: Set<Int> = []
    @Published var boxOffsetsX: [CGFloat] = [0.048, 0.188, -0.107, 0.379, -0.346]
    @Published var boxOffsetsY: [CGFloat] = [0.032, 0.029,  0.029, 0.026,  0.026]
    @Published var activeScene: ActiveStoryScene? = nil
    @Published var activeOwl: OwlVisit? = nil
    @Published var activeDistantOwl: OwlVisit? = nil
    @Published var activeDistantAnimal: DistantAnimalVisit? = nil
    @Published var activeShootingStar: ShootingStarVisit? = nil
    @Published var activeUFO: UFOVisit? = nil
    @Published var activeSkyMover: SkyMoverVisit? = nil

    @Published var autoUpdateEnabled: Bool = true
    @Published var pendingUpdateVersion: String? = nil
    @Published var showSettings: Bool = false
    @Published var isFullscreenPreview: Bool = false

    @Published var paypalCopied: Bool = false
    @Published var isHoveringPayPal: Bool = false
    let paypalEmail: String = "infiniti.enterprise@outlook.com"

    var showSnow: Bool { weatherMode == .snowy }
    var isNight: Bool { timeOfDay == .night }

    var isAnyForestAmbientActive: Bool {
        activeOwl != nil || activeDistantOwl != nil || activeDistantAnimal != nil || activeUFO != nil
    }

    var isAnyUFOActive: Bool {
        activeUFO != nil || (activeScene?.actor == .hareFamily && isNight && !showSnow)
    }

    var onLanguageChange: (() -> Void)?
    var onWallpaperVisibilityChange: (() -> Void)?
    var onMenuRefresh: (() -> Void)?
    var onSettingsResetSize: (() -> Void)?
    var settingsWindowProvider: (() -> NSWindow?)?

    // Base escalating pauses for 12-min (720s) max loop:
    // Sum = 615s + ~100s animations + 5s initial = 720s (exact 12 min!)
    private let basePausesAfterStep: [CycleStep: TimeInterval] = [
        .santa:      31.0,  // -> fox
        .fox:        50.0,  // -> ufo1
        .ufo1:       68.0,  // -> wolf
        .wolf:       87.0,  // -> boar
        .boar:       106.0, // -> bear
        .bear:       124.0, // -> hareFamily
        .hareFamily: 149.0  // -> santa (new loop)
    ]
    private let basePauseSum: TimeInterval = 615.0
    private let baseAnimSum: TimeInterval = 100.0
    private let minCycleSeconds: TimeInterval = 720.0    // 12 min (intensity = 1.0)
    private let maxCycleSeconds: TimeInterval = 43200.0  // 12 hours (intensity = 0.0)

    private var pendingUpdateAppURL: URL? = nil
    private var isCheckingUpdate: Bool = false
    private var updateCheckTimer: Timer?
    private var storyTimer: Timer?
    private var rng = ForestChaosRNG()

    private var nextStep: CycleStep = .santa
    private var lastCompletedStep: CycleStep? = nil
    private var stepWaitStartedAt: Date? = nil
    private var stepWaitDuration: TimeInterval = 0
    private var nextStepDate: Date? = nil
    private var santaPlacedBoxes: Bool = false
    private var sceneStoleBox: Bool = false

    // Guaranteed scheduled events per cycle: 3 planes, 3 mysterious stars, 2 owls (clear night), 1 distant animal (any night)
    private var pauseEvents: [ScheduledPauseEvent] = []

    // Completely independent shooting stars (clear night ONLY, always active)
    private var nextShootingStarDate: Date? = nil

    private var paypalCopyResetTask: DispatchWorkItem?
    private var lastActorFromLeft: Bool? = nil
    private var lastMainPerchIdx: Int? = nil
    private var lastDistantPerchIdx: Int? = nil
    private var lastDistantRouteIdx: Int? = nil
    private var distantOwlBag: [Int] = []
    private var distantAnimalBag: [Int] = []
    private var ufoSpotBag: [Int] = []
    private var lastUfoSpotIdx: Int? = nil
    private var lastUfoExitIdx: Int? = nil
    private var lastHareUfoEntryIdx: Int? = nil

    private let ufoSpots: [(Double, Double, Double)] = [
        (0.17, 0.720, 0.017), (0.27, 0.706, 0.015), (0.34, 0.698, 0.014),
        (0.66, 0.700, 0.014), (0.74, 0.710, 0.015), (0.84, 0.722, 0.017)
    ]

    private let mainOwlPerches: [(Double, Double)] = [
        ( 0.19, 0.58), (-0.19, 0.58), ( 0.25, 0.44),
        (-0.25, 0.44), ( 0.14, 0.69), (-0.14, 0.69)
    ]

    private let distantOwlPerches: [(Double, Double, Double, Double)] = [
        (0.05, 0.525, 0.032, 0.0), (0.14, 0.555, 0.025, 0.9),
        (0.21, 0.605, 0.022, 1.8), (0.26, 0.600, 0.019, 2.8),
        (0.33, 0.608, 0.018, 3.5), (0.67, 0.614, 0.018, 4.2),
        (0.74, 0.582, 0.020, 4.9), (0.80, 0.548, 0.024, 5.6),
        (0.87, 0.545, 0.028, 3.9), (0.95, 0.515, 0.032, 4.8)
    ]

    private let distantAnimalRoutes: [(Double, Double, Double, Double, TimeInterval)] = [
        (-0.04, 0.48, 0.742, 0.016, 7.0), ( 0.06, 0.49, 0.748, 0.017, 6.4),
        ( 0.14, 0.47, 0.736, 0.015, 5.6), ( 0.52, 1.04, 0.742, 0.016, 7.0),
        ( 0.51, 0.94, 0.748, 0.017, 6.4), ( 0.53, 0.86, 0.736, 0.015, 5.6)
    ]

    init() {
        let ud = UserDefaults.standard
        if let rl = ud.string(forKey: "hf_lang"), let l = AppLanguage(rawValue: rl) { appLanguage = l }
        ud.set([appLanguage.rawValue], forKey: "AppleLanguages")
        if let td = ud.string(forKey: "hf_time"), let x = TimeOfDay(rawValue: td) { timeOfDay = x }
        if let wm = ud.string(forKey: "hf_weather"), let x = WeatherMode(rawValue: wm) { weatherMode = x }
        if ud.object(forKey: "hf_wallpaper") != nil { showDesktopWallpaper = ud.bool(forKey: "hf_wallpaper") }
        if let sa = ud.string(forKey: "hf_snow_amt"), let x = SnowAmount(rawValue: sa) { snowAmount = x }
        if ud.object(forKey: "hf_heroes_enabled") != nil { heroesEnabled = ud.bool(forKey: "hf_heroes_enabled") }
        if ud.object(forKey: "hf_intensity") != nil {
            forestIntensity = max(0.0, min(1.0, ud.double(forKey: "hf_intensity")))
        } else {
            forestIntensity = 0.5
        }
        if ud.object(forKey: "hf_auto_update") != nil { autoUpdateEnabled = ud.bool(forKey: "hf_auto_update") }

        showGarlands = true
        showRedStar = true
        shootingStarsEnabled = true

        scheduleAutoUpdateChecks()
        startScheduler()
    }

    // Smooth logarithmic curve: 1.0 -> 12 min, 0.5 -> ~1h 33m, 0.0 -> 12 hours
    var cycleTargetSeconds: TimeInterval {
        let ratio = maxCycleSeconds / minCycleSeconds
        return minCycleSeconds * pow(ratio, 1.0 - max(0.0, min(1.0, forestIntensity)))
    }

    private var pauseScaleFactor: Double {
        let targetPause = max(basePauseSum, cycleTargetSeconds - baseAnimSum)
        return targetPause / basePauseSum
    }

    private func scaledPause(after step: CycleStep) -> TimeInterval {
        let base = basePausesAfterStep[step] ?? 60.0
        return base * pauseScaleFactor
    }

    func formattedCycleDuration() -> String {
        let totalSec = Int(round(cycleTargetSeconds))
        let totalMin = max(1, (totalSec + 30) / 60)
        let hours = totalMin / 60
        let mins = totalMin % 60
        let lang = appLanguage
        if hours == 0 {
            return L10n.t(lang, "\(mins) min", "\(mins) хв", "\(mins) мин")
        } else if mins == 0 {
            return L10n.t(lang, "\(hours) h", "\(hours) год", "\(hours) ч")
        } else {
            return L10n.t(lang, "\(hours) h \(mins) min", "\(hours) год \(mins) хв", "\(hours) ч \(mins) мин")
        }
    }

    func setLanguage(_ lang: AppLanguage) {
        guard appLanguage != lang else { return }
        appLanguage = lang
        UserDefaults.standard.set(lang.rawValue, forKey: "hf_lang")
        UserDefaults.standard.set([lang.rawValue], forKey: "AppleLanguages")
        onLanguageChange?()
    }

    func setTimeOfDay(_ mode: TimeOfDay) {
        guard timeOfDay != mode else { return }
        timeOfDay = mode
        UserDefaults.standard.set(mode.rawValue, forKey: "hf_time")
        if !isNight {
            clearForestAmbient()
            if activeSkyMover != nil { activeSkyMover = nil }
            pauseEvents.removeAll()
            if activeShootingStar != nil { activeShootingStar = nil }
            nextShootingStarDate = nil
        } else if !showSnow {
            nextShootingStarDate = Date().addingTimeInterval(rng.range(12.0, 22.0))
        }
        onMenuRefresh?()
    }

    func setWeatherMode(_ mode: WeatherMode) {
        guard weatherMode != mode else { return }
        weatherMode = mode
        UserDefaults.standard.set(mode.rawValue, forKey: "hf_weather")
        if showSnow || !isNight {
            if activeUFO != nil { activeUFO = nil }
            if activeOwl != nil { activeOwl = nil }
            if activeDistantOwl != nil { activeDistantOwl = nil }
            if activeSkyMover != nil { activeSkyMover = nil }
            pauseEvents.removeAll { $0.kind != .distantAnimal }
            if activeShootingStar != nil { activeShootingStar = nil }
            nextShootingStarDate = nil
        } else {
            nextShootingStarDate = Date().addingTimeInterval(rng.range(12.0, 22.0))
        }
        onMenuRefresh?()
    }

    func setSnowAmount(_ amt: SnowAmount) {
        snowAmount = amt
        UserDefaults.standard.set(amt.rawValue, forKey: "hf_snow_amt")
        onMenuRefresh?()
    }

    func setShowDesktopWallpaper(_ v: Bool) {
        showDesktopWallpaper = v
        UserDefaults.standard.set(v, forKey: "hf_wallpaper")
        onWallpaperVisibilityChange?()
        onMenuRefresh?()
    }

    func setHeroesEnabled(_ v: Bool) {
        guard heroesEnabled != v else { return }
        heroesEnabled = v
        UserDefaults.standard.set(v, forKey: "hf_heroes_enabled")
        if v {
            restartCycleFromSanta()
        } else {
            activeScene = nil
            presentBoxes.removeAll()
            clearForestAmbient()
            if activeSkyMover != nil { activeSkyMover = nil }
            pauseEvents.removeAll()
            nextStepDate = nil
            lastCompletedStep = nil
            stepWaitStartedAt = nil
            stepWaitDuration = 0
        }
        onMenuRefresh?()
    }

    func setForestIntensity(_ value: Double) {
        let clamped = max(0.0, min(1.0, value))
        guard abs(clamped - forestIntensity) > 0.0005 else { return }
        forestIntensity = clamped
        UserDefaults.standard.set(clamped, forKey: "hf_intensity")

        // Smoothly rescale pending pause wait & scheduled events without breaking order!
        if heroesEnabled, activeScene == nil, activeUFO == nil,
           let lastStep = lastCompletedStep,
           let started = stepWaitStartedAt, stepWaitDuration > 0 {
            let now = Date()
            let elapsed = max(0.0, now.timeIntervalSince(started))
            let progress = min(0.99, elapsed / stepWaitDuration)
            let newFullWait = scaledPause(after: lastStep)
            let remaining = max(1.0, newFullWait * (1.0 - progress))
            let newStart = now.addingTimeInterval(-newFullWait * progress)
            stepWaitDuration = newFullWait
            stepWaitStartedAt = newStart
            nextStepDate = now.addingTimeInterval(remaining)

            pauseEvents = pauseEvents.map { ev in
                let target = newStart.addingTimeInterval(newFullWait * ev.fractionOfPause)
                let clampedDate = max(now.addingTimeInterval(0.5), min(now.addingTimeInterval(max(0.5, remaining - 2.0)), target))
                return ScheduledPauseEvent(kind: ev.kind, fireDate: clampedDate, fractionOfPause: ev.fractionOfPause)
            }.sorted { $0.fireDate < $1.fireDate }
        }
    }

    private func clearForestAmbient() {
        if activeOwl != nil { activeOwl = nil }
        if activeDistantOwl != nil { activeDistantOwl = nil }
        if activeDistantAnimal != nil { activeDistantAnimal = nil }
        if activeUFO != nil { activeUFO = nil }
    }

    private func restartCycleFromSanta() {
        activeScene = nil
        clearForestAmbient()
        if activeSkyMover != nil { activeSkyMover = nil }
        pauseEvents.removeAll()
        presentBoxes.removeAll()
        santaPlacedBoxes = false
        sceneStoleBox = false
        nextStep = .santa
        lastCompletedStep = nil
        stepWaitStartedAt = nil
        stepWaitDuration = 0
        // Santa ALWAYS appears 5 seconds after launch / re-enable regardless of intensity slider!
        nextStepDate = Date().addingTimeInterval(5.0)
    }

    private func scheduleNextStep(after completed: CycleStep, now: Date) {
        lastCompletedStep = completed
        nextStep = completed.nextStep

        let wait = scaledPause(after: completed)
        stepWaitStartedAt = now
        stepWaitDuration = wait
        nextStepDate = now.addingTimeInterval(wait)

        pauseEvents.removeAll()
        guard isNight else { return }

        func addEvent(_ kind: ScheduledPauseKind, frac: Double, minDelay: TimeInterval = 0.0) {
            let offset = max(minDelay, wait * frac)
            if offset < wait - 1.0 {
                pauseEvents.append(ScheduledPauseEvent(kind: kind, fireDate: now.addingTimeInterval(offset), fractionOfPause: frac))
            }
        }

        let clearNight = !showSnow
        switch completed {
        case .santa:
            if clearNight { addEvent(.mysteriousStar, frac: 0.30, minDelay: 8.0) }
        case .fox:
            if clearNight { addEvent(.plane, frac: 0.22) }
        case .ufo1:
            if clearNight { addEvent(.mainOwl, frac: 0.62) }
        case .wolf:
            if clearNight { addEvent(.mysteriousStar, frac: 0.30) }
            addEvent(.distantAnimal, frac: 0.68) // Night (both clear and snowy!)
        case .boar:
            if clearNight { addEvent(.plane, frac: 0.14) }
        case .bear:
            if clearNight { addEvent(.mysteriousStar, frac: 0.28) }
            if clearNight { addEvent(.distantOwl, frac: 0.68) }
        case .hareFamily:
            if clearNight { addEvent(.plane, frac: 0.12) }
        }
        pauseEvents.sort { $0.fireDate < $1.fireDate }
    }

    private func launchPauseEvent(_ kind: ScheduledPauseKind) {
        guard heroesEnabled && isNight else { return }
        switch kind {
        case .plane:
            if !showSnow && activeSkyMover == nil { launchSkyMover(isPlane: true) }
        case .mysteriousStar:
            if !showSnow && activeSkyMover == nil && !isAnyUFOActive { launchSkyMover(isPlane: false) }
        case .mainOwl:
            if !showSnow && !isAnyForestAmbientActive { launchMainOwl() }
        case .distantOwl:
            if !showSnow && !isAnyForestAmbientActive { launchDistantOwl() }
        case .distantAnimal:
            if !isAnyForestAmbientActive { launchDistantAnimal() }
        }
    }

    private func launchStep(_ step: CycleStep, now: Date) {
        if step == .ufo1 {
            if isNight && !showSnow {
                launchUFO1()
            } else {
                scheduleNextStep(after: .ufo1, now: now)
            }
            return
        }

        let actor: StoryActor
        switch step {
        case .santa:      actor = .santa
        case .fox:        actor = .fox
        case .wolf:       actor = .wolf
        case .boar:       actor = .boar
        case .bear:       actor = .bear
        case .hareFamily: actor = .hareFamily
        case .ufo1:       return
        }
        launchActor(actor)
    }

    private func launchUFO1() {
        clearForestAmbient()
        if let sm = activeSkyMover, !sm.isAirplane { activeSkyMover = nil }
        if ufoSpotBag.isEmpty {
            ufoSpotBag = rng.shuffledIndices(count: ufoSpots.count, avoidingFirst: lastUfoSpotIdx)
        }
        let sIdx = ufoSpotBag.removeFirst()
        lastUfoSpotIdx = sIdx
        let (hoverX, animalY, animalScale) = ufoSpots[sIdx]
        let hoverY = rng.range(0.29, 0.42)

        var entryX: Double
        let entryY = rng.range(0.05, 0.22)
        if hoverX < 0.5 {
            entryX = rng.bool(0.65) ? rng.range(0.04, 0.24) : rng.range(0.62, 0.94)
        } else {
            entryX = rng.bool(0.65) ? rng.range(0.78, 0.96) : rng.range(0.06, 0.36)
        }
        if abs(entryX - 0.50) < 0.10 && abs(entryY - 0.16) < 0.10 {
            entryX = entryX < 0.50 ? 0.30 : 0.70
        }

        let exitVectors: [(Double, Double)] = [
            (-1.20, -0.55), (-0.85, -0.95), (-0.22, -1.15),
            ( 0.24, -1.15), ( 0.85, -0.95), ( 1.20, -0.55)
        ]
        let eIdx = rng.pickIndex(count: exitVectors.count, avoiding: lastUfoExitIdx)
        lastUfoExitIdx = eIdx
        let (exDir, eyDir) = exitVectors[eIdx]
        let approachDur = rng.range(9.6, 10.6)
        let freezeStart = approachDur - rng.range(1.5, 2.2)
        let beamStart = approachDur + 0.35
        let liftEnd = beamStart + rng.range(3.6, 4.3)
        let beamEnd = liftEnd + 0.55

        activeUFO = UFOVisit(
            startTime: Date(),
            entryX: entryX, entryY: entryY,
            hoverX: hoverX, hoverY: hoverY,
            animalGroundY: animalY, animalScaleFrac: animalScale,
            animalEnterFromLeft: (hoverX < 0.5 ? rng.bool(0.65) : rng.bool(0.35)),
            exitX: hoverX + exDir * 1.15, exitY: hoverY + eyDir * 0.95,
            approachDur: approachDur, freezeStart: freezeStart,
            beamStart: beamStart, liftEnd: liftEnd,
            beamEnd: beamEnd, duration: beamEnd + 0.82
        )
        nextStepDate = nil
    }

    private func launchSkyMover(isPlane: Bool) {
        let leftToRight = rng.bool(0.5)
        let baseY = rng.range(0.05, 0.34)
        let slope = rng.range(-0.08, 0.08)
        let dur = isPlane ? rng.range(90.0, 102.0) : rng.range(11.0, 14.0)
        let vanishAt: Double? = (!isPlane && rng.bool(0.65)) ? rng.range(0.36, 0.76) : nil

        activeSkyMover = SkyMoverVisit(
            startTime: Date(),
            startX: leftToRight ? -0.04 : 1.04, startY: max(0.03, min(0.40, baseY)),
            endX: leftToRight ? 1.04 : -0.04, endY: max(0.03, min(0.42, baseY + slope)),
            duration: dur, isAirplane: isPlane,
            blinkPhase: rng.range(0.0, .pi * 2.0), vanishAtFrac: vanishAt
        )
    }

    private func launchMainOwl() {
        let idx = rng.pickIndex(count: mainOwlPerches.count, avoiding: lastMainPerchIdx)
        lastMainPerchIdx = idx
        let (ox, oy) = mainOwlPerches[idx]
        let fromLeft = rng.bool(0.5)
        let flyIn = rng.range(2.2, 3.0)
        let perchDur = rng.range(5.4, 7.8)
        activeOwl = OwlVisit(
            startTime: Date(), fromLeft: fromLeft,
            exitLeft: rng.bool(0.45) ? fromLeft : !fromLeft,
            perchXFrac: ox, perchYFrac: oy, scaleFrac: rng.range(0.058, 0.068),
            flyInDur: flyIn, perchEnd: flyIn + perchDur,
            duration: flyIn + perchDur + rng.range(2.2, 3.0), isDistant: false, treePhase: 0.0
        )
    }

    private func launchDistantOwl() {
        if distantOwlBag.isEmpty {
            distantOwlBag = rng.shuffledIndices(count: distantOwlPerches.count, avoidingFirst: lastDistantPerchIdx)
        }
        let idx = distantOwlBag.removeFirst()
        lastDistantPerchIdx = idx
        let (px, py, sc, ph) = distantOwlPerches[idx]
        let onLeft = px < 0.5
        let flyIn = rng.range(2.4, 3.4)
        let perchDur = rng.range(5.0, 8.2)
        activeDistantOwl = OwlVisit(
            startTime: Date(),
            fromLeft: rng.bool(0.70) ? onLeft : !onLeft,
            exitLeft: rng.bool(0.55) ? onLeft : !onLeft,
            perchXFrac: px, perchYFrac: py, scaleFrac: sc,
            flyInDur: flyIn, perchEnd: flyIn + perchDur,
            duration: flyIn + perchDur + rng.range(2.4, 3.4), isDistant: true, treePhase: ph
        )
    }

    private func launchDistantAnimal() {
        if distantAnimalBag.isEmpty {
            distantAnimalBag = rng.shuffledIndices(count: distantAnimalRoutes.count, avoidingFirst: lastDistantRouteIdx)
        }
        let idx = distantAnimalBag.removeFirst()
        lastDistantRouteIdx = idx
        let (xa, xb, yf, sc, baseDur) = distantAnimalRoutes[idx]
        let fromLeft = rng.bool(0.5)
        activeDistantAnimal = DistantAnimalVisit(
            startTime: Date(), fromLeft: fromLeft,
            startXFrac: fromLeft ? xa : xb, endXFrac: fromLeft ? xb : xa,
            yFrac: yf, scaleFrac: sc * rng.range(0.90, 1.12),
            duration: baseDur * rng.range(0.86, 1.16)
        )
    }

    private func launchShootingStar() {
        guard isNight && !showSnow else { return }
        let leftToRight = rng.bool(0.5)
        let depth = rng.range(0.45, 1.18)
        let sx = leftToRight ? rng.range(0.05, 0.56) : rng.range(0.44, 0.95)
        let sy = rng.range(0.04, 0.28)
        let dx = (leftToRight ? 1.0 : -1.0) * rng.range(0.16, 0.36) * depth
        let dy = rng.range(0.10, 0.25) * depth
        activeShootingStar = ShootingStarVisit(
            startTime: Date(),
            startX: sx, startY: sy, endX: sx + dx, endY: sy + dy,
            depthScale: depth, duration: rng.range(0.95, 1.55)
        )
    }

    private func launchActor(_ actor: StoryActor) {
        santaPlacedBoxes = false
        sceneStoleBox = false
        if actor == .santa { presentBoxes.removeAll() }
        if actor == .hareFamily {
            if activeUFO != nil { activeUFO = nil }
            if activeDistantAnimal != nil { activeDistantAnimal = nil }
            if isNight && !showSnow, let sm = activeSkyMover, !sm.isAirplane { activeSkyMover = nil }
        }

        let fromLeft = lastActorFromLeft.map { rng.bool(0.58) ? !$0 : rng.bool(0.5) } ?? rng.bool(0.5)
        let exitLeft = !fromLeft
        lastActorFromLeft = fromLeft

        let jitter = rng.range(0.95, 1.05)
        let baseDur = (actor == .hareFamily && (!isNight || showSnow)) ? 17.5 : actor.baseDuration
        let grabTime: TimeInterval
        switch actor {
        case .santa:      grabTime = 5.2 * jitter
        case .bear:       grabTime = 4.9 * jitter
        case .hareFamily: grabTime = 3.8 * jitter
        default:          grabTime = 4.2 * jitter
        }

        let entryPool: [(Double, Double)] = exitLeft
            ? [(0.34, 0.08), (0.56, 0.07), (0.76, 0.12), (0.94, 0.22), (0.68, 0.18)]
            : [(0.66, 0.08), (0.44, 0.07), (0.24, 0.12), (0.06, 0.22), (0.32, 0.18)]
        let enIdx = rng.pickIndex(count: entryPool.count, avoiding: lastHareUfoEntryIdx)
        lastHareUfoEntryIdx = enIdx
        let exitVectors: [(Double, Double)] = [
            (-1.25, -0.45), (-0.88, -0.92), (-0.25, -1.12),
            ( 0.25, -1.12), ( 0.88, -0.92), ( 1.25, -0.45)
        ]
        let ueIdx = rng.pickIndex(count: exitVectors.count, avoiding: lastUfoExitIdx)
        lastUfoExitIdx = ueIdx

        activeScene = ActiveStoryScene(
            actor: actor, startTime: Date(), duration: baseDur * jitter,
            fromLeft: fromLeft, exitLeft: exitLeft,
            grabTime: grabTime, pauseDur: rng.range(0.55, 0.90),
            hideBehindTree: false, eatPineXFrac: exitLeft ? 0.14 : 0.87,
            ufoEntryX: max(0.03, min(0.97, entryPool[enIdx].0 + rng.range(-0.03, 0.03))),
            ufoEntryY: max(0.05, min(0.28, entryPool[enIdx].1 + rng.range(-0.02, 0.03))),
            ufoExitX: 0.50 + exitVectors[ueIdx].0 * 1.10,
            ufoExitY: 0.30 + exitVectors[ueIdx].1 * 0.95
        )
        nextStepDate = nil
    }

    private func startScheduler() {
        if heroesEnabled { restartCycleFromSanta() }
        if isNight && !showSnow {
            nextShootingStarDate = Date().addingTimeInterval(rng.range(12.0, 22.0))
        }

        storyTimer?.invalidate()
        storyTimer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            let now = Date()

            // 1. Completely independent shooting stars (clear night ONLY, slightly rarer)
            if self.isNight && !self.showSnow {
                if let st = self.activeShootingStar, now.timeIntervalSince(st.startTime) >= st.duration {
                    self.activeShootingStar = nil
                    self.nextShootingStarDate = now.addingTimeInterval(self.rng.range(24.0, 52.0))
                } else if self.activeShootingStar == nil {
                    if let next = self.nextShootingStarDate {
                        if now >= next {
                            self.launchShootingStar()
                            self.nextShootingStarDate = nil
                        }
                    } else {
                        self.nextShootingStarDate = now.addingTimeInterval(self.rng.range(24.0, 52.0))
                    }
                }
            } else if self.activeShootingStar != nil {
                self.activeShootingStar = nil
            }

            // 2. Holiday Forest lifecycle (gated strictly by heroesEnabled)
            guard self.heroesEnabled else { return }

            if let sm = self.activeSkyMover {
                let smElapsed = now.timeIntervalSince(sm.startTime)
                let vanishedEarly = sm.vanishAtFrac.map { smElapsed >= sm.duration * min(0.96, $0 + 0.05) } ?? false
                let conflictWithUFO = (!sm.isAirplane && self.isAnyUFOActive)
                if smElapsed >= sm.duration || vanishedEarly || conflictWithUFO || !self.isNight || self.showSnow {
                    self.activeSkyMover = nil
                }
            }

            if let owl = self.activeOwl, (now.timeIntervalSince(owl.startTime) >= owl.duration || !self.isNight || self.showSnow) {
                self.activeOwl = nil
            }
            if let dOwl = self.activeDistantOwl, (now.timeIntervalSince(dOwl.startTime) >= dOwl.duration || !self.isNight || self.showSnow) {
                self.activeDistantOwl = nil
            }
            if let dist = self.activeDistantAnimal, (now.timeIntervalSince(dist.startTime) >= dist.duration || !self.isNight) {
                self.activeDistantAnimal = nil
            }

            while let first = self.pauseEvents.first, now >= first.fireDate {
                self.pauseEvents.removeFirst()
                self.launchPauseEvent(first.kind)
            }

            if let scene = self.activeScene {
                let elapsed = now.timeIntervalSince(scene.startTime)
                if scene.actor == .santa && !self.santaPlacedBoxes && elapsed >= scene.grabTime {
                    self.santaPlacedBoxes = true
                    self.presentBoxes = [0, 1, 2, 3, 4]
                }
                if scene.actor != .santa && !self.sceneStoleBox {
                    if elapsed >= scene.grabTime, let boxIdx = scene.actor.targetBoxIndex {
                        self.sceneStoleBox = true
                        self.presentBoxes.remove(boxIdx)
                    }
                }
                if elapsed >= scene.duration {
                    let doneStep = self.nextStep
                    self.activeScene = nil
                    self.scheduleNextStep(after: doneStep, now: now)
                }
            } else if let ufo = self.activeUFO {
                if now.timeIntervalSince(ufo.startTime) >= ufo.duration || !self.isNight || self.showSnow {
                    self.activeUFO = nil
                    self.scheduleNextStep(after: .ufo1, now: now)
                }
            } else if let next = self.nextStepDate {
                if now >= next { self.launchStep(self.nextStep, now: now) }
            } else {
                self.scheduleNextStep(after: .ufo1, now: now)
            }
        }
    }

    func setAutoUpdate(_ enabled: Bool) {
        autoUpdateEnabled = enabled
        UserDefaults.standard.set(enabled, forKey: "hf_auto_update")
        if enabled { checkForUpdatesSilently() }
    }

    func isLaunchAtLoginEnabled() -> Bool {
        if #available(macOS 13.0, *) { return SMAppService.mainApp.status == .enabled }
        return false
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        guard #available(macOS 13.0, *) else { return }
        do {
            if enabled {
                if SMAppService.mainApp.status != .enabled { try SMAppService.mainApp.register() }
            } else {
                if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() }
            }
        } catch {
            let alert = NSAlert()
            alert.messageText = L10n.t(appLanguage, "Launch at Login", "Автозапуск", "Автозапуск")
            alert.informativeText = L10n.t(
                appLanguage,
                "Move «Праздничный лес.app» to Applications for reliable launch at login.\n(\(error.localizedDescription))",
                "Перенесіть «Праздничный лес.app» у папку «Програми» для надійного автозапуску.\n(\(error.localizedDescription))",
                "Перенесите «Праздничный лес.app» в папку «Программы» для надёжного автозапуска.\n(\(error.localizedDescription))"
            )
            if let sw = settingsWindowProvider?(), sw.isVisible {
                alert.beginSheetModal(for: sw, completionHandler: nil)
            } else {
                alert.runModal()
            }
        }
        objectWillChange.send()
        onMenuRefresh?()
    }

    private func disableLaunchAtLoginSilently() {
        guard #available(macOS 13.0, *) else { return }
        let status = SMAppService.mainApp.status
        if status == .enabled || status == .requiresApproval {
            try? SMAppService.mainApp.unregister()
        }
        objectWillChange.send()
        onMenuRefresh?()
    }

    func copyPayPalEmail() {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(paypalEmail, forType: .string)
        paypalCopied = true
        paypalCopyResetTask?.cancel()
        let task = DispatchWorkItem { [weak self] in self?.paypalCopied = false }
        paypalCopyResetTask = task
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.4, execute: task)
    }

    func promptResetToDefaults() {
        let lang = appLanguage
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = L10n.t(lang, "Reset Settings?", "Скинути налаштування?", "Сбросить настройки?")
        alert.informativeText = L10n.t(
            lang,
            "All settings will be restored to defaults.",
            "Усі налаштування буде повернуто до стандартних значень.",
            "Все настройки будут возвращены к значениям по умолчанию."
        )
        alert.addButton(withTitle: L10n.t(lang, "Reset", "Скинути", "Сбросить"))
        alert.addButton(withTitle: L10n.t(lang, "Cancel", "Скасувати", "Отмена"))
        if alert.runModal() == .alertFirstButtonReturn {
            appLanguage = .en
            timeOfDay = .night
            weatherMode = .snowy
            snowAmount = .normal
            showGarlands = true
            showRedStar = true
            shootingStarsEnabled = true
            showDesktopWallpaper = true
            heroesEnabled = true
            forestIntensity = 0.5
            autoUpdateEnabled = true

            let ud = UserDefaults.standard
            ud.set("en", forKey: "hf_lang")
            ud.set(["en"], forKey: "AppleLanguages")
            ud.set(TimeOfDay.night.rawValue, forKey: "hf_time")
            ud.set(WeatherMode.snowy.rawValue, forKey: "hf_weather")
            ud.set(SnowAmount.normal.rawValue, forKey: "hf_snow_amt")
            ud.set(true, forKey: "hf_wallpaper")
            ud.set(true, forKey: "hf_heroes_enabled")
            ud.set(0.5, forKey: "hf_intensity")
            ud.set(true, forKey: "hf_auto_update")
            ud.removeObject(forKey: "hf_launch_at_login_init")
            ud.removeObject(forKey: "hf_settings_h")

            disableLaunchAtLoginSilently()
            restartCycleFromSanta()
            if activeShootingStar != nil { activeShootingStar = nil }
            nextShootingStarDate = nil
            onWallpaperVisibilityChange?()
            onLanguageChange?()
            onMenuRefresh?()
            DispatchQueue.main.async { [weak self] in
                self?.onSettingsResetSize?()
            }
        }
    }

    private func scheduleAutoUpdateChecks() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { [weak self] in
            self?.checkForUpdatesSilently()
        }
        updateCheckTimer?.invalidate()
        updateCheckTimer = Timer.scheduledTimer(withTimeInterval: 6 * 3600, repeats: true) { [weak self] _ in
            self?.checkForUpdatesSilently()
        }
    }

    func checkForUpdatesSilently() {
        guard autoUpdateEnabled, !isCheckingUpdate, pendingUpdateAppURL == nil else { return }
        let targetApp = Bundle.main.bundleURL
        guard targetApp.pathExtension == "app",
              !targetApp.path.hasPrefix("/Volumes/"),
              FileManager.default.isWritableFile(atPath: targetApp.deletingLastPathComponent().path) else {
            return
        }
        guard let apiURL = URL(string: "https://api.github.com/repos/iceumbra-pro/HolidayForest/releases/latest") else { return }

        isCheckingUpdate = true
        var req = URLRequest(url: apiURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 12)
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        req.setValue("HolidayForest-macOS", forHTTPHeaderField: "User-Agent")

        URLSession.shared.dataTask(with: req) { [weak self] data, response, _ in
            guard let self = self else { return }
            guard let http = response as? HTTPURLResponse, http.statusCode == 200,
                  let data = data,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let tagName = json["tag_name"] as? String else {
                DispatchQueue.main.async { self.isCheckingUpdate = false }
                return
            }
            let localVer = (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "1.0"
            guard Self.isVersion(tagName, newerThan: localVer),
                  let assets = json["assets"] as? [[String: Any]],
                  let dmgAsset = assets.first(where: { ($0["name"] as? String)?.lowercased().hasSuffix(".dmg") == true }),
                  let dlStr = dmgAsset["browser_download_url"] as? String,
                  let dlURL = URL(string: dlStr) else {
                DispatchQueue.main.async { self.isCheckingUpdate = false }
                return
            }
            self.downloadAndStageDMG(from: dlURL, version: tagName)
        }.resume()
    }

    private func downloadAndStageDMG(from url: URL, version: String) {
        URLSession.shared.downloadTask(with: url) { [weak self] tmpFile, response, _ in
            guard let self = self else { return }
            defer { DispatchQueue.main.async { self.isCheckingUpdate = false } }
            guard let http = response as? HTTPURLResponse, http.statusCode == 200,
                  let tmpFile = tmpFile else { return }

            let fm = FileManager.default
            let workDir = fm.temporaryDirectory.appendingPathComponent("HolidayForestUpdate_\(UUID().uuidString)", isDirectory: true)
            let dmgCopy = workDir.appendingPathComponent("update.dmg")
            let mountDir = workDir.appendingPathComponent("mnt", isDirectory: true)
            do {
                try fm.createDirectory(at: mountDir, withIntermediateDirectories: true)
                try fm.moveItem(at: tmpFile, to: dmgCopy)
                let attach = Process()
                attach.executableURL = URL(fileURLWithPath: "/usr/bin/hdiutil")
                attach.arguments = ["attach", dmgCopy.path, "-nobrowse", "-readonly", "-noverify", "-quiet", "-mountpoint", mountDir.path]
                attach.standardOutput = FileHandle.nullDevice
                attach.standardError = FileHandle.nullDevice
                try attach.run()
                attach.waitUntilExit()
                guard attach.terminationStatus == 0 else { try? fm.removeItem(at: workDir); return }
                defer {
                    let detach = Process()
                    detach.executableURL = URL(fileURLWithPath: "/usr/bin/hdiutil")
                    detach.arguments = ["detach", mountDir.path, "-force", "-quiet"]
                    detach.standardOutput = FileHandle.nullDevice
                    detach.standardError = FileHandle.nullDevice
                    try? detach.run()
                    detach.waitUntilExit()
                    try? fm.removeItem(at: workDir)
                }
                let contents = (try? fm.contentsOfDirectory(at: mountDir, includingPropertiesForKeys: nil)) ?? []
                guard let appInDMG = contents.first(where: { $0.pathExtension == "app" }) else { return }
                let appSup = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
                let stageRoot = appSup.appendingPathComponent("HolidayForest/PendingUpdate", isDirectory: true)
                try? fm.removeItem(at: stageRoot)
                try fm.createDirectory(at: stageRoot, withIntermediateDirectories: true)
                let stagedApp = stageRoot.appendingPathComponent(appInDMG.lastPathComponent)
                try fm.copyItem(at: appInDMG, to: stagedApp)
                let xattr = Process()
                xattr.executableURL = URL(fileURLWithPath: "/usr/bin/xattr")
                xattr.arguments = ["-dr", "com.apple.quarantine", stagedApp.path]
                xattr.standardOutput = FileHandle.nullDevice
                xattr.standardError = FileHandle.nullDevice
                try? xattr.run()
                xattr.waitUntilExit()
                let cleanVer = version.trimmingCharacters(in: CharacterSet(charactersIn: "vV "))
                DispatchQueue.main.async {
                    self.pendingUpdateAppURL = stagedApp
                    self.pendingUpdateVersion = cleanVer
                }
            } catch {
                try? fm.removeItem(at: workDir)
            }
        }.resume()
    }

    func applyPendingUpdateOnExitIfNeeded() {
        guard let stagedApp = pendingUpdateAppURL else { return }
        let targetApp = Bundle.main.bundleURL
        let stageRoot = stagedApp.deletingLastPathComponent()
        guard FileManager.default.fileExists(atPath: stagedApp.path),
              targetApp.pathExtension == "app",
              FileManager.default.isWritableFile(atPath: targetApp.deletingLastPathComponent().path) else {
            return
        }
        let script = "PID=\"$1\"; DST=\"$2\"; SRC=\"$3\"; ROOT=\"$4\"; i=0; while kill -0 \"$PID\" 2>/dev/null && [ $i -lt 50 ]; do sleep 0.1; i=$((i+1)); done; rm -rf \"$DST\" && cp -R \"$SRC\" \"$DST\" && touch \"$DST\"; rm -rf \"$ROOT\""
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/bin/sh")
        proc.arguments = ["-c", script, "_", "\(ProcessInfo.processInfo.processIdentifier)", targetApp.path, stagedApp.path, stageRoot.path]
        proc.standardInput = FileHandle.nullDevice
        proc.standardOutput = FileHandle.nullDevice
        proc.standardError = FileHandle.nullDevice
        try? proc.run()
    }

    static func isVersion(_ remote: String, newerThan local: String) -> Bool {
        func parts(_ v: String) -> [Int] {
            let trimmed = v.trimmingCharacters(in: CharacterSet(charactersIn: "vV "))
            let core = trimmed.split(separator: "-", maxSplits: 1).first.map(String.init) ?? trimmed
            return core.split(separator: ".").map { Int($0) ?? 0 }
        }
        let r = parts(remote)
        let l = parts(local)
        let n = max(r.count, l.count)
        for i in 0..<n {
            let rv = i < r.count ? r[i] : 0
            let lv = i < l.count ? l[i] : 0
            if rv != lv { return rv > lv }
        }
        return false
    }
}
