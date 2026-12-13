import Cocoa
import SwiftUI

// MARK: - Adaptive Antigravity Cold-White / Neutral-Dark Theme

private func dynColor(_ l: (CGFloat, CGFloat, CGFloat, CGFloat),
                      _ d: (CGFloat, CGFloat, CGFloat, CGFloat)) -> Color {
    Color(nsColor: NSColor(name: nil) { app in
        let c = app.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? d : l
        return NSColor(srgbRed: c.0, green: c.1, blue: c.2, alpha: c.3)
    })
}

private enum Theme {
    static let surface      = dynColor((1.00, 1.00, 1.00, 1.00), (0.105, 0.110, 0.122, 1.00))
    static let pillSurface  = dynColor((1.00, 1.00, 1.00, 0.70), (0.118, 0.125, 0.141, 0.70))
    static let subtleFill   = dynColor((0.957, 0.961, 0.969, 1.0), (0.149, 0.157, 0.176, 1.0))
    static let activeRow    = dynColor((0.945, 0.953, 0.965, 1.0), (0.165, 0.176, 0.200, 1.0))
    static let border       = dynColor((0.894, 0.902, 0.922, 1.0), (1.0, 1.0, 1.0, 0.10))
    static let divider      = dynColor((0.925, 0.933, 0.949, 1.0), (1.0, 1.0, 1.0, 0.08))
    static let track        = dynColor((0.918, 0.925, 0.941, 1.0), (1.0, 1.0, 1.0, 0.10))
    static let inkPrimary   = dynColor((0.094, 0.094, 0.106, 1.0), (0.957, 0.957, 0.965, 1.0))
    static let inkSecondary = dynColor((0.420, 0.447, 0.502, 1.0), (0.612, 0.639, 0.686, 1.0))
    static let inkTertiary  = dynColor((0.612, 0.639, 0.686, 1.0), (0.420, 0.447, 0.502, 1.0))
    static let graphite     = dynColor((0.145, 0.153, 0.173, 1.0), (0.910, 0.918, 0.933, 1.0))

    static func health(_ h: HealthLevel) -> Color {
        switch h {
        case .green:  return dynColor((0.063, 0.725, 0.506, 1.0), (0.204, 0.827, 0.600, 1.0))
        case .yellow: return dynColor((0.898, 0.580, 0.039, 1.0), (0.984, 0.749, 0.141, 1.0))
        case .red:    return dynColor((0.898, 0.282, 0.302, 1.0), (0.973, 0.443, 0.443, 1.0))
        }
    }
}

// MARK: - Store

final class HUDStore: ObservableObject {
    @Published var recent: [SessionSnapshot] = []
    @Published var previewId: String? = nil
    @Published var autoId: String? = nil
    @Published var onlyInAgy: Bool = true

    var liveActive: SessionSnapshot? {
        if let a = autoId, let s = recent.first(where: { $0.id == a }) { return s }
        return recent.first
    }

    var active: SessionSnapshot? {
        if let p = previewId, let s = recent.first(where: { $0.id == p }) { return s }
        return liveActive
    }

    var onSelect: ((String) -> Void)?
    var onCollapse: (() -> Void)?
    var onToggleOnlyInAgy: (() -> Void)?
    var onResetPos: (() -> Void)?
    var onQuit: (() -> Void)?
}

// MARK: - Compact Pure-Readout Floating Strip

struct FloatingStripView: View {
    @ObservedObject var store: HUDStore

    var body: some View {
        HStack(spacing: 6) {
            if let snap = store.liveActive {
                let hCol = Theme.health(snap.health)
                Circle().fill(hCol).frame(width: 6.5, height: 6.5)
                let prefix = snap.isEstimated ? "~" : ""
                HStack(spacing: 2.5) {
                    Text("\(prefix)\(TranscriptAnalyzer.fmtK(snap.latestCtx))")
                        .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                        .foregroundStyle(Theme.inkPrimary)
                    Text("/ 512k")
                        .font(.system(size: 10.5).monospacedDigit())
                        .foregroundStyle(Theme.inkTertiary)
                    Text("· \(snap.pct)%")
                        .font(.system(size: 11, weight: .medium).monospacedDigit())
                        .foregroundStyle(snap.health == .green ? Theme.inkSecondary : hCol)
                }
                if snap.compactionCount > 0 {
                    let urgent = snap.baselinePoisoned || snap.compactionCount >= 3
                    Text("CP\(snap.compactionCount)\(snap.baselinePoisoned ? "!" : "")")
                        .font(.system(size: 9.5, weight: .semibold).monospacedDigit())
                        .padding(.horizontal, 4.5)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(urgent ? Theme.health(.red).opacity(0.14) : Theme.subtleFill))
                        .foregroundStyle(urgent ? Theme.health(.red) : Theme.inkSecondary)
                }
            } else {
                Circle().fill(Theme.inkTertiary).frame(width: 6.5, height: 6.5)
                Text("AGY · 待机").font(.system(size: 11.5, weight: .medium)).foregroundStyle(Theme.inkSecondary)
            }
        }
        .padding(.horizontal, 11)
        .frame(height: 28)
        .background(Theme.pillSurface, in: Capsule())
        .overlay(Capsule().strokeBorder(Theme.border, lineWidth: 0.85))
        .fixedSize()
    }
}

