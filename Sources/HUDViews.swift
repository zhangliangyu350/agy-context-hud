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

enum Theme {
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
