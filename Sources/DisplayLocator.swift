import Cocoa

// MARK: - Relative Corner Anchor Persistence

struct PillAnchor {
    var offsetX: CGFloat = 16
    var offsetY: CGFloat = 16
    var anchoredRight: Bool = true
    var anchoredTop: Bool = true

    private static let kOffsetX = "pillOffsetX"
    private static let kOffsetY = "pillOffsetY"
    private static let kAnchoredRight = "pillAnchoredRight"
    private static let kAnchoredTop = "pillAnchoredTop"
    private static let kLegacyPosX = "pillOriginX"
    private static let kLegacyPosY = "pillOriginY"
    private static let kLegacyPosAnchorX = "pillAnchorX"

    func origin(for size: NSSize, on screen: NSScreen?) -> NSPoint {
        let scr = (screen ?? NSScreen.main ?? NSScreen.screens.first)?.visibleFrame
            ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let rawX = anchoredRight ? (scr.maxX - offsetX - size.width) : (scr.minX + offsetX)
        let rawY = anchoredTop ? (scr.maxY - offsetY - size.height) : (scr.minY + offsetY)
        return DisplayLocator.clampOrigin(NSPoint(x: rawX, y: rawY), size: size, on: screen)
    }

    mutating func update(from frame: NSRect, on screen: NSScreen? = nil) {
        let scr = (screen ?? DisplayLocator.screen(forFrame: frame))?.visibleFrame
            ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        anchoredRight = (frame.midX >= scr.midX)
        anchoredTop = (frame.midY >= scr.midY)
        offsetX = max(8, anchoredRight ? (scr.maxX - frame.maxX) : (frame.minX - scr.minX))
        offsetY = max(8, anchoredTop ? (scr.maxY - frame.maxY) : (frame.minY - scr.minY))
    }

    func save() {
        let d = UserDefaults.standard
        d.set(Double(offsetX), forKey: Self.kOffsetX)
        d.set(Double(offsetY), forKey: Self.kOffsetY)
        d.set(anchoredRight, forKey: Self.kAnchoredRight)
        d.set(anchoredTop, forKey: Self.kAnchoredTop)
    }

    static func clearSaved() {
        let d = UserDefaults.standard
        d.removeObject(forKey: kOffsetX)
        d.removeObject(forKey: kOffsetY)
        d.removeObject(forKey: kAnchoredRight)
        d.removeObject(forKey: kAnchoredTop)
        d.removeObject(forKey: kLegacyPosX)
        d.removeObject(forKey: kLegacyPosY)
        d.removeObject(forKey: kLegacyPosAnchorX)
    }

    static func load(for size: NSSize) -> (anchor: PillAnchor, legacyScreen: NSScreen?) {
        let d = UserDefaults.standard
        if d.object(forKey: kOffsetX) != nil && d.object(forKey: kOffsetY) != nil {
            let anchor = PillAnchor(
                offsetX: max(8, CGFloat(d.double(forKey: kOffsetX))),
                offsetY: max(8, CGFloat(d.double(forKey: kOffsetY))),
                anchoredRight: d.object(forKey: kAnchoredRight) == nil ? true : d.bool(forKey: kAnchoredRight),
                anchoredTop: d.object(forKey: kAnchoredTop) == nil ? true : d.bool(forKey: kAnchoredTop)
            )
            return (anchor, nil)
        }
        // One-time migration from legacy global-coordinate keys
        if (d.object(forKey: kLegacyPosAnchorX) != nil || d.object(forKey: kLegacyPosX) != nil),
           d.object(forKey: kLegacyPosY) != nil {
            let y = d.double(forKey: kLegacyPosY)
            let x: Double
            if d.object(forKey: kLegacyPosAnchorX) != nil {
                let right = d.bool(forKey: kAnchoredRight)
                let anchorX = d.double(forKey: kLegacyPosAnchorX)
                x = right ? (anchorX - Double(size.width)) : anchorX
            } else {
                x = d.double(forKey: kLegacyPosX)
            }
            let raw = NSPoint(x: x, y: y)
            if let legacyScreen = DisplayLocator.intersectingScreen(for: NSRect(origin: raw, size: size)) {
                let clamped = DisplayLocator.clampOrigin(raw, size: size, on: legacyScreen)
                var anchor = PillAnchor()
                anchor.update(from: NSRect(origin: clamped, size: size), on: legacyScreen)
                anchor.save()
                return (anchor, legacyScreen)
            }
        }
        return (PillAnchor(), nil)
    }
}