// MARK: - Detail Card

struct DetailCardView: View {
    @ObservedObject var store: HUDStore
    @State private var hoveredRow: String? = nil
    @State private var hoveredBtn: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            if let snap = store.active { hero(snap) } else {
                Text("暂无活跃会话").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.inkPrimary)
            }

            Rectangle().fill(Theme.divider).frame(height: 1)

            sessionsList

            if let snap = store.active { statusStrip(snap) }

            Rectangle().fill(Theme.divider).frame(height: 1)

            footer
        }
        .padding(14)
        .frame(width: 318)
        .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(Theme.surface))
        .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(Theme.border, lineWidth: 0.85))
        .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
    }

    @ViewBuilder
    private func hero(_ snap: SessionSnapshot) -> some View {
        let hCol = Theme.health(snap.health)
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 8) {
                Text(snap.title)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(Theme.inkPrimary)
                    .lineLimit(1)
                Spacer(minLength: 4)
                HStack(spacing: 4) {
                    Circle().fill(hCol).frame(width: 5.5, height: 5.5)
                    Text(snap.badgeText).font(.system(size: 10.5, weight: .semibold))
                }
                .foregroundStyle(hCol)
                .padding(.horizontal, 7).padding(.vertical, 2.5)
                .background(Capsule().fill(hCol.opacity(0.11)))

                Button { store.onCollapse?() } label: {
                    Image(systemName: "chevron.up")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(hoveredBtn == "collapse" ? Theme.inkPrimary : Theme.inkSecondary)
                        .frame(width: 22, height: 22)
                        .background(Circle().fill(hoveredBtn == "collapse" ? Theme.subtleFill : Color.clear))
                }
                .buttonStyle(.plain).focusEffectDisabled().focusable(false)
                .help("收起")
                .onHover { hoveredBtn = $0 ? "collapse" : nil }
            }

            HStack(alignment: .firstTextBaseline, spacing: 4) {
                let prefix = snap.isEstimated ? "~" : ""
                Text("\(prefix)\(TranscriptAnalyzer.fmtK(snap.latestCtx))")
                    .font(.system(size: 23, weight: .bold).monospacedDigit())
                    .foregroundStyle(Theme.inkPrimary)
                Text("/ 512k").font(.system(size: 12).monospacedDigit()).foregroundStyle(Theme.inkTertiary)
                if snap.isEstimated {
                    Text("刚压缩").font(.system(size: 10.5)).foregroundStyle(Theme.inkTertiary)
                }
                Spacer()
                Text("\(snap.pct)%")
                    .font(.system(size: 13.5, weight: .semibold).monospacedDigit())
                    .foregroundStyle(snap.health == .green ? Theme.inkSecondary : hCol)
            }
            .padding(.top, -2)

            VStack(spacing: 3.5) {
                GeometryReader { g in
                    let w = g.size.width
                    let r = min(1.0, max(0.0, Double(snap.latestCtx) / Double(TranscriptAnalyzer.ceiling)))
                    ZStack(alignment: .leading) {
                        Capsule().fill(Theme.track)
                        if r > 0 {
                            Capsule().fill(hCol).frame(width: max(5.5, w * r))
                                .animation(.easeOut(duration: 0.18), value: r)
                                .animation(.easeOut(duration: 0.18), value: snap.health)
                        }
                        Rectangle().fill(Theme.inkSecondary.opacity(0.32)).frame(width: 1, height: 5.5).offset(x: w * (220.0 / 512.0))
                        Rectangle().fill(Theme.health(.red).opacity(0.50)).frame(width: 1, height: 5.5).offset(x: w * (350.0 / 512.0))
                    }
                }.frame(height: 5.5)

                GeometryReader { g in
                    let w = g.size.width
                    ZStack(alignment: .leading) {
                        Text("0")
                        Text("220k").offset(x: w * (220.0 / 512.0) - 12)
                        Text("350k").offset(x: w * (350.0 / 512.0) - 12)
                        HStack { Spacer(); Text("512k") }
                    }.font(.system(size: 9.5).monospacedDigit()).foregroundStyle(Theme.inkTertiary)
                }.frame(height: 11)
            }

            HStack(spacing: 6) {
                tile("峰值", TranscriptAnalyzer.fmtK(snap.peakCtx), false)
                tile("压缩", "\(snap.compactionCount) 次", snap.compactionCount >= 3)
                tile("底噪", snap.latestBaseline.map { (snap.isEstimated ? "~" : "") + TranscriptAnalyzer.fmtK($0) } ?? "—", snap.baselinePoisoned)
            }
        }
    }

    private func tile(_ label: String, _ value: String, _ danger: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2.5) {
            Text(label).font(.system(size: 10)).foregroundStyle(Theme.inkSecondary)
            Text(value).font(.system(size: 12, weight: .semibold).monospacedDigit())
                .foregroundStyle(danger ? Theme.health(.red) : Theme.inkPrimary)
        }
        .padding(.horizontal, 9).padding(.vertical, 6.5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.subtleFill))
    }

    private var sessionsList: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("活跃会话")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Theme.inkSecondary)
            VStack(spacing: 2) {
                ForEach(Array(store.recent.prefix(6))) { snap in row(snap) }
            }
        }
    }

    private func row(_ snap: SessionSnapshot) -> some View {
        let isActive = store.active?.id == snap.id
        let hover = hoveredRow == snap.id
        return Button { store.onSelect?(snap.id) } label: {
            HStack(spacing: 7) {
                Capsule().fill(isActive ? Theme.graphite : Color.clear).frame(width: 2.5, height: 13)
                Circle().fill(Theme.health(snap.health)).frame(width: 6, height: 6)
                Text(snap.title)
                    .font(.system(size: 11.5, weight: isActive ? .semibold : .regular))
                    .foregroundStyle(Theme.inkPrimary).lineLimit(1)
                Spacer(minLength: 4)
                if snap.compactionCount > 0 {
                    let urgent = snap.baselinePoisoned || snap.compactionCount >= 3
                    Text("CP\(snap.compactionCount)")
                        .font(.system(size: 9.5, weight: .medium).monospacedDigit())
                        .foregroundStyle(urgent ? Theme.health(.red) : Theme.inkSecondary)
                }
                Text("\(snap.isEstimated ? "~" : "")\(TranscriptAnalyzer.fmtK(snap.latestCtx))")
                    .font(.system(size: 11, weight: .medium).monospacedDigit())
                    .foregroundStyle(isActive ? Theme.inkPrimary : Theme.inkSecondary)
                    .frame(minWidth: 38, alignment: .trailing)
            }
            .padding(.leading, 4).padding(.trailing, 8).padding(.vertical, 5.5)
            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(isActive ? Theme.activeRow : (hover ? Theme.subtleFill : Color.clear)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).focusEffectDisabled().focusable(false)
        .onHover { hoveredRow = $0 ? snap.id : nil }
    }

    private func statusStrip(_ snap: SessionSnapshot) -> some View {
        let isWarn = !snap.advice.isEmpty, hCol = Theme.health(snap.health)
        let icon = isWarn ? (snap.health == .red ? "exclamationmark.triangle.fill" : "info.circle.fill") : "checkmark.circle.fill"
        return HStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 11)).foregroundStyle(hCol)
            Text(isWarn ? snap.advice : "上下文状态健康，当前会话可继续流畅推进。")
                .font(.system(size: 11))
                .foregroundStyle(isWarn ? Theme.inkPrimary.opacity(0.88) : Theme.inkSecondary)
                .lineLimit(2)
        }
        .padding(.horizontal, 9)
        .frame(maxWidth: .infinity, minHeight: 38, maxHeight: 38, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(isWarn ? hCol.opacity(0.09) : Theme.subtleFill))
    }

    private var footer: some View {
        HStack(spacing: 6) {
            footBtn("agy", store.onlyInAgy ? "仅 AGY ✓" : "全桌面") { store.onToggleOnlyInAgy?() }
            Spacer()
            footBtn("reset", "复位") { store.onResetPos?() }
            footBtn("quit", "退出") { store.onQuit?() }
        }
    }

    private func footBtn(_ key: String, _ title: String, action: @escaping () -> Void) -> some View {
        let hover = hoveredBtn == key
        return Button(action: action) {
            Text(title).font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(hover ? Theme.inkPrimary : Theme.inkSecondary)
                .padding(.horizontal, 6).padding(.vertical, 3)
                .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(hover ? Theme.subtleFill : Color.clear))
        }
        .buttonStyle(.plain).focusEffectDisabled().focusable(false)
        .onHover { hoveredBtn = $0 ? key : nil }
    }
}

