import Cocoa
import SwiftUI

final class PassthroughLabel: NSTextField {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

struct SettingsBlockBounds: Equatable {
    let minY: CGFloat
    let maxY: CGFloat
}

struct SettingsBlockBottomsKey: PreferenceKey {
    static var defaultValue: [Int: SettingsBlockBounds] = [:]
    static func reduce(value: inout [Int: SettingsBlockBounds], nextValue: () -> [Int: SettingsBlockBounds]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

private struct ReportSettingsBlockBottom: ViewModifier {
    let index: Int
    func body(content: Content) -> some View {
        content.background(
            GeometryReader { geo in
                let f = geo.frame(in: .named("hfSettingsContent"))
                let minY = (f.minY * 2.0).rounded() / 2.0
                let maxY = (f.maxY * 2.0).rounded() / 2.0
                Color.clear.preference(
                    key: SettingsBlockBottomsKey.self,
                    value: [index: SettingsBlockBounds(minY: minY, maxY: maxY)]
                )
            }
        )
    }
}

fileprivate extension View {
    func reportSettingsBlockBottom(_ index: Int) -> some View {
        modifier(ReportSettingsBlockBottom(index: index))
    }
}

struct GoldenDollarEmblem: View {
    let time: TimeInterval
    let reversed: Bool

    private let brightGold = Color(red: 1.00, green: 0.93, blue: 0.56)
    private let richGold = Color(red: 1.00, green: 0.77, blue: 0.20)
    private let deepGold = Color(red: 0.86, green: 0.58, blue: 0.08)

    var body: some View {
        let dir = reversed ? -1.0 : 1.0
        let spinY = (time.truncatingRemainder(dividingBy: 360.0 / 110.0)) * 110.0 * dir
        let ringSpin = (time.truncatingRemainder(dividingBy: 360.0 / 55.0)) * 55.0 * dir
        let phase = time.truncatingRemainder(dividingBy: (2.0 * .pi) / 3.6) * 3.6
        let shimmer = 0.78 + 0.22 * sin(phase + (reversed ? 1.2 : 0.0))

        ZStack {
            Circle()
                .stroke(
                    AngularGradient(
                        gradient: Gradient(colors: [
                            richGold.opacity(0.08),
                            brightGold.opacity(0.85),
                            deepGold.opacity(0.25),
                            richGold.opacity(0.80),
                            richGold.opacity(0.08)
                        ]),
                        center: .center
                    ),
                    style: StrokeStyle(lineWidth: 1.2, lineCap: .round, dash: [7, 5])
                )
                .frame(width: 24, height: 24)
                .rotationEffect(.degrees(ringSpin))

            Image(systemName: "dollarsign.circle.fill")
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(
                    LinearGradient(
                        colors: [brightGold, richGold, deepGold],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .shadow(color: richGold.opacity(0.65 * shimmer), radius: 4)
                .rotation3DEffect(.degrees(spinY), axis: (x: 0, y: 1, z: 0), perspective: 0.45)
        }
        .frame(width: 26, height: 26)
    }
}

struct UniformPressButtonStyle: ButtonStyle {
    let cornerRadius: CGFloat

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius)
                    .fill(Color.black.opacity(configuration.isPressed ? 0.26 : 0.0))
                    .allowsHitTesting(false)
            )
            .animation(.easeOut(duration: 0.08), value: configuration.isPressed)
    }
}

struct HolidayForestPayPalCard: View {
    @ObservedObject var mgr: HolidayForestController

    private let paypalCyan = Color(red: 0.08, green: 0.68, blue: 0.96)
    private let paypalGold = Color(red: 1.00, green: 0.77, blue: 0.20)
    private let cardBg = Color(red: 0.028, green: 0.070, blue: 0.145)
    private let cardBorder = Color(red: 0.34, green: 0.68, blue: 1.00).opacity(0.22)

