import Cocoa
import SwiftUI
import Combine

private final class SettingsScrollState: ObservableObject {
    @Published var resetToken: Int = 0
}

private struct HolidayForestSettingsScrollHost: View {
    @ObservedObject var mgr: HolidayForestController
    @ObservedObject var scrollState: SettingsScrollState
    let fixedWidth: CGFloat
    let onBlockBounds: ([Int: SettingsBlockBounds]) -> Void

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical, showsIndicators: true) {
                HolidayForestSettingsView(mgr: mgr)
                    .id("hfSettingsTop")
                    .frame(maxWidth: .infinity, alignment: .top)
            }
            .ignoresSafeArea(.container, edges: .bottom)
            .onChange(of: scrollState.resetToken) { _ in
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    proxy.scrollTo("hfSettingsTop", anchor: .top)
                }
            }
            .onPreferenceChange(SettingsBlockBottomsKey.self) { bounds in
                if !bounds.isEmpty {
                    onBlockBounds(bounds)
                }
            }
        }
        .frame(width: fixedWidth)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Color(red: 0.047, green: 0.098, blue: 0.184))
    }
}

private struct HolidayForestAboutView: View {
    @ObservedObject var mgr: HolidayForestController

    private let textPrimary = Color(red: 0.11, green: 0.12, blue: 0.14)
    private let linkBlue = Color(red: 0.035, green: 0.412, blue: 0.855)

    var body: some View {
        let lang = mgr.appLanguage

        VStack(spacing: 12) {
            if let img = NSApplication.shared.applicationIconImage {
                Image(nsImage: img)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(width: 72, height: 72)
            }

            VStack(spacing: 5) {
                HStack(spacing: 4) {
                    Text(L10n.t(lang, "Developer:", "Розробник:", "Разработчик:"))
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundColor(textPrimary)
                    Button(action: {
                        if let url = URL(string: "https://github.com/iceumbra-pro") {
                            NSWorkspace.shared.open(url)
                        }
                    }) {
                        Text("IceUmbra")
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundColor(linkBlue)
                    }
                    .buttonStyle(UniformPressButtonStyle(cornerRadius: 8))
                    .onHover { hovering in
                        if hovering { NSCursor.pointingHand.set() } else { NSCursor.arrow.set() }
                    }
                }

                Text("\(L10n.appTitle(lang)) - \(L10n.t(lang, "Version 1.0", "Версія 1.0", "Версия 1.0"))")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundColor(textPrimary)

                Text(L10n.t(lang, "Festive winter live wallpaper for macOS.", "Святкові зимові живі шпалери для macOS.", "Праздничные зимние живые обои и заставка для macOS."))
                    .font(.system(size: 11.0, weight: .medium))
                    .foregroundColor(textPrimary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)

                Text(L10n.t(lang, "Open Source - GNU AGPLv3", "Відкритий код - GNU AGPLv3", "Открытый код - GNU AGPLv3"))
                    .font(.system(size: 9.0, weight: .medium))
                    .foregroundColor(textPrimary)

                Text("© 2026 IceUmbra")
                    .font(.system(size: 9.0, weight: .medium))
                    .foregroundColor(textPrimary)
            }
        }
        .padding(.top, 6)
        .padding(.bottom, 22)
        .padding(.horizontal, 18)
        .frame(width: 336)
        .background(Color.white)
    }
}

private struct WallpaperHostView: View {
    @ObservedObject var mgr: HolidayForestController
    var body: some View {
        ForestSceneView(mgr: mgr, paused: mgr.isFullscreenPreview)
    }
}

