import SwiftUI

enum AppLanguage: String, CaseIterable, Codable, Sendable {
    case en
    case uk
    case ru

    var flag: String {
        switch self {
        case .en: return "🇬🇧"
        case .uk: return "🇺🇦"
        case .ru: return "🇷🇺"
        }
    }

    var displayName: String {
        switch self {
        case .en: return "English"
        case .uk: return "Українська"
        case .ru: return "Русский"
        }
    }
}

enum TimeOfDay: String, CaseIterable, Codable, Identifiable, Sendable {
    case night
    case day

    var id: String { rawValue }
    var icon: String { self == .night ? "moon.stars.fill" : "sun.max.fill" }

    func title(_ lang: AppLanguage) -> String {
        switch (self, lang) {
        case (.night, .en): return "Night"
        case (.night, .uk): return "Ніч"
        case (.night, .ru): return "Ночь"
        case (.day, .en):   return "Day"
        case (.day, .uk):   return "День"
        case (.day, .ru):   return "День"
        }
    }
}

enum WeatherMode: String, CaseIterable, Codable, Identifiable, Sendable {
    case clear
    case snowy

    var id: String { rawValue }
    var icon: String { self == .clear ? "sparkles" : "cloud.snow.fill" }

    func title(_ lang: AppLanguage) -> String {
        switch (self, lang) {
        case (.clear, .en): return "Clear"
        case (.clear, .uk): return "Ясно"
        case (.clear, .ru): return "Ясно"
        case (.snowy, .en): return "Snowy"
        case (.snowy, .uk): return "Сніжно"
        case (.snowy, .ru): return "Снег"
        }
    }
}

enum SnowAmount: String, CaseIterable, Codable, Sendable {
    case light
    case normal
    case heavy

    var flakeCount: Int {
        switch self {
        case .light:  return 180
        case .normal: return 340
        case .heavy:  return 500
        }
    }

    var speedScale: Double {
        switch self {
        case .light:  return 0.88
        case .normal: return 1.10
        case .heavy:  return 1.32
        }
    }

    func title(_ lang: AppLanguage) -> String {
        switch (self, lang) {
        case (.light, .en):  return "Light"
        case (.light, .uk):  return "Легкий"
        case (.light, .ru):  return "Лёгкий"
        case (.normal, .en): return "Medium"
        case (.normal, .uk): return "Середній"
        case (.normal, .ru): return "Средний"
        case (.heavy, .en):  return "Heavy"
        case (.heavy, .uk):  return "Густий"
        case (.heavy, .ru):  return "Густой"
        }
    }
}

enum StoryActor: String, Equatable, Sendable {
    case santa
    case fox
    case wolf
    case boar
    case bear
    case hareFamily

    var baseDuration: TimeInterval {
        switch self {
        case .santa:      return 12.2
        case .fox:        return 9.8
        case .wolf:       return 9.4
        case .boar:       return 9.4
        case .bear:       return 11.4
        case .hareFamily: return 32.0
        }
    }

    var targetBoxIndex: Int? {
        switch self {
        case .santa:      return nil
        case .fox:        return 2
        case .wolf:       return 3
        case .boar:       return 1
        case .bear:       return 0
        case .hareFamily: return 4
        }
    }
}

struct ActiveStoryScene: Equatable {
    let actor: StoryActor
    let startTime: Date
    let duration: TimeInterval
    let fromLeft: Bool
    let exitLeft: Bool
    let grabTime: TimeInterval
    let pauseDur: TimeInterval
    let hideBehindTree: Bool
    let eatPineXFrac: Double
    var ufoEntryX: Double = 0.08
    var ufoEntryY: Double = 0.54
    var ufoExitX: Double = 1.25
    var ufoExitY: Double = -0.35
}

struct OwlVisit: Equatable {
    let startTime: Date
    let fromLeft: Bool
    let exitLeft: Bool
    let perchXFrac: Double
    let perchYFrac: Double
    let scaleFrac: Double
    let flyInDur: TimeInterval
    let perchEnd: TimeInterval
    let duration: TimeInterval
    let isDistant: Bool
    let treePhase: Double
}

struct DistantAnimalVisit: Equatable {
    let startTime: Date
    let fromLeft: Bool
    let startXFrac: Double
    let endXFrac: Double
    let yFrac: Double
    let scaleFrac: Double
    let duration: TimeInterval
}

struct UFOVisit: Equatable {
    let startTime: Date
    let entryX: Double
    let entryY: Double
    let hoverX: Double
    let hoverY: Double
    let animalGroundY: Double
    let animalScaleFrac: Double
    let animalEnterFromLeft: Bool
    let exitX: Double
    let exitY: Double
    let approachDur: TimeInterval
    let freezeStart: TimeInterval
    let beamStart: TimeInterval
    let liftEnd: TimeInterval
    let beamEnd: TimeInterval
    let duration: TimeInterval
}

struct SkyMoverVisit: Equatable {
    let startTime: Date
    let startX: Double
    let startY: Double
    let endX: Double
    let endY: Double
    let duration: TimeInterval
    let isAirplane: Bool // true = slow distant blinking plane, false = faster mysterious satellite/UFO star
    let blinkPhase: Double
    var vanishAtFrac: Double? = nil
}

struct ShootingStarVisit: Equatable {
    let startTime: Date
    let startX: Double
    let startY: Double
    let endX: Double
    let endY: Double
    let depthScale: Double
    let duration: TimeInterval
}

enum L10n {
    static func t(_ lang: AppLanguage, _ en: String, _ uk: String, _ ru: String) -> String {
        switch lang {
        case .en: return en
        case .uk: return uk
        case .ru: return ru
        }
    }

    static func appTitle(_ lang: AppLanguage) -> String {
        t(lang, "Holiday Forest", "Святковий ліс", "Праздничный лес")
    }
}
