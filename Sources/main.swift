import Cocoa
import SwiftUI

// MARK: - App Delegate

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let analyzer = TranscriptAnalyzer()
    private let store = HUDStore()
    private let bg = DispatchQueue(label: "agy.hud.scan", qos: .utility)

    private var stripPanel: NonActivatingPanel!
    private var stripHost: PillHostView<FloatingStripView>!
    private var cardPanel: NonActivatingPanel!
    private var cardHost: MovableHostView<DetailCardView>!

    private var anchor = PillAnchor()
    private var isCardOpen = false
    private var cardDidMove = false
    private var cardAnchoredRight = true
    private var cardAnchoredTop = true
    private var isScanning = false
    private var stripSizeQueued = false
    private var adjustingCardFrame = false
    private var lastFollowedDisplayID: CGDirectDisplayID? = nil
    private var lastStripDisplayID: CGDirectDisplayID? = nil
    private var screenFollowWork: DispatchWorkItem? = nil
    private var frozenOrder: [String] = []
    private var lastSidebarId: String? = nil
    private var clickMonitor: Any?
    private var mouseUpMonitor: Any?
    private var timer: Timer?

    private let kOnlyAgy = "onlyShowInAntigravity"

    func applicationDidFinishLaunching(_ note: Notification) {
        let bid = Bundle.main.bundleIdentifier ?? "local.agy.context-hud"
        for old in NSRunningApplication.runningApplications(withBundleIdentifier: bid)
            where old.processIdentifier != ProcessInfo.processInfo.processIdentifier { old.terminate() }

        let d = UserDefaults.standard
        store.onlyInAgy = d.object(forKey: kOnlyAgy) == nil ? true : d.bool(forKey: kOnlyAgy)

        store.onSelect = { [weak self] id in self?.store.previewId = id }
        store.onCollapse = { [weak self] in self?.closeCard() }
        store.onToggleOnlyInAgy = { [weak self] in
            guard let self = self else { return }
            self.store.onlyInAgy.toggle()
            d.set(self.store.onlyInAgy, forKey: self.kOnlyAgy)
            if self.store.onlyInAgy && !DisplayLocator.isAgyFront() && self.isCardOpen {
                self.closeCard()
            } else {
                self.updateStripVisibility()
            }
            if !self.store.onlyInAgy { self.refresh(force: true) }
        }
        store.onResetPos = { [weak self] in self?.resetPos() }
        store.onQuit = { NSApp.terminate(nil) }

        setupStripPanel()
        setupCardPanel()

        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(frontChanged),
            name: NSWorkspace.didActivateApplicationNotification, object: nil
        )
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(spaceChanged),
            name: NSWorkspace.activeSpaceDidChangeNotification, object: nil
        )
        NotificationCenter.default.addObserver(
            self, selector: #selector(screensChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil
        )
        NotificationCenter.default.addObserver(
            self, selector: #selector(cardMoved),
            name: NSWindow.didMoveNotification, object: cardPanel
        )
        mouseUpMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseUp]) { [weak self] _ in
            guard let self = self, NSScreen.screens.count > 1, !self.isCardOpen, !self.stripHost.isPointerDown else { return }
            if self.store.onlyInAgy && !DisplayLocator.isAgyFront() { return }
            self.scheduleScreenFollow(delay: 0.08)
        }

        refresh(force: true)
        timer = Timer.scheduledTimer(withTimeInterval: 1.2, repeats: true) { [weak self] _ in self?.refresh() }
        updateStripVisibility()
    }

    func applicationWillTerminate(_ note: Notification) {
        screenFollowWork?.cancel()
        if let m = clickMonitor { NSEvent.removeMonitor(m); clickMonitor = nil }
        if let m = mouseUpMonitor { NSEvent.removeMonitor(m); mouseUpMonitor = nil }
    }

    // MARK: - Panel Setup

    private func setupStripPanel() {
        stripPanel = NonActivatingPanel(
            contentRect: NSRect(x: 0, y: 0, width: 180, height: 28),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false
        )
        stripPanel.isOpaque = false
        stripPanel.backgroundColor = .clear
        stripPanel.hasShadow = true
        stripPanel.level = .floating
        stripPanel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        stripPanel.hidesOnDeactivate = false
        stripPanel.isReleasedWhenClosed = false
        stripPanel.acceptsMouseMovedEvents = true
        stripPanel.isMovableByWindowBackground = false
        stripPanel.alphaValue = 0.78

        stripHost = PillHostView(rootView: FloatingStripView(store: store))
        stripHost.sizingOptions = [.intrinsicContentSize]
        stripHost.onClick = { [weak self] in
            self?.syncStripSize()
            self?.openCardFromPill()
        }
        stripHost.onDragEnd = { [weak self] pt in self?.handleStripDragEnd(pt) }
        stripHost.onHoverChanged = { [weak self] over in
            guard let panel = self?.stripPanel else { return }
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.14
                panel.animator().alphaValue = over ? 1.0 : 0.78
            }
        }
        stripHost.onLayout = { [weak self] in self?.scheduleStripSizeSync() }
        stripPanel.contentView = stripHost

        let size = measuredStripSize()
        let loaded = PillAnchor.load(for: size)
        anchor = loaded.anchor
        let observedScreen = DisplayLocator.activeTargetScreen(onlyInAgy: store.onlyInAgy) ?? DisplayLocator.agyWindowScreen()
        let initialScreen = observedScreen ?? loaded.legacyScreen ?? NSScreen.main ?? NSScreen.screens.first
        lastFollowedDisplayID = DisplayLocator.displayID(of: observedScreen)
        let origin = anchor.origin(for: size, on: initialScreen)
        stripPanel.setFrame(NSRect(origin: origin, size: size), display: false)
        lastStripDisplayID = DisplayLocator.displayID(of: initialScreen)
    }

    private func setupCardPanel() {
        cardPanel = NonActivatingPanel(
            contentRect: NSRect(x: 0, y: 0, width: 318, height: 390),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false
        )
        cardPanel.isOpaque = false
        cardPanel.backgroundColor = .clear
        cardPanel.hasShadow = true
        cardPanel.level = .popUpMenu
        cardPanel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        cardPanel.hidesOnDeactivate = false
        cardPanel.isReleasedWhenClosed = false
        cardPanel.acceptsMouseMovedEvents = true
        cardPanel.isMovableByWindowBackground = true

        cardHost = MovableHostView(rootView: DetailCardView(store: store))
        cardPanel.contentView = cardHost
    }

    // MARK: - Detail Card Lifecycle

    private func openCardFromPill() {
        guard !isCardOpen else { return }
        frozenOrder = store.recent.map(\.id)
        isCardOpen = true
        cardDidMove = false

        cardHost.layoutSubtreeIfNeeded()
        let fit = cardHost.fittingSize
        let w = ceil(fit.width), h = ceil(fit.height)
        let pFrame = stripPanel.frame
        let scr = DisplayLocator.screen(forFrame: pFrame)?.visibleFrame
            ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        cardAnchoredRight = (pFrame.midX >= scr.midX)

        var x = cardAnchoredRight ? (pFrame.maxX - w) : pFrame.minX
        x = max(scr.minX + 8, min(scr.maxX - w - 8, x))
        var y = pFrame.maxY - h
        if y < scr.minY + 8 {
            cardAnchoredTop = false
            y = min(scr.maxY - h - 8, pFrame.minY)
        } else {
            cardAnchoredTop = true
        }
        y = max(scr.minY + 8, min(scr.maxY - h - 8, y))

        adjustingCardFrame = true
        cardPanel.setFrame(NSRect(x: x, y: y, width: w, height: h), display: true)
        adjustingCardFrame = false
        cardPanel.invalidateShadow()

        // Seamlessly morph pill into unified card at the exact same corner
        stripPanel.orderOut(nil)
        showCardWithMonitors()
    }

    private func showCardWithMonitors() {
        cardPanel.alphaValue = 0
        cardPanel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.12
            cardPanel.animator().alphaValue = 1
        }

        clickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            guard let self = self, self.isCardOpen else { return }
            let pt = NSEvent.mouseLocation
            if !self.cardPanel.frame.contains(pt) { self.closeCard() }
        }
    }

    private func closeCard(syncAnchor: Bool = true, showStrip: Bool = true) {
        guard isCardOpen else { return }
        if syncAnchor && cardDidMove { syncPillAnchorFromCard() }
        cardDidMove = false
        isCardOpen = false
        frozenOrder = []
        if let m = clickMonitor { NSEvent.removeMonitor(m); clickMonitor = nil }
        cardPanel.orderOut(nil)
        store.previewId = nil
        if showStrip { updateStripVisibility() }
    }

    private func resizeCardPreservingAnchor() {
        guard isCardOpen else { return }
        cardHost.layoutSubtreeIfNeeded()
        let fit = cardHost.fittingSize
        let w = ceil(fit.width), h = ceil(fit.height)
        let cur = cardPanel.frame
        guard abs(cur.width - w) > 0.5 || abs(cur.height - h) > 0.5 else { return }
        let scr = DisplayLocator.screen(forFrame: cur)?.visibleFrame
            ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let x = max(scr.minX + 8, min(scr.maxX - w - 8, cur.minX))
        let rawY = cardAnchoredTop ? (cur.maxY - h) : cur.minY
        let y = max(scr.minY + 8, min(scr.maxY - h - 8, rawY))
        adjustingCardFrame = true
        cardPanel.setFrame(NSRect(x: x, y: y, width: w, height: h), display: true)
        adjustingCardFrame = false
        cardPanel.invalidateShadow()
    }

    @objc private func cardMoved() {
        guard isCardOpen && !adjustingCardFrame else { return }
        cardDidMove = true
    }

    // MARK: - Positioning & Multi-Monitor Follow

    private func moveStrip(to screen: NSScreen, display: Bool) {
        let size = measuredStripSize()
        let origin = anchor.origin(for: size, on: screen)
        stripPanel.setFrame(NSRect(origin: origin, size: size), display: display)
        stripPanel.invalidateShadow()
        lastStripDisplayID = DisplayLocator.displayID(of: screen)
    }

    private func followActiveScreen(force: Bool = false) {
        guard !isCardOpen, !stripHost.isPointerDown else { return }
        guard let targetScreen = DisplayLocator.activeTargetScreen(onlyInAgy: store.onlyInAgy),
              let targetID = DisplayLocator.displayID(of: targetScreen) else { return }
        let currentID = DisplayLocator.displayID(of: DisplayLocator.intersectingScreen(for: stripPanel.frame))
        if !force && targetID == lastFollowedDisplayID { return }
        lastFollowedDisplayID = targetID
        guard force || currentID != targetID else { return }
        moveStrip(to: targetScreen, display: stripPanel.isVisible)
        if stripPanel.isVisible {
            stripPanel.alphaValue = stripPanel.frame.contains(NSEvent.mouseLocation) ? 1.0 : 0.78
        }
    }

    private func scheduleScreenFollow(delay: TimeInterval) {
        screenFollowWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self = self else { return }
            self.screenFollowWork = nil
            if self.store.onlyInAgy && !DisplayLocator.isAgyFront() { return }
            self.followActiveScreen()
        }
        screenFollowWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    @objc private func spaceChanged() {
        guard !isCardOpen else { return }
        if !store.onlyInAgy || DisplayLocator.isAgyFront() {
            followActiveScreen()
            scheduleScreenFollow(delay: 0.25)
        }
    }

    @objc private func screensChanged() {
        let validIDs = Set(NSScreen.screens.compactMap { DisplayLocator.displayID(of: $0) })
        if let last = lastFollowedDisplayID, !validIDs.contains(last) { lastFollowedDisplayID = nil }
        if let stripID = lastStripDisplayID, !validIDs.contains(stripID) { lastStripDisplayID = nil }

        if !isCardOpen && !stripHost.isPointerDown {
            let prevStripScreen = DisplayLocator.screen(forDisplayID: lastStripDisplayID)
                ?? DisplayLocator.intersectingScreen(for: stripPanel.frame)
            if let target = DisplayLocator.activeTargetScreen(onlyInAgy: store.onlyInAgy),
               let targetID = DisplayLocator.displayID(of: target) {
                if targetID != lastFollowedDisplayID || prevStripScreen == nil {
                    lastFollowedDisplayID = targetID
                    moveStrip(to: target, display: stripPanel.isVisible)
                } else if let prev = prevStripScreen {
                    moveStrip(to: prev, display: stripPanel.isVisible)
                }
            } else if let fallback = prevStripScreen ?? DisplayLocator.agyWindowScreen() ?? NSScreen.main ?? NSScreen.screens.first {
                moveStrip(to: fallback, display: stripPanel.isVisible)
            }
        }

        if isCardOpen {
            let cur = cardPanel.frame
            let cardScreen = DisplayLocator.intersectingScreen(for: cur)
                ?? DisplayLocator.activeTargetScreen(onlyInAgy: store.onlyInAgy)
                ?? NSScreen.main
                ?? NSScreen.screens.first
            let scr = cardScreen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
            let x = max(scr.minX + 8, min(scr.maxX - cur.width - 8, cur.minX))
            let y = max(scr.minY + 8, min(scr.maxY - cur.height - 8, cur.minY))
            adjustingCardFrame = true
            cardPanel.setFrame(NSRect(x: x, y: y, width: cur.width, height: cur.height), display: true)
            adjustingCardFrame = false
            cardPanel.invalidateShadow()
            if !cardDidMove, DisplayLocator.intersectingScreen(for: stripPanel.frame) == nil, let fallback = cardScreen {
                moveStrip(to: fallback, display: false)
            }
        }
    }

    private func handleStripDragEnd(_ pt: NSPoint) {
        let size = stripPanel.frame.size
        let rawFrame = NSRect(origin: pt, size: size)
        let targetScreen = DisplayLocator.screen(forPoint: NSEvent.mouseLocation) ?? DisplayLocator.screen(forFrame: rawFrame)
        let clamped = DisplayLocator.clampOrigin(pt, size: size, on: targetScreen)
        if abs(clamped.x - pt.x) > 0.5 || abs(clamped.y - pt.y) > 0.5 {
            stripPanel.setFrameOrigin(clamped)
        }
        let finalFrame = NSRect(origin: clamped, size: size)
        lastStripDisplayID = DisplayLocator.displayID(of: targetScreen)
        anchor.update(from: finalFrame, on: targetScreen)
        anchor.save()
    }

    private func syncPillAnchorFromCard() {
        let cFrame = cardPanel.frame
        let pSize = measuredStripSize()
        let targetScreen = DisplayLocator.screen(forFrame: cFrame)
        let raw = NSPoint(
            x: cardAnchoredRight ? (cFrame.maxX - pSize.width) : cFrame.minX,
            y: cardAnchoredTop ? (cFrame.maxY - pSize.height) : cFrame.minY
        )
        let pt = DisplayLocator.clampOrigin(raw, size: pSize, on: targetScreen)
        let finalFrame = NSRect(origin: pt, size: pSize)
        stripPanel.setFrame(finalFrame, display: false)
        lastStripDisplayID = DisplayLocator.displayID(of: targetScreen)
        anchor.update(from: finalFrame, on: targetScreen)
        anchor.save()
    }

    private func resetPos() {
        let fallbackFrame = isCardOpen ? cardPanel.frame : stripPanel.frame
        let targetScreen = DisplayLocator.activeTargetScreen(onlyInAgy: store.onlyInAgy)
            ?? DisplayLocator.agyWindowScreen()
            ?? DisplayLocator.screen(forFrame: fallbackFrame)
        if isCardOpen { closeCard(syncAnchor: false, showStrip: false) }
        PillAnchor.clearSaved()
        anchor = PillAnchor()
        lastFollowedDisplayID = DisplayLocator.displayID(of: targetScreen)
        if let scr = targetScreen {
            moveStrip(to: scr, display: true)
        }
        updateStripVisibility()
    }

    // MARK: - Strip Sizing & Visibility

    private func measuredStripSize() -> NSSize {
        stripHost.layoutSubtreeIfNeeded()
        let intrinsic = stripHost.intrinsicContentSize
        let fit = stripHost.fittingSize
        let w = max(intrinsic.width.isFinite ? intrinsic.width : 0, fit.width)
        let h = max(intrinsic.height.isFinite ? intrinsic.height : 0, fit.height)
        return NSSize(width: max(80, ceil(w)), height: max(28, ceil(h)))
    }

    private func scheduleStripSizeSync() {
        guard !stripSizeQueued else { return }
        stripSizeQueued = true
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.stripSizeQueued = false
            self.syncStripSize()
        }
    }

    private func syncStripSize() {
        let newSize = measuredStripSize()
        let frame = stripPanel.frame
        let sizeChanged = abs(frame.width - newSize.width) > 0.5 || abs(frame.height - newSize.height) > 0.5

        let targetOrigin: NSPoint
        if stripHost.isPointerDown {
            guard sizeChanged else { return }
            targetOrigin = frame.origin
        } else {
            let targetScreen = DisplayLocator.screen(forDisplayID: lastStripDisplayID) ?? DisplayLocator.screen(forFrame: frame)
            targetOrigin = anchor.origin(for: newSize, on: targetScreen)
            let originChanged = abs(frame.origin.x - targetOrigin.x) > 0.5 || abs(frame.origin.y - targetOrigin.y) > 0.5
            guard sizeChanged || originChanged else { return }
        }

        stripPanel.setFrame(NSRect(origin: targetOrigin, size: newSize), display: stripPanel.isVisible)
        stripPanel.invalidateShadow()
    }

    @objc private func frontChanged() {
        let agy = DisplayLocator.isAgyFront()
        if store.onlyInAgy && !agy && isCardOpen { closeCard() }
        updateStripVisibility()
        if !store.onlyInAgy || agy {
            scheduleScreenFollow(delay: 0.25)
            refresh(force: true)
        }
    }

    private func updateStripVisibility() {
        if isCardOpen {
            stripPanel.orderOut(nil)
            return
        }
        if !store.onlyInAgy || DisplayLocator.isAgyFront() {
            followActiveScreen()
            syncStripSize()
            stripPanel.alphaValue = stripPanel.frame.contains(NSEvent.mouseLocation) ? 1.0 : 0.78
            stripPanel.orderFrontRegardless()
        } else {
            stripPanel.orderOut(nil)
        }
    }

    // MARK: - Session Polling

    private func refresh(force: Bool = false) {
        if !force && store.onlyInAgy && !DisplayLocator.isAgyFront() && !isCardOpen { return }
        followActiveScreen()
        guard !isScanning else { return }
        isScanning = true
        bg.async { [weak self] in
            guard let self = self else { return }
            let list = self.analyzer.fetchRecentSessions(limit: 6)
            DispatchQueue.main.async {
                self.isScanning = false
                let topId = list.first?.id
                if let prev = self.lastSidebarId, let cur = topId, cur != prev { self.store.previewId = nil }
                self.lastSidebarId = topId
                if self.store.autoId != topId { self.store.autoId = topId }

                let nextRecent: [SessionSnapshot]
                if self.isCardOpen && !self.frozenOrder.isEmpty {
                    let map = Dictionary(list.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
                    var ord = self.frozenOrder.compactMap { map[$0] }
                    for s in list where !self.frozenOrder.contains(s.id) { ord.append(s) }
                    nextRecent = ord
                } else {
                    nextRecent = list
                }

                let oldCount = min(self.store.recent.count, 6)
                let newCount = min(nextRecent.count, 6)
                if self.store.recent != nextRecent {
                    self.store.recent = nextRecent
                    self.scheduleStripSizeSync()
                    if self.isCardOpen && oldCount != newCount {
                        DispatchQueue.main.async { [weak self] in self?.resizeCardPreservingAnchor() }
                    }
                } else {
                    self.scheduleStripSizeSync()
                }
            }
        }
    }
}

// MARK: - Entry

if CommandLine.arguments.contains("--selftest") {
    let list = TranscriptAnalyzer().fetchRecentSessions(limit: 6)
    for s in list {
        print("[\(s.health.rawValue)] \(TranscriptAnalyzer.fmtK(s.latestCtx))/512k (\(s.pct)%) CP=\(s.compactionCount) | \(s.title)")
    }
    exit(0)
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let delegate = AppDelegate()
app.delegate = delegate
app.run()