// MARK: - Window Helpers

final class NonActivatingPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

final class MovableHostView<Content: View>: NSHostingView<Content> {
    override var mouseDownCanMoveWindow: Bool { true }
}

/// Hosting view for the floating pill: keeps native `.intrinsicContentSize` auto-sizing
/// while distinguishing <4pt clicks (expand detail card) from >=4pt drags (move pill).
final class PillHostView<Content: View>: NSHostingView<Content> {
    var onClick: (() -> Void)?
    var onDragEnd: ((NSPoint) -> Void)?
    var onHoverChanged: ((Bool) -> Void)?
    var onLayout: (() -> Void)?

    private var dragStartScreen: NSPoint?
    private var dragStartOrigin: NSPoint?
    private var didDrag = false
    private var trackingArea: NSTrackingArea?

    var isPointerDown: Bool { dragStartScreen != nil }

    override func layout() {
        super.layout()
        onLayout?()
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let old = trackingArea { removeTrackingArea(old) }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) { onHoverChanged?(true) }
    override func mouseExited(with event: NSEvent) { onHoverChanged?(false) }

    override func hitTest(_ point: NSPoint) -> NSView? {
        bounds.contains(point) ? self : nil
    }

    override func mouseDown(with event: NSEvent) {
        dragStartScreen = NSEvent.mouseLocation
        dragStartOrigin = window?.frame.origin
        didDrag = false
    }

