import Foundation

enum HealthLevel: String {
    case green, yellow, red
}

struct SessionSnapshot: Identifiable {
    let id: String
    let title: String
    let latestCtx: Int
    let peakCtx: Int
    let pct: Int
    let isEstimated: Bool
    let compactionCount: Int
    let latestBaseline: Int?
    let baselinePoisoned: Bool
    let oversizedCount: Int
    let lastViewedAt: TimeInterval
    let health: HealthLevel
    let badgeText: String
    let advice: String
}

final class TranscriptAnalyzer {
    static let ceiling = 512_000
    static let tier2 = 220_000
    static let tier3 = 350_000
    static let poisonBaseline = 48_000
    static let oversizedBytes = 24_000

    private struct Ann { let title: String; let archived: Bool; let viewAt: TimeInterval; let mtime: TimeInterval }
    private struct Parsed {
        let preview: String; let latestCtx: Int; let peakCtx: Int; let pct: Int
        let isEstimated: Bool; let cpCount: Int; let baseline: Int?; let poisoned: Bool
        let oversizedCount: Int; let userTurns: Int; let health: HealthLevel; let badgeText: String; let advice: String
    }

    private var tCache: [String: (TimeInterval, UInt64, Parsed)] = [:]
    private var aCache: [String: (TimeInterval, UInt64, Ann)] = [:]
    private let lock = NSLock()

    private static let uuidRe = try! NSRegularExpression(pattern: "^[0-9a-fA-F-]{8,64}$")
    private static let truncRe = try! NSRegularExpression(pattern: "<truncated (\\d+) bytes>")
    private static let metaRe = try! NSRegularExpression(pattern: "\\n?<ADDITIONAL_METADATA>[\\s\\S]*?</ADDITIONAL_METADATA>")
    private static let reqRe = try! NSRegularExpression(pattern: "<USER_REQUEST>\\s*([\\s\\S]*?)\\s*</USER_REQUEST>")
    private static let titleRe = try! NSRegularExpression(pattern: "(?:^|\\s)title:\\s*\"((?:[^\"\\\\]|\\\\.)*)\"")
    private static let archRe = try! NSRegularExpression(pattern: "(?:^|\\s)archived:\\s*true(?:\\s|$)")
    private static let viewRe = try! NSRegularExpression(pattern: "last_user_view_time:\\s*\\{\\s*seconds:\\s*(\\d+)(?:\\s+nanos:\\s*(\\d+))?\\s*\\}")

    static func fmtK(_ n: Int) -> String {
        guard n >= 1000 else { return "\(n)" }
        let v = Double(n) / 1000.0
        return v >= 100 ? "\(Int(v.rounded()))k" : String(format: "%.1fk", v)
    }

    private func appDataDirs() -> [URL] {
        let fm = FileManager.default, home = fm.homeDirectoryForCurrentUser
        return ["antigravity", "antigravity-ide", "antigravity-cli"].compactMap { name in
            let url = home.appendingPathComponent(".gemini/\(name)", isDirectory: true)
            var isDir: ObjCBool = false
            return fm.fileExists(atPath: url.appendingPathComponent("brain").path, isDirectory: &isDir) && isDir.boolValue ? url : nil
        }
    }

    private static func unescapePb(_ raw: String) -> String {
        var out: [UInt8] = []; let b = Array(raw.utf8); var i = 0
        while i < b.count {
            if b[i] == 92 && i + 1 < b.count {
                let n = b[i + 1]
                if n >= 48 && n <= 55 && i + 3 < b.count && b[i + 2] >= 48 && b[i + 2] <= 55 && b[i + 3] >= 48 && b[i + 3] <= 55 {
                    out.append(UInt8((Int(n - 48) * 64 + Int(b[i + 2] - 48) * 8 + Int(b[i + 3] - 48)) & 0xFF))
                    i += 4; continue
                }
                out.append(n == 110 ? 10 : n == 114 ? 13 : n == 116 ? 9 : n)
                i += 2
            } else { out.append(b[i]); i += 1 }
        }
        return String(decoding: out, as: UTF8.self)
    }