    var body: some View {
        let lang = mgr.appLanguage

        TimelineView(.animation(paused: !mgr.showSettings)) { context in
            let t = context.date.timeIntervalSinceReferenceDate

            Button(action: { mgr.copyPayPalEmail() }) {
                VStack(alignment: .center, spacing: 12) {
                    HStack(spacing: 8) {
                        GoldenDollarEmblem(time: t, reversed: false)
                        Text("PayPal")
                            .font(.system(size: 17, weight: .heavy, design: .rounded))
                            .foregroundStyle(
                                LinearGradient(
                                    colors: [Color.white, paypalCyan, Color(red: 0.25, green: 0.82, blue: 1.0)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                            .shadow(color: paypalCyan.opacity(0.45), radius: 4)
                        GoldenDollarEmblem(time: t, reversed: true)
                    }

                    Text(L10n.t(lang, "Support & Feedback", "Підтримка та зворотний звʼязок", "Поддержка и обратная связь"))
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundColor(HolidayForestSettingsView.textPrimary)
                        .multilineTextAlignment(.center)

                    HStack(spacing: 6) {
                        Image(systemName: mgr.paypalCopied ? "checkmark.circle.fill" : "doc.on.doc")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundColor(mgr.paypalCopied ? Color(red: 0.25, green: 0.88, blue: 0.52) : paypalGold.opacity(0.88))

                        Text(
                            mgr.paypalCopied
                            ? L10n.t(lang, "Copied to clipboard!", "Скопійовано в буфер!", "Скопировано в буфер!")
                            : mgr.paypalEmail
                        )
                        .font(.system(size: 13.0, weight: .medium))
                        .foregroundColor(mgr.paypalCopied ? Color(red: 0.45, green: 0.96, blue: 0.66) : paypalGold.opacity(0.88))
                        .lineLimit(1)
                    }
                    .padding(.horizontal, 11)
                    .padding(.vertical, 5)
                    .background(
                        Capsule()
                            .fill(
                                mgr.paypalCopied
                                ? Color(red: 0.14, green: 0.55, blue: 0.34).opacity(0.35)
                                : (mgr.isHoveringPayPal ? Color.white.opacity(0.14) : Color.black.opacity(0.28))
                            )
                    )
                    .overlay(
                        Capsule()
                            .strokeBorder(
                                mgr.paypalCopied ? Color(red: 0.25, green: 0.88, blue: 0.52) : paypalGold.opacity(0.88),
                                lineWidth: 0.75
                            )
                    )

                    Text(L10n.t(
                        lang,
                        "For donations, feedback & suggestions",
                        "Для донатів, відгуків і пропозицій",
                        "Для донатов, обратной связи и предложений"
                    ))
                    .font(.system(size: 11.0, weight: .medium))
                    .foregroundColor(HolidayForestSettingsView.textPrimary)
                    .multilineTextAlignment(.center)
                    .lineLimit(1)
                }
                .frame(maxWidth: .infinity)
                .padding(12)
                .background(cardBg)
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(cardBorder, lineWidth: 1))
                .cornerRadius(10)
            }
            .buttonStyle(UniformPressButtonStyle(cornerRadius: 10))
            .onHover { hovering in
                mgr.isHoveringPayPal = hovering
                if hovering { NSCursor.pointingHand.set() } else { NSCursor.arrow.set() }
            }
        }
    }
}

struct HolidayForestSettingsView: View {
    @ObservedObject var mgr: HolidayForestController
    var onlyTopFourForMeasure: Bool = false

    static let outerPadding: CGFloat = 12
    static let sheetNSColor = NSColor(srgbRed: 0.047, green: 0.098, blue: 0.184, alpha: 1.0)
    static let textPrimary = Color.white.opacity(0.95)
    private let sheetBg = Color(red: 0.047, green: 0.098, blue: 0.184)
    private let cardBg = Color(red: 0.028, green: 0.070, blue: 0.145)
    private let cardBorder = Color(red: 0.34, green: 0.68, blue: 1.00).opacity(0.22)
    private let accent = Color(red: 0.20, green: 0.53, blue: 0.92)
    private let btnHeight: CGFloat = 34
    private let btnBg = Color(red: 0.090, green: 0.155, blue: 0.265)
    private let btnBorder = Color.white.opacity(0.12)

    var body: some View {
        let lang = mgr.appLanguage

        VStack(spacing: 24) {
            languageCard(lang)
                .reportSettingsBlockBottom(0)
            atmosphereCard(lang)
                .reportSettingsBlockBottom(1)
            holidayForestControlCard(lang)
                .reportSettingsBlockBottom(2)
            systemCard(lang)
                .reportSettingsBlockBottom(3)
            if !onlyTopFourForMeasure {
                resetButton(lang)
                    .reportSettingsBlockBottom(4)
                HolidayForestPayPalCard(mgr: mgr)
                    .reportSettingsBlockBottom(5)
            }
        }
        .padding(Self.outerPadding)
        .frame(width: 480)
        .background(sheetBg)
        .coordinateSpace(name: "hfSettingsContent")
    }

    private func languageCard(_ lang: AppLanguage) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(L10n.t(lang, "Language", "Мова інтерфейсу", "Язык интерфейса"), systemImage: "globe")
                .font(.system(size: 13.5, weight: .medium))
                .foregroundColor(Self.textPrimary)

            HStack(spacing: 8) {
                ForEach(AppLanguage.allCases, id: \.self) { item in
                    let selected = (mgr.appLanguage == item)
                    Button(action: { mgr.setLanguage(item) }) {
                        HStack(spacing: 7) {
                            Text(item.flag).font(.system(size: 17))
                            Text(item.displayName)
                                .font(.system(size: 13, weight: .medium))
                                .foregroundColor(Self.textPrimary)
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: btnHeight)
                        .background(selected ? accent.opacity(0.28) : btnBg)
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(selected ? accent : btnBorder, lineWidth: selected ? 1.5 : 1))
                        .cornerRadius(8)
                    }
                    .buttonStyle(UniformPressButtonStyle(cornerRadius: 8))
                }
            }
        }
        .padding(12)
        .background(cardBg)
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(cardBorder, lineWidth: 1))
        .cornerRadius(10)
    }