    override func mouseDragged(with event: NSEvent) {
        guard let start = dragStartScreen, let orig = dragStartOrigin, let win = window else { return }
        let cur = NSEvent.mouseLocation
        let dx = cur.x - start.x, dy = cur.y - start.y
        if !didDrag && hypot(dx, dy) < 4.0 { return }
        didDrag = true
        win.setFrameOrigin(NSPoint(x: orig.x + dx, y: orig.y + dy))
    }

    override func mouseUp(with event: NSEvent) {
        let wasDrag = didDrag
        let origin = window?.frame.origin
        dragStartScreen = nil
        dragStartOrigin = nil
        didDrag = false
        if wasDrag {
            if let origin = origin { onDragEnd?(origin) }
        } else {
            onClick?()
        }
    }
}

// MARK: - App Delegate

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let analyzer = TranscriptAnalyzer()
    private let store = HUDStore()
    private let bg = DispatchQueue(label: "agy.hud.scan", qos: .utility)

    private var stripPanel: NonActivatingPanel!
    private var stripHost: PillHostView<FloatingStripView>!
    private var cardPanel: NonActivatingPanel!
    private var cardHost: MovableHostView<DetailCardView>!

    private var isCardOpen = false
    private var cardDidMove = false
    private var cardAnchoredRight = true
    private var cardAnchoredTop = true
    private var isScanning = false
    private var stripSizeQueued = false
    private var pendingRightEdge: CGFloat? = nil
    private var adjustingCardFrame = false
    private var pillAnchoredRight = true
    private var frozenOrder: [String] = []
    private var lastSidebarId: String? = nil
    private var clickMonitor: Any?
    private var timer: Timer?

    private let kOnlyAgy = "onlyShowInAntigravity"
    private let kPosX = "pillOriginX"
    private let kPosY = "pillOriginY"
    private let kPosAnchorX = "pillAnchorX"
    private let kPosAnchoredRight = "pillAnchoredRight"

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
            if self.store.onlyInAgy && !self.isAgyFront() && self.isCardOpen {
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
        NotificationCenter.default.addObserver(
            self, selector: #selector(cardMoved),
            name: NSWindow.didMoveNotification, object: cardPanel
        )

        refresh(force: true)
        timer = Timer.scheduledTimer(withTimeInterval: 1.2, repeats: true) { [weak self] _ in self?.refresh() }
        updateStripVisibility()
    }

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
        let saved = savedPosition(for: size)
        stripPanel.setFrame(NSRect(origin: saved.origin, size: size), display: false)
        pillAnchoredRight = saved.anchoredRight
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

    private func openCardFromPill() {
        guard !isCardOpen else { return }
        frozenOrder = store.recent.map(\.id)
        isCardOpen = true
        cardDidMove = false

        cardHost.layoutSubtreeIfNeeded()
        let fit = cardHost.fittingSize
        let w = ceil(fit.width), h = ceil(fit.height)
        let pFrame = stripPanel.frame
        let scr = (stripPanel.screen ?? screenFor(frame: pFrame))?.visibleFrame
            ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        pillAnchoredRight = (pFrame.midX >= scr.midX)
        cardAnchoredRight = pillAnchoredRight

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
        let scr = (cardPanel.screen ?? screenFor(frame: cur))?.visibleFrame
            ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let x = max(scr.minX + 8, min(scr.maxX - w - 8, cur.minX))
        let rawY = cardAnchoredTop ? (cur.maxY - h) : cur.minY
        let y = max(scr.minY + 8, min(scr.maxY - h - 8, rawY))
        adjustingCardFrame = true
        cardPanel.setFrame(NSRect(x: x, y: y, width: w, height: h), display: true)
        adjustingCardFrame = false
        cardPanel.invalidateShadow()
    }

    private func screenFor(point: NSPoint) -> NSScreen? {
        NSScreen.screens.first(where: { $0.frame.contains(point) })
    }

    private func screenFor(frame: NSRect) -> NSScreen? {
        var best: NSScreen? = nil
        var bestArea: CGFloat = 0
        for s in NSScreen.screens {
            let inter = s.frame.intersection(frame)
            if !inter.isNull {
                let area = inter.width * inter.height
                if area > bestArea { bestArea = area; best = s }
            }
        }
        return best ?? NSScreen.main ?? NSScreen.screens.first
    }

    private func clampOrigin(_ origin: NSPoint, size: NSSize, on screen: NSScreen? = nil) -> NSPoint {
        let scr = (screen ?? screenFor(frame: NSRect(origin: origin, size: size)))?.visibleFrame
            ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let x = max(scr.minX + 8, min(scr.maxX - size.width - 8, origin.x))
        let y = max(scr.minY + 8, min(scr.maxY - size.height - 8, origin.y))
        return NSPoint(x: x, y: y)
    }

    private func updatePillAnchor(for frame: NSRect, on screen: NSScreen? = nil) {
        let scr = (screen ?? screenFor(frame: frame))?.visibleFrame
            ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        pillAnchoredRight = (frame.midX >= scr.midX)
    }

    private func handleStripDragEnd(_ pt: NSPoint) {
        pendingRightEdge = nil
        let size = stripPanel.frame.size
        let rawFrame = NSRect(origin: pt, size: size)
        let targetScreen = screenFor(point: NSEvent.mouseLocation) ?? screenFor(frame: rawFrame)
        let clamped = clampOrigin(pt, size: size, on: targetScreen)
        if abs(clamped.x - pt.x) > 0.5 || abs(clamped.y - pt.y) > 0.5 {
            stripPanel.setFrameOrigin(clamped)
        }
        let finalFrame = NSRect(origin: clamped, size: size)
        updatePillAnchor(for: finalFrame, on: targetScreen)
        savePosition(for: finalFrame, anchoredRight: pillAnchoredRight)
    }

    private func syncPillAnchorFromCard() {
        pendingRightEdge = nil
        let cFrame = cardPanel.frame
        let pSize = measuredStripSize()
        let targetScreen = screenFor(frame: cFrame)
        let scr = targetScreen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let raw = NSPoint(
            x: cardAnchoredRight ? (cFrame.maxX - pSize.width) : cFrame.minX,
            y: cardAnchoredTop ? (cFrame.maxY - pSize.height) : cFrame.minY
        )
        let pt = clampOrigin(raw, size: pSize, on: targetScreen)
        let finalFrame = NSRect(origin: pt, size: pSize)
        pillAnchoredRight = (finalFrame.midX >= scr.midX)
        stripPanel.setFrame(finalFrame, display: false)
        savePosition(for: finalFrame, anchoredRight: pillAnchoredRight)
    }

    @objc private func cardMoved() {
        guard isCardOpen && !adjustingCardFrame else { return }
        cardDidMove = true
    }

    private func savePosition(for frame: NSRect, anchoredRight: Bool) {
        let d = UserDefaults.standard
        let anchorX = anchoredRight ? frame.maxX : frame.minX
        d.set(Double(anchorX), forKey: kPosAnchorX)
        d.set(anchoredRight, forKey: kPosAnchoredRight)
        d.set(Double(frame.origin.x), forKey: kPosX)
        d.set(Double(frame.origin.y), forKey: kPosY)
    }

    private func defaultOrigin(for size: NSSize, on screen: NSScreen? = nil) -> NSPoint {
        let scr = (screen ?? NSScreen.main ?? NSScreen.screens.first)?.visibleFrame
            ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        return NSPoint(x: scr.maxX - size.width - 16, y: scr.maxY - size.height - 16)
    }

    private func savedPosition(for size: NSSize) -> (origin: NSPoint, anchoredRight: Bool) {
        let d = UserDefaults.standard
        if d.object(forKey: kPosAnchorX) != nil && d.object(forKey: kPosY) != nil {
            let right = d.bool(forKey: kPosAnchoredRight)
            let anchorX = d.double(forKey: kPosAnchorX)
            let y = d.double(forKey: kPosY)
            let raw = NSPoint(x: right ? (anchorX - size.width) : anchorX, y: y)
            return (clampOrigin(raw, size: size), right)
        }
        if d.object(forKey: kPosX) != nil && d.object(forKey: kPosY) != nil {
            let raw = NSPoint(x: d.double(forKey: kPosX), y: d.double(forKey: kPosY))
            let clamped = clampOrigin(raw, size: size)
            let frame = NSRect(origin: clamped, size: size)
            let scr = screenFor(frame: frame)?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
            return (clamped, frame.midX >= scr.midX)
        }
        return (defaultOrigin(for: size), true)
    }

    private func resetPos() {
        let targetScreen = cardPanel.screen ?? stripPanel.screen ?? NSScreen.main ?? NSScreen.screens.first
        if isCardOpen { closeCard(syncAnchor: false, showStrip: false) }
        let d = UserDefaults.standard
        d.removeObject(forKey: kPosX)
        d.removeObject(forKey: kPosY)
        d.removeObject(forKey: kPosAnchorX)
        d.removeObject(forKey: kPosAnchoredRight)
        pendingRightEdge = nil
        pillAnchoredRight = true
        let size = measuredStripSize()
        let origin = defaultOrigin(for: size, on: targetScreen)
        stripPanel.setFrame(NSRect(origin: origin, size: size), display: true)
        stripPanel.invalidateShadow()
        updateStripVisibility()
    }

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
        let hasPendingAnchor = (!stripHost.isPointerDown && pendingRightEdge != nil)
        guard sizeChanged || hasPendingAnchor else { return }

        var targetOrigin = frame.origin
        if stripHost.isPointerDown {
            if pillAnchoredRight && pendingRightEdge == nil { pendingRightEdge = frame.maxX }
        } else {
            let anchorRightX = pendingRightEdge ?? frame.maxX
            pendingRightEdge = nil
            if pillAnchoredRight {
                targetOrigin.x = anchorRightX - newSize.width
            }
            targetOrigin = clampOrigin(targetOrigin, size: newSize, on: screenFor(frame: frame))
        }

        stripPanel.setFrame(NSRect(origin: targetOrigin, size: newSize), display: true)
        stripPanel.invalidateShadow()
    }

    @objc private func frontChanged() {
        let agy = isAgyFront()
        if store.onlyInAgy && !agy && isCardOpen { closeCard() }
        updateStripVisibility()
        if !store.onlyInAgy || agy { refresh(force: true) }
    }

    private func isAgyFront() -> Bool {
        guard let bid = NSWorkspace.shared.frontmostApplication?.bundleIdentifier else { return false }
        return bid == "com.google.antigravity" || bid.hasPrefix("com.google.antigravity.") || bid == Bundle.main.bundleIdentifier
    }

    private func updateStripVisibility() {
        if isCardOpen {
            stripPanel.orderOut(nil)
            return
        }
        if !store.onlyInAgy || isAgyFront() {
            syncStripSize()
            stripPanel.alphaValue = stripPanel.frame.contains(NSEvent.mouseLocation) ? 1.0 : 0.78
            stripPanel.orderFrontRegardless()
        } else {
            stripPanel.orderOut(nil)
        }
    }

    private func refresh(force: Bool = false) {
        if !force && store.onlyInAgy && !isAgyFront() && !isCardOpen { return }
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