// MARK: - Multi-Monitor & Active Window Locator

enum DisplayLocator {
    static func displayID(of screen: NSScreen?) -> CGDirectDisplayID? {
        guard let num = screen?.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else { return nil }
        return CGDirectDisplayID(num.uint32Value)
    }

    static func screen(forDisplayID id: CGDirectDisplayID?) -> NSScreen? {
        guard let id = id else { return nil }
        return NSScreen.screens.first(where: { displayID(of: $0) == id })
    }

    static func screen(forPoint point: NSPoint) -> NSScreen? {
        NSScreen.screens.first(where: { $0.frame.contains(point) })
    }

    static func intersectingScreen(for frame: NSRect) -> NSScreen? {
        var best: NSScreen? = nil
        var bestArea: CGFloat = 0
        for s in NSScreen.screens {
            let inter = s.frame.intersection(frame)
            if !inter.isNull {
                let area = inter.width * inter.height
                if area > bestArea { bestArea = area; best = s }
            }
        }
        return best
    }

    static func screen(forFrame frame: NSRect) -> NSScreen? {
        intersectingScreen(for: frame) ?? NSScreen.main ?? NSScreen.screens.first
    }

    static func clampOrigin(_ origin: NSPoint, size: NSSize, on screen: NSScreen? = nil) -> NSPoint {
        let scr = (screen ?? self.screen(forFrame: NSRect(origin: origin, size: size)))?.visibleFrame
            ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let x = max(scr.minX + 8, min(scr.maxX - size.width - 8, origin.x))
        let y = max(scr.minY + 8, min(scr.maxY - size.height - 8, origin.y))
        return NSPoint(x: x, y: y)
    }

    static func isAgyApp(_ app: NSRunningApplication?) -> Bool {
        guard let bid = app?.bundleIdentifier else { return false }
        return bid == "com.google.antigravity" || bid.hasPrefix("com.google.antigravity.")
    }

    static func isOwnApp(_ app: NSRunningApplication?) -> Bool {
        guard let bid = app?.bundleIdentifier else { return false }
        return bid == Bundle.main.bundleIdentifier
    }

    static func isAgyFront() -> Bool {
        let front = NSWorkspace.shared.frontmostApplication
        return isAgyApp(front) || isOwnApp(front)
    }

    static func frontmostWindowScreen(forPIDs pids: Set<pid_t>) -> NSScreen? {
        guard !pids.isEmpty,
              let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]],
              let primaryScreen = NSScreen.screens.first(where: { abs($0.frame.origin.x) < 0.5 && abs($0.frame.origin.y) < 0.5 }) ?? NSScreen.screens.first else {
            return nil
        }
        let primaryH = primaryScreen.frame.height
        for info in list {
            guard let pidNum = info[kCGWindowOwnerPID as String] as? NSNumber,
                  pids.contains(pid_t(pidNum.int32Value)),
                  let layer = info[kCGWindowLayer as String] as? Int, layer == 0,
                  let alpha = info[kCGWindowAlpha as String] as? Double, alpha > 0.01,
                  let boundsDict = info[kCGWindowBounds as String] as? NSDictionary else { continue }
            var cgRect = CGRect.zero
            guard CGRectMakeWithDictionaryRepresentation(boundsDict as CFDictionary, &cgRect),
                  cgRect.width > 1, cgRect.height > 1 else { continue }
            let appKitRect = NSRect(
                x: cgRect.origin.x,
                y: primaryH - cgRect.maxY,
                width: cgRect.width,
                height: cgRect.height
            )
            if let screen = intersectingScreen(for: appKitRect) {
                return screen
            }
        }
        return nil
    }

    static func agyWindowScreen() -> NSScreen? {
        if let front = NSWorkspace.shared.frontmostApplication, isAgyApp(front),
           let s = frontmostWindowScreen(forPIDs: [front.processIdentifier]) {
            return s
        }
        let pids = Set(NSWorkspace.shared.runningApplications.filter { isAgyApp($0) }.map(\.processIdentifier))
        return frontmostWindowScreen(forPIDs: pids)
    }

    static func activeTargetScreen(onlyInAgy: Bool) -> NSScreen? {
        let front = NSWorkspace.shared.frontmostApplication
        if onlyInAgy {
            guard isAgyFront() else { return nil }
            return agyWindowScreen()
        }
        if let front = front, !isOwnApp(front) {
            if isAgyApp(front) { return agyWindowScreen() }
            return frontmostWindowScreen(forPIDs: [front.processIdentifier])
        }
        return agyWindowScreen()
    }
}