    private func readAnn(appData: URL, id: String) -> Ann? {
        let url = appData.appendingPathComponent("annotations/\(id).pbtxt")
        guard let a = try? FileManager.default.attributesOfItem(atPath: url.path),
              let md = a[.modificationDate] as? Date, let sz = a[.size] as? NSNumber else { return nil }
        let mt = md.timeIntervalSince1970, usz = sz.uint64Value
        lock.lock()
        if let hit = aCache[url.path], hit.0 == mt && hit.1 == usz { lock.unlock(); return hit.2 }
        lock.unlock()

        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        let ns = text as NSString, full = NSRange(location: 0, length: ns.length)
        var title = ""
        if let m = Self.titleRe.firstMatch(in: text, range: full), m.numberOfRanges >= 2 {
            title = Self.unescapePb(ns.substring(with: m.range(at: 1))).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        let archived = Self.archRe.firstMatch(in: text, range: full) != nil
        var viewAt: TimeInterval = 0
        if let m = Self.viewRe.firstMatch(in: text, range: full), m.numberOfRanges >= 2 {
            let s = Double(ns.substring(with: m.range(at: 1))) ?? 0
            let n = (m.numberOfRanges >= 3 && m.range(at: 2).location != NSNotFound)
                ? (Double(ns.substring(with: m.range(at: 2))) ?? 0) / 1e9 : 0
            viewAt = s + n
        }
        let ann = Ann(title: title, archived: archived, viewAt: viewAt, mtime: mt)
        lock.lock()
        if aCache.count > 256 { aCache.removeAll(keepingCapacity: true) }
        aCache[url.path] = (mt, usz, ann)
        lock.unlock()
        return ann
    }

    func fetchRecentSessions(limit: Int = 6) -> [SessionSnapshot] {
        let fm = FileManager.default
        var cands: [(id: String, url: URL, mt: TimeInterval, sz: UInt64, ann: Ann?)] = []
        for dir in appDataDirs() {
            let brain = dir.appendingPathComponent("brain", isDirectory: true)
            for name in (try? fm.contentsOfDirectory(atPath: brain.path)) ?? [] {
                guard Self.uuidRe.firstMatch(in: name, range: NSRange(location: 0, length: (name as NSString).length)) != nil else { continue }
                let tURL = brain.appendingPathComponent("\(name)/.system_generated/logs/transcript.jsonl")
                guard let a = try? fm.attributesOfItem(atPath: tURL.path),
                      let md = a[.modificationDate] as? Date, let sz = a[.size] as? NSNumber else { continue }
                let ann = readAnn(appData: dir, id: name)
                if ann?.archived == true { continue }
                cands.append((name, tURL, md.timeIntervalSince1970, sz.uint64Value, ann))
            }
        }
        cands.sort { a, b in
            let sa = (a.ann?.viewAt ?? 0) > 0 ? a.ann!.viewAt : a.mt
            let sb = (b.ann?.viewAt ?? 0) > 0 ? b.ann!.viewAt : b.mt
            if abs(sa - sb) > 0.05 { return sa > sb }
            return (a.ann?.mtime ?? a.mt) > (b.ann?.mtime ?? b.mt)
        }
        var out: [SessionSnapshot] = []
        for c in cands.prefix(28) where out.count < limit {
            guard let p = parseCached(url: c.url, mt: c.mt, sz: c.sz), p.userTurns > 0 else { continue }
            let title = (c.ann?.title.isEmpty == false) ? c.ann!.title : (p.preview.isEmpty ? String(c.id.prefix(8)) : p.preview)
            out.append(SessionSnapshot(
                id: c.id, title: title, latestCtx: p.latestCtx, peakCtx: p.peakCtx, pct: p.pct,
                isEstimated: p.isEstimated, compactionCount: p.cpCount, latestBaseline: p.baseline,
                baselinePoisoned: p.poisoned, oversizedCount: p.oversizedCount,
                lastViewedAt: c.ann?.viewAt ?? 0, health: p.health, badgeText: p.badgeText, advice: p.advice
            ))
        }
        return out
    }

    func analyzeById(_ id: String) -> SessionSnapshot? {
        for dir in appDataDirs() {
            let tURL = dir.appendingPathComponent("brain/\(id)/.system_generated/logs/transcript.jsonl")
            if let a = try? FileManager.default.attributesOfItem(atPath: tURL.path),
               let md = a[.modificationDate] as? Date, let sz = a[.size] as? NSNumber,
               let p = parseCached(url: tURL, mt: md.timeIntervalSince1970, sz: sz.uint64Value) {
                let ann = readAnn(appData: dir, id: id)
                let title = (ann?.title.isEmpty == false) ? ann!.title : (p.preview.isEmpty ? String(id.prefix(8)) : p.preview)
                return SessionSnapshot(
                    id: id, title: title, latestCtx: p.latestCtx, peakCtx: p.peakCtx, pct: p.pct,
                    isEstimated: p.isEstimated, compactionCount: p.cpCount, latestBaseline: p.baseline,
                    baselinePoisoned: p.poisoned, oversizedCount: p.oversizedCount,
                    lastViewedAt: ann?.viewAt ?? 0, health: p.health, badgeText: p.badgeText, advice: p.advice
                )
            }
        }
        return nil
    }

    private func parseCached(url: URL, mt: TimeInterval, sz: UInt64) -> Parsed? {
        lock.lock()
        if let hit = tCache[url.path], hit.0 == mt && hit.1 == sz { lock.unlock(); return hit.2 }
        lock.unlock()
        guard let parsed = parse(url: url) else { return nil }
        lock.lock()
        if tCache.count > 64 { tCache.removeAll(keepingCapacity: true) }
        tCache[url.path] = (mt, sz, parsed)
        lock.unlock()
        return parsed
    }

    private func parse(url: URL) -> Parsed? {
        guard let data = try? Data(contentsOf: url),
              let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else { return nil }

        enum Kind { case user(Int, String), cp(Int, Int), plan(Int), other }
        var active: [Int: Kind] = [:]; var fb = 0

        text.enumerateLines { line, _ in
            guard line.first == "{",
                  let d = line.data(using: .utf8),
                  let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { return }
            let idx = (o["step_index"] as? Int) ?? { defer { fb += 1 }; return 10_000_000 + fb }()
            if active[idx] != nil { for k in active.keys where k >= idx { active.removeValue(forKey: k) } }

            switch o["type"] as? String {
            case "USER_INPUT":
                let c = o["content"] as? String ?? "", tf = o["truncated_fields"] as? [String] ?? []
                let ns = c as NSString, full = NSRange(location: 0, length: ns.length)
                let bytes: Int
                if tf.contains("content") {
                    let tb = Self.truncRe.matches(in: c, range: full).reduce(0) { $0 + (Int(ns.substring(with: $1.range(at: 1))) ?? 0) }
                    let cl = Self.metaRe.stringByReplacingMatches(in: c, range: full, withTemplate: "")
                    let cl2 = Self.truncRe.stringByReplacingMatches(in: cl, range: NSRange(location: 0, length: (cl as NSString).length), withTemplate: "")
                    bytes = cl2.utf8.count + tb
                } else if let m = Self.reqRe.firstMatch(in: c, range: full), m.numberOfRanges >= 2 {
                    bytes = ns.substring(with: m.range(at: 1)).utf8.count
                } else {
                    bytes = Self.metaRe.stringByReplacingMatches(in: c, range: full, withTemplate: "").utf8.count
                }
                let rawPrev = (Self.reqRe.firstMatch(in: c, range: full).map { ns.substring(with: $0.range(at: 1)) })
                    ?? Self.metaRe.stringByReplacingMatches(in: c, range: full, withTemplate: "")
                let prev = rawPrev.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression).trimmingCharacters(in: .whitespacesAndNewlines)
                active[idx] = .user(bytes, prev.count > 40 ? String(prev.prefix(40)) + "…" : prev)
            case "CHECKPOINT":
                let st = o["status"] as? String ?? "DONE"
                if st == "ERROR" || st == "CANCELED" {
                    active[idx] = .other
                } else {
                    let cpIn = (o["input_tokens"] as? Int ?? 0) + (o["cache_read_tokens"] as? Int ?? 0)
                    let c = o["content"] as? String ?? ""
                    let ns = c as NSString
                    let tb = Self.truncRe.matches(in: c, range: NSRange(location: 0, length: ns.length))
                        .reduce(0) { $0 + (Int(ns.substring(with: $1.range(at: 1))) ?? 0) }
                    // Empirically matches post-compaction PLANNER_RESPONSE within ~3-6%: ~20k system prompt + checkpoint bytes / 2.8
                    let estPostCtx = 20_000 + Int(Double(c.utf8.count + tb) / 2.8)
                    active[idx] = .cp(cpIn, estPostCtx)
                }
            case "PLANNER_RESPONSE":
                active[idx] = .plan((o["input_tokens"] as? Int ?? 0) + (o["cache_read_tokens"] as? Int ?? 0))
            default:
                active[idx] = .other
            }
        }

        var turns = 0, preview = "", latest = 0, peak = 0, cpCount = 0, oversized = 0
        var lastBase: Int? = nil, waitingCp = false, lastCpEst = 0
        for k in active.keys.sorted() {
            switch active[k]! {
            case .user(let b, let p):
                turns += 1
                if preview.isEmpty && !p.isEmpty { preview = p }
                if b >= Self.oversizedBytes { oversized += 1 }
            case .cp(let cpCtx, let estPost):
                if waitingCp && cpCtx > 0 { lastBase = cpCtx }
                cpCount += 1; latest = 0; lastBase = nil; waitingCp = true; lastCpEst = estPost
            case .plan(let ctx) where ctx > 0:
                latest = ctx; if ctx > peak { peak = ctx }
                if waitingCp { lastBase = ctx; waitingCp = false }
            default: break
            }
        }

        let isEstimated = waitingCp && latest == 0 && lastCpEst > 0
        let displayCtx = isEstimated ? lastCpEst : latest
        let effectiveBase = lastBase ?? (isEstimated ? lastCpEst : nil)
        let poisoned = (effectiveBase ?? 0) >= Self.poisonBaseline
        let pct = min(100, Int((Double(displayCtx) * 100.0 / Double(Self.ceiling)).rounded()))

        let health: HealthLevel, badgeText: String, advice: String
        if cpCount >= 3 || poisoned || displayCtx >= Self.tier3 {
            health = .red
            if poisoned {
                badgeText = "底噪偏高"
                advice = "压缩底噪达 \(Self.fmtK(effectiveBase ?? 0))（>=48k），建议整理交接开新会话。"
            } else if cpCount >= 3 {
                badgeText = "多次压缩"
                advice = "已压缩 \(cpCount) 次，多轮摘要易失真，建议切新会话。"
            } else {
                badgeText = "建议换会话"
                advice = "接近 512k 自动压缩线，建议收尾后说「整理交接」开新会话。"
            }
        } else if cpCount == 2 || displayCtx >= Self.tier2 || oversized > 0 {
            health = .yellow
            if displayCtx >= Self.tier2 {
                badgeText = "偏重"
                advice = "已过 220k 提醒线，建议本子任务收尾后 /compact 或切新会话。"
            } else if cpCount == 2 {
                badgeText = "已压 2 次"
                advice = "已完成 2 次压缩，建议本阶段收尾后切新会话。"
            } else {
                badgeText = "含大文本"
                advice = "检测到超长历史消息（>=24 KB），查完建议开新会话。"
            }
        } else {
            health = .green; badgeText = "健康"; advice = ""
        }
        return Parsed(
            preview: preview, latestCtx: displayCtx, peakCtx: peak, pct: pct, isEstimated: isEstimated,
            cpCount: cpCount, baseline: effectiveBase, poisoned: poisoned, oversizedCount: oversized,
            userTurns: turns, health: health, badgeText: badgeText, advice: advice
        )
    }
}