private final class WallpaperPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        frameRect
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var statusItem: NSStatusItem!
    private var wallpaperPanels: [UInt32: WallpaperPanel] = [:]
    private var wallpaperActivity: NSObjectProtocol?
    private var spaceObserver: NSObjectProtocol?
    private var previewWindow: NSWindow?
    private var settingsWindow: NSWindow?
    private var settingsTitleLabel: PassthroughLabel?
    private var aboutWindow: NSWindow?
    private let settingsFixedW: CGFloat = 480
    private let settingsMinBlockIndex: Int = 2      // 3 cards: Language + Atmosphere + Holiday Forest
    private let settingsDefaultBlockIndex: Int = 3  // 4 cards: + System
    private let settingsFullBlockIndex: Int = 5     // 6 blocks: + Reset + PayPal
    private var currentSettingsBlockIndex: Int? = 3
    private var blockSnapHeights: [Int: CGFloat] = [:]
    private var isLiveResizingSettings: Bool = false
    private var didCenterSettingsOnce: Bool = false
    private let settingsScrollState = SettingsScrollState()
    private var cancellables = Set<AnyCancellable>()
    private var keyMonitor: Any?
    let mgr = HolidayForestController()

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        updateStatusIcon()
        rebuildMenu()

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(onScreensChanged),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )

        mgr.$showSettings.dropFirst().receive(on: RunLoop.main).sink { [weak self] show in
            if show {
                self?.presentSettingsWindow()
            } else {
                self?.scrollSettingsToTop()
                self?.settingsWindow?.orderOut(nil)
            }
        }.store(in: &cancellables)

        mgr.onLanguageChange = { [weak self] in
            guard let self = self else { return }
            let st = L10n.t(self.mgr.appLanguage, "Settings", "Налаштування", "Настройки")
            self.settingsWindow?.title = st
            self.settingsTitleLabel?.stringValue = st
            let at = L10n.t(self.mgr.appLanguage, "About Holiday Forest", "Про Святковий ліс", "О программе Праздничный лес")
            self.aboutWindow?.title = at
            self.updateStatusIcon()
            self.rebuildMenu()
        }

        mgr.onWallpaperVisibilityChange = { [weak self] in self?.syncWallpaperPanels() }
        mgr.onMenuRefresh = { [weak self] in self?.rebuildMenu() }
        mgr.onSettingsResetSize = { [weak self] in self?.resetSettingsWindowHeight() }
        mgr.settingsWindowProvider = { [weak self] in self?.settingsWindow }

        syncWallpaperPanels()

        spaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.reassertWallpaperOrder()
        }

        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] ev in
            guard let self = self else { return ev }
            if ev.keyCode == 53 {
                if self.mgr.isFullscreenPreview {
                    self.closeFullscreenPreview()
                    return nil
                }
                if self.mgr.showSettings {
                    self.mgr.showSettings = false
                    return nil
                }
            }
            return ev
        }
    }

    private func activateApp() {
        if #available(macOS 14.0, *) {
            NSApp.activate()
        } else {
            NSApp.activate(ignoringOtherApps: true)
        }
    }


    private func updateStatusIcon() {
        let title = L10n.appTitle(mgr.appLanguage)
        statusItem.button?.image = NSImage(systemSymbolName: "snowflake", accessibilityDescription: title)
        statusItem.button?.toolTip = title
    }

    private func screenID(for screen: NSScreen, fallback: Int) -> UInt32 {
        if let num = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber {
            return num.uint32Value
        }
        return UInt32(10000 + fallback)
    }

    private func reassertWallpaperOrder() {
        guard mgr.showDesktopWallpaper else { return }
        for panel in wallpaperPanels.values {
            panel.orderFrontRegardless()
        }
    }

    @objc private func onScreensChanged() {
        syncWallpaperPanels()
        updateSettingsWindowSizeLimits(clampIfNeeded: true)
    }

    private func updateWallpaperActivity() {
        if mgr.showDesktopWallpaper {
            if wallpaperActivity == nil {
                wallpaperActivity = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason: "Keep Holiday Forest live wallpaper smooth on all displays")
            }
        } else if let act = wallpaperActivity {
            ProcessInfo.processInfo.endActivity(act)
            wallpaperActivity = nil
        }
    }

    private func syncWallpaperPanels() {
        updateWallpaperActivity()
        guard mgr.showDesktopWallpaper else {
            for p in wallpaperPanels.values { p.orderOut(nil) }
            wallpaperPanels.removeAll()
            return
        }

        let level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) - 1)
        let screens = NSScreen.screens
        var aliveIDs = Set<UInt32>()

        for (idx, screen) in screens.enumerated() {
            let sid = screenID(for: screen, fallback: idx)
            aliveIDs.insert(sid)
            let frame = screen.frame

            if let existing = wallpaperPanels[sid] {
                if existing.level != level { existing.level = level }
                if existing.frame != frame {
                    existing.setFrame(frame, display: true)
                    existing.contentView?.frame = NSRect(origin: .zero, size: frame.size)
                }
                existing.orderFrontRegardless()
            } else {
                let panel = WallpaperPanel(
                    contentRect: frame,
                    styleMask: [.borderless, .nonactivatingPanel],
                    backing: .buffered,
                    defer: false
                )
                panel.level = level
                panel.isOpaque = true
                panel.backgroundColor = NSColor(srgbRed: 0.008, green: 0.018, blue: 0.058, alpha: 1.0)
                panel.hasShadow = false
                panel.ignoresMouseEvents = true
                panel.hidesOnDeactivate = false
                panel.isMovable = false
                panel.isMovableByWindowBackground = false
                panel.isRestorable = false
                panel.isExcludedFromWindowsMenu = true
                panel.animationBehavior = .none
                panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]

                let hosting = NSHostingView(rootView: WallpaperHostView(mgr: mgr))
                if #available(macOS 13.0, *) {
                    hosting.sizingOptions = []
                }
                hosting.translatesAutoresizingMaskIntoConstraints = true
                hosting.autoresizingMask = [.width, .height]
                hosting.frame = NSRect(origin: .zero, size: frame.size)
                hosting.wantsLayer = true
                hosting.layer?.masksToBounds = true
                panel.contentView = hosting
                panel.setFrame(frame, display: true)
                panel.orderFrontRegardless()
                wallpaperPanels[sid] = panel
            }
        }

        for sid in Array(wallpaperPanels.keys) where !aliveIDs.contains(sid) {
            wallpaperPanels[sid]?.orderOut(nil)
            wallpaperPanels.removeValue(forKey: sid)
        }
    }

    @objc private func toggleWallpaper() { mgr.setShowDesktopWallpaper(!mgr.showDesktopWallpaper) }
    @objc private func toggleHolidayForest() { mgr.setHeroesEnabled(!mgr.heroesEnabled) }

    @objc private func openFullscreenPreview() {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        closeFullscreenPreview()
        let win = NSWindow(
            contentRect: screen.frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        win.level = .screenSaver
        win.isOpaque = true
        win.backgroundColor = NSColor(srgbRed: 0.008, green: 0.018, blue: 0.058, alpha: 1.0)
        win.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        win.contentView = NSHostingView(rootView:
            ForestSceneView(mgr: mgr)
                .contentShape(Rectangle())
                .onTapGesture { [weak self] in self?.closeFullscreenPreview() }
        )
        win.setFrame(screen.frame, display: true)
        win.makeKeyAndOrderFront(nil)
        activateApp()
        previewWindow = win
        mgr.isFullscreenPreview = true
    }

    private func closeFullscreenPreview() {
        previewWindow?.orderOut(nil)
        previewWindow = nil
        mgr.isFullscreenPreview = false
    }

    @objc func openSettings() {
        mgr.showSettings = true
        presentSettingsWindow()
    }

    private func settingsTitlebarHeight(for sw: NSWindow) -> CGFloat {
        let tb = sw.frame.height - sw.contentRect(forFrameRect: sw.frame).height
        return (tb >= 16 && tb <= 60) ? tb : 28
    }

    private func computeSettingsBounds(for sw: NSWindow?) -> (minH: CGFloat, maxH: CGFloat, tbH: CGFloat) {
        let screen = sw?.screen ?? NSScreen.main ?? NSScreen.screens.first
        let visH = screen?.visibleFrame.height ?? 800
        let tbH = sw.map { settingsTitlebarHeight(for: $0) } ?? 28
        let fallbackMin: CGFloat = mgr.showSnow ? 477 : 436
        let fallbackFull: CGFloat = mgr.showSnow ? 820 : 779
        let rawMin = blockSnapHeights[settingsMinBlockIndex] ?? fallbackMin
        let rawFull = max(rawMin, blockSnapHeights[settingsFullBlockIndex] ?? fallbackFull)
        let maxOnScreen = max(240, floor(visH - tbH - 16))
        let maxH = min(rawFull, maxOnScreen)
        let minH = min(rawMin, maxH)
        return (minH, maxH, tbH)
    }

    private func currentTargetContentHeight(for sw: NSWindow?) -> CGFloat {
        let (minH, maxH, _) = computeSettingsBounds(for: sw)
        let fallbackDefault: CGFloat = mgr.showSnow ? 616 : 575
        let raw: CGFloat
        if let idx = currentSettingsBlockIndex, let sh = blockSnapHeights[idx] {
            raw = sh
        } else if currentSettingsBlockIndex == nil {
            raw = maxH
        } else {
            raw = blockSnapHeights[settingsDefaultBlockIndex] ?? fallbackDefault
        }
        return max(minH, min(maxH, raw))
    }

    private func applySettingsHeightLimits(to sw: NSWindow, minH: CGFloat, maxH: CGFloat) {
        let canResize = maxH > minH + 1
        if canResize {
            if !sw.styleMask.contains(.resizable) { sw.styleMask.insert(.resizable) }
        } else {
            if sw.styleMask.contains(.resizable) { sw.styleMask.remove(.resizable) }
        }
        let minContent = NSSize(width: settingsFixedW, height: minH)
        let maxContent = NSSize(width: settingsFixedW, height: maxH)
        sw.contentMinSize = minContent
        sw.contentMaxSize = maxContent
        sw.minSize = sw.frameRect(forContentRect: NSRect(origin: .zero, size: minContent)).size
        sw.maxSize = sw.frameRect(forContentRect: NSRect(origin: .zero, size: maxContent)).size
    }

    private func disableScrollInsets() {
        guard let sv = findScrollView(in: settingsWindow?.contentView) else { return }
        if sv.automaticallyAdjustsContentInsets {
            sv.automaticallyAdjustsContentInsets = false
        }
        sv.contentInsets = NSEdgeInsetsZero
        sv.scrollerInsets = NSEdgeInsetsZero
    }

    private func setSettingsContentHeight(_ sw: NSWindow, targetH: CGFloat, minH: CGFloat, maxH: CGFloat, animate: Bool) {
        let clamped = max(minH, min(maxH, targetH))
        applySettingsHeightLimits(to: sw, minH: minH, maxH: maxH)
        let curH = sw.contentRect(forFrameRect: sw.frame).height
        guard abs(curH - clamped) > 0.5 else { return }
        var nextFrame = sw.frameRect(forContentRect: NSRect(x: 0, y: 0, width: settingsFixedW, height: clamped))
        nextFrame.origin.x = sw.frame.origin.x
        nextFrame.origin.y = sw.frame.maxY - nextFrame.height
        if let vis = (sw.screen ?? NSScreen.main)?.visibleFrame {
            if nextFrame.minY < vis.minY { nextFrame.origin.y = vis.minY }
            if nextFrame.maxY > vis.maxY { nextFrame.origin.y = vis.maxY - nextFrame.height }
        }
        sw.setFrame(nextFrame, display: true, animate: animate)
    }

    private func syncSettingsWindowToCurrentBlock(animate: Bool, centerIfFirst: Bool = false) {
        guard let sw = settingsWindow else { return }
        disableScrollInsets()
        let (minH, maxH, _) = computeSettingsBounds(for: sw)
        let targetH = currentTargetContentHeight(for: sw)
        setSettingsContentHeight(sw, targetH: targetH, minH: minH, maxH: maxH, animate: animate)
        if centerIfFirst && !didCenterSettingsOnce {
            didCenterSettingsOnce = true
            sw.center()
        }
    }

    private func updateSettingsWindowSizeLimits(clampIfNeeded: Bool) {
        guard let sw = settingsWindow else { return }
        disableScrollInsets()
        let (minH, maxH, _) = computeSettingsBounds(for: sw)
        applySettingsHeightLimits(to: sw, minH: minH, maxH: maxH)
        if clampIfNeeded {
            let curH = sw.contentRect(forFrameRect: sw.frame).height
            if curH > maxH + 0.5 || curH < minH - 0.5 {
                setSettingsContentHeight(sw, targetH: curH, minH: minH, maxH: maxH, animate: true)
            }
        }
    }

    private func nearestSnapStop(for contentH: CGFloat, minH: CGFloat, maxH: CGFloat) -> (height: CGFloat, blockIndex: Int?) {
        var candidates: [(height: CGFloat, blockIndex: Int?)] = []
        for idx in settingsMinBlockIndex...settingsFullBlockIndex {
            if let sh = blockSnapHeights[idx], sh >= minH - 0.5 && sh <= maxH + 0.5 {
                candidates.append((sh, idx))
            }
        }
        if candidates.isEmpty || abs((candidates.last?.height ?? 0) - maxH) > 1.5 {
            candidates.append((maxH, nil))
        }
        let best = candidates.min(by: { abs($0.height - contentH) < abs($1.height - contentH) })
            ?? (max(minH, min(maxH, contentH)), nil)
        return (max(minH, min(maxH, best.height)), best.blockIndex)
    }

    private func findScrollView(in view: NSView?) -> NSScrollView? {
        guard let v = view else { return nil }
        if let sv = v as? NSScrollView { return sv }
        for sub in v.subviews {
            if let found = findScrollView(in: sub) { return found }
        }
        return nil
    }

    private func scrollSettingsToTop() {
        settingsScrollState.resetToken &+= 1
        guard let sv = findScrollView(in: settingsWindow?.contentView),
              let doc = sv.documentView else { return }
        if sv.automaticallyAdjustsContentInsets {
            sv.automaticallyAdjustsContentInsets = false
        }
        sv.contentInsets = NSEdgeInsetsZero
        sv.scrollerInsets = NSEdgeInsetsZero
        let clip = sv.contentView
        let topY: CGFloat
        if doc.isFlipped {
            topY = doc.bounds.minY
        } else {
            topY = max(doc.bounds.minY, doc.bounds.maxY - clip.bounds.height)
        }
        clip.scroll(to: NSPoint(x: 0, y: topY))
        sv.reflectScrolledClipView(clip)
    }

    private func presentSettingsWindow() {
        let title = L10n.t(mgr.appLanguage, "Settings", "Налаштування", "Настройки")
        if settingsWindow == nil {
            currentSettingsBlockIndex = settingsDefaultBlockIndex
            let (minH, maxH, _) = computeSettingsBounds(for: nil)
            let fallbackDefault: CGFloat = mgr.showSnow ? 616 : 575
            let initialH = max(minH, min(blockSnapHeights[settingsDefaultBlockIndex] ?? fallbackDefault, maxH))

            let sw = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: settingsFixedW, height: initialH),
                styleMask: [.titled, .closable, .resizable],
                backing: .buffered,
                defer: false
            )
            sw.title = title
            sw.titleVisibility = .hidden
            sw.titlebarAppearsTransparent = true
            sw.titlebarSeparatorStyle = .none
            sw.appearance = NSAppearance(named: .darkAqua)
            sw.backgroundColor = HolidayForestSettingsView.sheetNSColor
            sw.isOpaque = true
            sw.isMovableByWindowBackground = true
            sw.isReleasedWhenClosed = false
            sw.isRestorable = false
            sw.collectionBehavior.insert(.fullScreenNone)
            sw.delegate = self

            let root = HolidayForestSettingsScrollHost(
                mgr: mgr,
                scrollState: settingsScrollState,
                fixedWidth: settingsFixedW,
                onBlockBounds: { [weak self] bounds in
                    guard let self = self else { return }
                    guard let top0 = bounds[0]?.minY else { return }
                    var updated: [Int: CGFloat] = [:]
                    for (idx, b) in bounds where b.maxY > top0 {
                        let span = round(b.maxY - top0)
                        if span > 40 && span < 2200 {
                            updated[idx] = span + HolidayForestSettingsView.outerPadding * 2.0
                        }
                    }
                    guard updated[self.settingsMinBlockIndex] != nil,
                          updated[self.settingsFullBlockIndex] != nil else { return }
                    let changed = (updated != self.blockSnapHeights)
                    self.blockSnapHeights = updated
                    guard !self.isLiveResizingSettings else { return }
                    let firstOpen = !self.didCenterSettingsOnce
                    let curH = self.settingsWindow.map { $0.contentRect(forFrameRect: $0.frame).height } ?? 0
                    let targetH = self.currentTargetContentHeight(for: self.settingsWindow)
                    guard firstOpen || changed || abs(curH - targetH) > 0.5 else { return }
                    DispatchQueue.main.async {
                        guard !self.isLiveResizingSettings else { return }
                        self.syncSettingsWindowToCurrentBlock(animate: !firstOpen, centerIfFirst: firstOpen)
                        if firstOpen {
                            self.scrollSettingsToTop()
                        }
                    }
                }
            )

            let hosting = NSHostingView(rootView: root)
            if #available(macOS 13.0, *) {
                hosting.sizingOptions = []
            }
            hosting.translatesAutoresizingMaskIntoConstraints = true
            hosting.autoresizingMask = [.width, .height]
            sw.contentView = hosting
            sw.setContentSize(NSSize(width: settingsFixedW, height: initialH))

            let lbl = PassthroughLabel(labelWithString: title)
            lbl.font = NSFont.systemFont(ofSize: 14, weight: .medium)
            lbl.textColor = NSColor.white.withAlphaComponent(0.92)
            lbl.alignment = .center
            lbl.translatesAutoresizingMaskIntoConstraints = false
            if let tb = sw.standardWindowButton(.closeButton)?.superview,
               let closeBtn = sw.standardWindowButton(.closeButton) {
                tb.addSubview(lbl)
                NSLayoutConstraint.activate([
                    lbl.centerXAnchor.constraint(equalTo: tb.centerXAnchor),
                    lbl.centerYAnchor.constraint(equalTo: closeBtn.centerYAnchor)
                ])
            }
            self.settingsTitleLabel = lbl
            sw.center()
            self.settingsWindow = sw
            disableScrollInsets()
            updateSettingsWindowSizeLimits(clampIfNeeded: false)
        } else {
            settingsWindow?.title = title
            settingsTitleLabel?.stringValue = title
            syncSettingsWindowToCurrentBlock(animate: false)
        }
        scrollSettingsToTop()
        activateApp()
        settingsWindow?.makeKeyAndOrderFront(nil)
        DispatchQueue.main.async { [weak self] in
            self?.disableScrollInsets()
            self?.scrollSettingsToTop()
        }
    }

    func windowDidChangeScreen(_ notification: Notification) {
        guard let w = notification.object as? NSWindow, w === settingsWindow else { return }
        updateSettingsWindowSizeLimits(clampIfNeeded: true)
    }

    func windowWillStartLiveResize(_ notification: Notification) {
        if let w = notification.object as? NSWindow, w === settingsWindow {
            isLiveResizingSettings = true
        }
    }

    func windowWillResize(_ sender: NSWindow, to frameSize: NSSize) -> NSSize {
        guard sender === settingsWindow else { return frameSize }
        let (minH, maxH, tbH) = computeSettingsBounds(for: sender)
        let fixedFrameW = sender.frameRect(forContentRect: NSRect(x: 0, y: 0, width: settingsFixedW, height: minH)).width
        let targetContentH = max(minH, min(maxH, frameSize.height - tbH))
        return NSSize(width: fixedFrameW, height: targetContentH + tbH)
    }

    func windowWillUseStandardFrame(_ window: NSWindow, defaultFrame newFrame: NSRect) -> NSRect {
        guard window === settingsWindow else { return newFrame }
        let (_, maxH, _) = computeSettingsBounds(for: window)
        if let fullH = blockSnapHeights[settingsFullBlockIndex], abs(fullH - maxH) <= 1.5 {
            currentSettingsBlockIndex = settingsFullBlockIndex
        } else {
            currentSettingsBlockIndex = nil
        }
        var target = window.frameRect(forContentRect: NSRect(x: 0, y: 0, width: settingsFixedW, height: maxH))
        target.origin.x = window.frame.origin.x
        target.origin.y = window.frame.maxY - target.height
        if let vis = (window.screen ?? NSScreen.main)?.visibleFrame {
            if target.minY < vis.minY { target.origin.y = vis.minY }
            if target.maxY > vis.maxY { target.origin.y = vis.maxY - target.height }
        }
        return target
    }

    func windowDidEndLiveResize(_ notification: Notification) {
        guard let w = notification.object as? NSWindow, w === settingsWindow else { return }
        isLiveResizingSettings = false
        let (minH, maxH, _) = computeSettingsBounds(for: w)
        let curH = w.contentRect(forFrameRect: w.frame).height
        let snap = nearestSnapStop(for: curH, minH: minH, maxH: maxH)
        currentSettingsBlockIndex = snap.blockIndex
        if abs(curH - snap.height) > 0.5 {
            setSettingsContentHeight(w, targetH: snap.height, minH: minH, maxH: maxH, animate: true)
        }
    }

    private func resetSettingsWindowHeight() {
        currentSettingsBlockIndex = settingsDefaultBlockIndex
        scrollSettingsToTop()
        syncSettingsWindowToCurrentBlock(animate: true)
        DispatchQueue.main.async { [weak self] in
            self?.disableScrollInsets()
            self?.scrollSettingsToTop()
        }
    }

    func windowWillClose(_ notification: Notification) {
        if let w = notification.object as? NSWindow, w === settingsWindow {
            isLiveResizingSettings = false
            scrollSettingsToTop()
            mgr.showSettings = false
        }
    }

    @objc private func showAbout() {
        let title = L10n.t(mgr.appLanguage, "About Holiday Forest", "Про Святковий ліс", "О программе Праздничный лес")
        if aboutWindow == nil {
            let aw = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 336, height: 220),
                styleMask: [.titled, .closable],
                backing: .buffered,
                defer: false
            )
            aw.title = title
            aw.titleVisibility = .hidden
            aw.titlebarAppearsTransparent = true
            aw.titlebarSeparatorStyle = .none
            aw.appearance = NSAppearance(named: .aqua)
            aw.backgroundColor = NSColor.white
            aw.isOpaque = true
            aw.isMovableByWindowBackground = true
            aw.isReleasedWhenClosed = false
            aw.delegate = self

            let hosting = NSHostingView(rootView: HolidayForestAboutView(mgr: mgr))
            aw.contentView = hosting
            hosting.layoutSubtreeIfNeeded()
            let fitH = max(180, ceil(hosting.fittingSize.height))
            aw.setContentSize(NSSize(width: 336, height: fitH))
            aw.center()
            self.aboutWindow = aw
        } else {
            aboutWindow?.title = title
        }
        activateApp()
        aboutWindow?.makeKeyAndOrderFront(nil)
    }

    @objc private func onQuit() { NSApp.terminate(nil) }

    private func rebuildMenu() {
        let lang = mgr.appLanguage
        let m = NSMenu()

        let about = NSMenuItem(
            title: L10n.t(lang, "About Holiday Forest", "Про Святковий ліс", "О программе Праздничный лес"),
            action: #selector(showAbout),
            keyEquivalent: ""
        )
        about.target = self
        m.addItem(about)

        m.addItem(.separator())

        let wp = NSMenuItem(
            title: L10n.t(lang, "Desktop Wallpaper", "Живі шпалери", "Живые обои"),
            action: #selector(toggleWallpaper),
            keyEquivalent: ""
        )
        wp.target = self
        wp.state = mgr.showDesktopWallpaper ? .on : .off
        m.addItem(wp)

        let pv = NSMenuItem(
            title: L10n.t(lang, "Fullscreen Screensaver", "Заставка на весь екран", "Заставка на весь экран"),
            action: #selector(openFullscreenPreview),
            keyEquivalent: "f"
        )
        pv.target = self
        pv.image = NSImage(systemSymbolName: "viewfinder", accessibilityDescription: nil)
        m.addItem(pv)

        m.addItem(.separator())

        let hf = NSMenuItem(
            title: L10n.t(lang, "Holiday Forest", "Святковий ліс", "Праздничный лес"),
            action: #selector(toggleHolidayForest),
            keyEquivalent: ""
        )
        hf.target = self
        hf.state = mgr.heroesEnabled ? .on : .off
        m.addItem(hf)

        m.addItem(.separator())

        let cfg = NSMenuItem(
            title: L10n.t(lang, "Settings", "Налаштування", "Настройки"),
            action: #selector(openSettings),
            keyEquivalent: ","
        )
        cfg.target = self
        cfg.image = NSImage(systemSymbolName: "gearshape", accessibilityDescription: nil)
        m.addItem(cfg)

        m.addItem(.separator())

        let q = NSMenuItem(
            title: L10n.t(lang, "Quit", "Вихід", "Выход"),
            action: #selector(onQuit),
            keyEquivalent: "q"
        )
        q.target = self
        q.image = NSImage(systemSymbolName: "power", accessibilityDescription: nil)
        m.addItem(q)

        statusItem.menu = m
    }

    func applicationWillTerminate(_ notification: Notification) {
        if let act = wallpaperActivity { ProcessInfo.processInfo.endActivity(act); wallpaperActivity = nil }
        if let km = keyMonitor { NSEvent.removeMonitor(km) }
        if let so = spaceObserver { NSWorkspace.shared.notificationCenter.removeObserver(so) }
        mgr.applyPendingUpdateOnExitIfNeeded()
    }
}