    private func atmosphereCard(_ lang: AppLanguage) -> some View {
        VStack(alignment: .leading, spacing: 11) {
            Label(L10n.t(lang, "Time of Day", "Час доби", "Время суток"), systemImage: mgr.isNight ? "moon.stars.fill" : "sun.max.fill")
                .font(.system(size: 13.5, weight: .medium))
                .foregroundColor(Self.textPrimary)

            HStack(spacing: 8) {
                ForEach(TimeOfDay.allCases) { mode in
                    let selected = (mgr.timeOfDay == mode)
                    Button(action: { mgr.setTimeOfDay(mode) }) {
                        HStack(spacing: 7) {
                            Image(systemName: mode.icon).font(.system(size: 13, weight: .semibold))
                            Text(mode.title(lang)).font(.system(size: 13, weight: .medium))
                        }
                        .foregroundColor(Self.textPrimary)
                        .frame(maxWidth: .infinity)
                        .frame(height: btnHeight)
                        .background(selected ? accent.opacity(0.28) : btnBg)
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(selected ? accent : btnBorder, lineWidth: selected ? 1.5 : 1))
                        .cornerRadius(8)
                    }
                    .buttonStyle(UniformPressButtonStyle(cornerRadius: 8))
                }
            }

            Divider().background(Color.white.opacity(0.08))

            Label(L10n.t(lang, "Weather", "Погода", "Погода"), systemImage: mgr.showSnow ? "cloud.snow.fill" : "sparkles")
                .font(.system(size: 13.5, weight: .medium))
                .foregroundColor(Self.textPrimary)

            HStack(spacing: 8) {
                ForEach(WeatherMode.allCases) { mode in
                    let selected = (mgr.weatherMode == mode)
                    Button(action: { mgr.setWeatherMode(mode) }) {
                        HStack(spacing: 7) {
                            Image(systemName: mode.icon).font(.system(size: 13, weight: .semibold))
                            Text(mode.title(lang)).font(.system(size: 13, weight: .medium))
                        }
                        .foregroundColor(Self.textPrimary)
                        .frame(maxWidth: .infinity)
                        .frame(height: btnHeight)
                        .background(selected ? accent.opacity(0.28) : btnBg)
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(selected ? accent : btnBorder, lineWidth: selected ? 1.5 : 1))
                        .cornerRadius(8)
                    }
                    .buttonStyle(UniformPressButtonStyle(cornerRadius: 8))
                }
            }

            if mgr.showSnow || onlyTopFourForMeasure {
                HStack(spacing: 8) {
                    ForEach(SnowAmount.allCases, id: \.self) { amt in
                        let selected = (mgr.snowAmount == amt)
                        Button(action: { mgr.setSnowAmount(amt) }) {
                            Text(amt.title(lang))
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundColor(Self.textPrimary)
                                .frame(maxWidth: .infinity)
                                .frame(height: 30)
                                .background(selected ? accent.opacity(0.28) : btnBg)
                                .overlay(RoundedRectangle(cornerRadius: 8).stroke(selected ? accent : btnBorder, lineWidth: selected ? 1.5 : 1))
                                .cornerRadius(8)
                        }
                        .buttonStyle(UniformPressButtonStyle(cornerRadius: 8))
                    }
                }
            }
        }
        .padding(12)
        .background(cardBg)
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(cardBorder, lineWidth: 1))
        .cornerRadius(10)
    }

    private func holidayForestControlCard(_ lang: AppLanguage) -> some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack {
                Label(L10n.t(lang, "Holiday Forest", "Святковий ліс", "Праздничный лес"), systemImage: "sparkles")
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundColor(Self.textPrimary)
                Spacer()
                Toggle("", isOn: Binding(get: { mgr.heroesEnabled }, set: { mgr.setHeroesEnabled($0) }))
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .tint(accent)
            }

            Divider().background(Color.white.opacity(0.08))

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(L10n.t(
                        lang,
                        "Holiday Forest Intensity",
                        "Інтенсивність святкового лісу",
                        "Интенсивность праздничного леса"
                    ))
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundColor(Self.textPrimary)

                    Spacer()

                    Text(mgr.formattedCycleDuration())
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundColor(accent)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .background(accent.opacity(0.16))
                        .cornerRadius(6)
                }

                Slider(
                    value: Binding(
                        get: { mgr.forestIntensity },
                        set: { mgr.setForestIntensity($0) }
                    ),
                    in: 0.0...1.0
                )
                .tint(accent)

                HStack {
                    Text(L10n.t(lang, "Minimum", "Мінімум", "Минимум"))
                        .font(.system(size: 11.0, weight: .medium))
                        .foregroundColor(Color(red: 0.66, green: 0.74, blue: 0.84))
                    Spacer()
                    Text(L10n.t(lang, "Maximum", "Максимум", "Максимум"))
                        .font(.system(size: 11.0, weight: .medium))
                        .foregroundColor(Color(red: 0.66, green: 0.74, blue: 0.84))
                }
                .padding(.top, -3)

            }
            .opacity(mgr.heroesEnabled ? 1.0 : 0.42)
            .disabled(!mgr.heroesEnabled)
        }
        .padding(12)
        .background(cardBg)
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(cardBorder, lineWidth: 1))
        .cornerRadius(10)
    }

    private func systemCard(_ lang: AppLanguage) -> some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack {
                Label(L10n.t(lang, "Automatic Updates", "Автоматичне оновлення", "Автоматическое обновление"), systemImage: "arrow.triangle.2.circlepath")
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundColor(Self.textPrimary)
                Spacer()
                Toggle("", isOn: Binding(get: { mgr.autoUpdateEnabled }, set: { mgr.setAutoUpdate($0) }))
                    .labelsHidden().toggleStyle(.switch).tint(accent)
            }

            if !onlyTopFourForMeasure, let newVer = mgr.pendingUpdateVersion {
                Text(L10n.t(
                    lang,
                    "Version \(newVer) downloaded and will be installed automatically on quit.",
                    "Версію \(newVer) завантажено - встановиться автоматично після виходу.",
                    "Версия \(newVer) загружена - установится автоматически при выходе."
                ))
                .font(.system(size: 11.5, weight: .medium))
                .foregroundColor(accent)
            }

            if #available(macOS 13.0, *) {
                Divider().background(Color.white.opacity(0.08))
                HStack {
                    Label(L10n.t(lang, "Launch at Login", "Автозапуск під час входу", "Автозапуск при входе"), systemImage: "power")
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundColor(Self.textPrimary)
                    Spacer()
                    Toggle("", isOn: Binding(get: { mgr.isLaunchAtLoginEnabled() }, set: { mgr.setLaunchAtLogin($0) }))
                        .labelsHidden().toggleStyle(.switch).tint(accent)
                }
            }
        }
        .padding(12)
        .background(cardBg)
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(cardBorder, lineWidth: 1))
        .cornerRadius(10)
    }

    private func resetButton(_ lang: AppLanguage) -> some View {
        Button(action: { mgr.promptResetToDefaults() }) {
            HStack(spacing: 8) {
                Image(systemName: "arrow.counterclockwise").font(.system(size: 13, weight: .medium))
                Text(L10n.t(lang, "Reset Settings to Defaults", "Скинути налаштування за замовчуванням", "Сбросить настройки по умолчанию"))
                    .font(.system(size: 13, weight: .medium))
            }
            .foregroundColor(Self.textPrimary)
            .frame(maxWidth: .infinity)
            .frame(height: btnHeight)
            .background(btnBg)
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(btnBorder, lineWidth: 1))
            .cornerRadius(8)
        }
        .buttonStyle(UniformPressButtonStyle(cornerRadius: 8))
    }

}
