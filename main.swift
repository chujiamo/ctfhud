import AppKit
import SwiftUI
import UserNotifications

private let windowPreferencesKey = "org.ctfhud.local.windowPreferences.v4"
private let previousWindowPreferencesKey = "org.ctfhud.local.windowPreferences.v3"
private let languagePreferencesKey = "org.ctfhud.local.languagePreference.v1"
private let legacyWindowPreferencesKey = "org.ctfhud.local.windowPreferences.v2"

struct WindowOrigin: Codable {
    var x: Double
    var y: Double
}

private struct WindowPreferences: Codable {
    // Optional keys preserve decoding of the existing v4 UserDefaults blob.
    var layoutMode: HUDLayoutMode? = nil
    var topBarOrigin: WindowOrigin? = nil
    var topBarWidthFraction: Double? = nil
    var themeMode: HUDThemeMode? = nil
    var clickThrough = false
    var positionLocked = false
    var cleanMode = false
    var backgroundOpacity = 0.94
    var textOpacity = 1.0
    var origin: WindowOrigin? = nil
    var visibility = HUDVisibility()
}

// v1.3 saved these window fields without per-item visibility controls.
private struct PreviousWindowPreferences: Codable {
    var clickThrough = false
    var positionLocked = false
    var cleanMode = false
    var backgroundOpacity = 0.97
    var textOpacity = 1.0
    var origin: WindowOrigin? = nil
}

// One-time migration for settings saved by v1.2. The old slider dimmed
// the entire panel; apply it to both channels to preserve its appearance.
private struct LegacyWindowPreferences: Codable {
    var clickThrough = false
    var positionLocked = false
    var opacity = 1.0
    var origin: WindowOrigin? = nil
}

enum ControlCenterTab: String, CaseIterable, Identifiable {
    case telemetry
    case timeline
    case scoreboard
    case appearance

    var id: String { rawValue }

    var titleKey: String {
        switch self {
        case .telemetry: return "赛况与图表"
        case .timeline: return "赛事与时间轴"
        case .scoreboard: return "榜单与提交"
        case .appearance: return "外观与图层"
        }
    }

    var iconName: String {
        switch self {
        case .telemetry: return "chart.xyaxis.line"
        case .timeline: return "clock.arrow.2.circlepath"
        case .scoreboard: return "list.bullet.rectangle.portrait"
        case .appearance: return "sparkles.rectangle.stack"
        }
    }
}

final class HUDStore: ObservableObject {
    @Published var config: AppConfig { didSet { save() } }
    @Published var now = Date()
    @Published var snapshot = ScoreSnapshot(rank: nil, categoryRank: nil, score: nil, submissions: [], status: "排行榜未接入")
    @Published var themeMode: HUDThemeMode = .midnightSakura {
        didSet { saveWindowPreferences(); onWindowStateChanged?() }
    }
    @Published var clickThrough = false {
        didSet { saveWindowPreferences(); onWindowStateChanged?() }
    }
    @Published var positionLocked = false {
        didSet { saveWindowPreferences(); onWindowStateChanged?() }
    }
    @Published var cleanMode = false {
        didSet { saveWindowPreferences(); onWindowStateChanged?() }
    }
    @Published var backgroundOpacity = 0.94 {
        didSet { saveWindowPreferences(); onWindowStateChanged?() }
    }
    @Published var textOpacity = 1.0 {
        didSet { saveWindowPreferences(); onWindowStateChanged?() }
    }
    @Published var visibility = HUDVisibility() {
        didSet { saveWindowPreferences(); onWindowStateChanged?() }
    }
    @Published var layoutMode: HUDLayoutMode = .floating {
        didSet { saveWindowPreferences(); onWindowStateChanged?() }
    }
    @Published var topBarWidthFraction = 0.92 {
        didSet {
            let clamped = HUDBarSizing.clampedFraction(topBarWidthFraction)
            if clamped != topBarWidthFraction { topBarWidthFraction = clamped; return }
            saveWindowPreferences(); onWindowStateChanged?()
        }
    }
    // Calculated for the current NSScreen; not persisted as a device-specific width.
    @Published var renderedBarWidth: CGFloat = 1200
    @Published var topBarOrigin: WindowOrigin? = nil {
        didSet { saveWindowPreferences() }
    }
    @Published var isAdjustingPosition = false {
        didSet { onWindowStateChanged?() }
    }
    @Published var windowOrigin: WindowOrigin? = nil {
        didSet { saveWindowPreferences() }
    }
    @Published var isVisible = true
    @Published var languageChoice = "system" {
        didSet {
            UserDefaults.standard.set(HUDLanguage.canonical(languageChoice), forKey: languagePreferencesKey)
            onLanguageChanged?()
        }
    }

    // Signature motion & real-time telemetry state
    @Published var solveCelebrationToken: Int = 0
    @Published var overtakeCelebrationToken: Int = 0
    @Published var scoreHistory: [ScoreHistoryPoint] = []
    var qaStaticSolveSweepProgress: CGFloat? = nil
    var qaForceOvertakeGlow: Bool = false

    var onLanguageChanged: (() -> Void)?
    var onWindowStateChanged: (() -> Void)?
    var onResetWindowPosition: (() -> Void)?

    var effectiveClickThrough: Bool { clickThrough && !isAdjustingPosition }
    var effectivePositionLocked: Bool { positionLocked && !isAdjustingPosition }

    // Never show stale data in clean mode: only a successful sync qualifies.
    var hasLiveScoreboard: Bool {
        FeedProtocol.canonical(active.feedMode) != FeedProtocol.off && snapshot.status == "已同步" &&
        lastSuccessfulUpdate != nil && lastSyncedFeedSignature == feedSignature(active)
    }

    var ambientState: CompetitionAmbientState {
        ClockCore.ambientState(profile: active, now: now)
    }

    var phaseProgress: Double? {
        ClockCore.currentPhaseProgress(profile: active, now: now)
    }

    @Published var scoreChanges: ScoreChanges? = nil
    @Published var lastComparedUpdate: Date? = nil
    private var lastValidSnapshot: ScoreSnapshot?
    private var lastSyncedFeedSignature: String?

    private func feedSignature(_ p: ContestProfile) -> String {
        [p.id.uuidString, p.teamName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
         p.category.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
         FeedProtocol.canonical(p.feedMode), p.feedURL.trimmingCharacters(in: .whitespacesAndNewlines)].joined(separator: "|")
    }

    var cleanLog: [SubmissionEntry] {
        let remote = hasLiveScoreboard ? snapshot.submissions : []
        return (active.manualSubmissions + remote).sorted { $0.time > $1.time }
    }

    func startPositionAdjustment() {
        isAdjustingPosition = true
    }

    func finishPositionAdjustment() {
        isAdjustingPosition = false
    }

    func previewSignatureMotion() {
        solveCelebrationToken += 1
        overtakeCelebrationToken += 1
    }

    func resolvedPalette(systemScheme: ColorScheme, highContrast: Bool) -> SakuraPalette {
        SakuraPalette.resolve(mode: themeMode, systemScheme: systemScheme, highContrast: highContrast)
    }

    private func saveWindowPreferences() {
        let preferences = WindowPreferences(layoutMode: layoutMode,
                                            topBarOrigin: topBarOrigin,
                                            topBarWidthFraction: topBarWidthFraction,
                                            themeMode: themeMode,
                                            clickThrough: clickThrough,
                                            positionLocked: positionLocked,
                                            cleanMode: cleanMode,
                                            backgroundOpacity: backgroundOpacity,
                                            textOpacity: textOpacity,
                                            origin: windowOrigin,
                                            visibility: visibility)
        if let data = try? JSONEncoder().encode(preferences) {
            UserDefaults.standard.set(data, forKey: windowPreferencesKey)
        }
    }

    @Published var lastSuccessfulUpdate: Date?
    private var previousTick: Date?
    private var fired: Set<String> = []
    private var fetching = false
    private var requestedProfile: UUID?
    private var lastFetch: Date = .distantPast

    static let configURL: URL = {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return support.appendingPathComponent("CTFHUD", isDirectory: true).appendingPathComponent("config.json")
    }()

    init() {
        languageChoice = HUDLanguage.canonical(UserDefaults.standard.string(forKey: languagePreferencesKey) ?? "system")
        if let bytes = try? Data(contentsOf: Self.configURL),
           let saved = try? JSONDecoder().decode(AppConfig.self, from: bytes),
           !saved.profiles.isEmpty {
            config = saved
        } else {
            config = ClockCore.initialConfig()
        }
        // Migrate v1.5 identifiers (hkcert / ctfd / json) without changing
        // local team names, milestones, submissions or custom endpoint URLs.
        for index in config.profiles.indices {
            config.profiles[index].feedMode = FeedProtocol.canonical(config.profiles[index].feedMode)
        }
        if !config.profiles.contains(where: { $0.id == config.activeID }) {
            config.activeID = config.profiles[0].id
        }
        if let data = UserDefaults.standard.data(forKey: windowPreferencesKey),
           let preferences = try? JSONDecoder().decode(WindowPreferences.self, from: data) {
            layoutMode = preferences.layoutMode ?? .floating
            topBarOrigin = preferences.topBarOrigin
            topBarWidthFraction = HUDBarSizing.clampedFraction(preferences.topBarWidthFraction ?? 0.92)
            themeMode = preferences.themeMode ?? .midnightSakura
            clickThrough = preferences.clickThrough
            positionLocked = preferences.positionLocked
            cleanMode = preferences.cleanMode
            backgroundOpacity = min(1.0, max(0.0, preferences.backgroundOpacity))
            textOpacity = min(1.0, max(0.10, preferences.textOpacity))
            windowOrigin = preferences.origin
            visibility = preferences.visibility
        } else if let data = UserDefaults.standard.data(forKey: previousWindowPreferencesKey),
                  let previous = try? JSONDecoder().decode(PreviousWindowPreferences.self, from: data) {
            clickThrough = previous.clickThrough
            positionLocked = previous.positionLocked
            cleanMode = previous.cleanMode
            backgroundOpacity = min(1.0, max(0, previous.backgroundOpacity))
            textOpacity = min(1.0, max(0.10, previous.textOpacity))
            windowOrigin = previous.origin
            saveWindowPreferences()
        } else if let data = UserDefaults.standard.data(forKey: legacyWindowPreferencesKey),
                  let legacy = try? JSONDecoder().decode(LegacyWindowPreferences.self, from: data) {
            clickThrough = legacy.clickThrough
            positionLocked = legacy.positionLocked
            backgroundOpacity = min(1.0, max(0, legacy.opacity * 0.97))
            textOpacity = min(1.0, max(0.10, legacy.opacity))
            windowOrigin = legacy.origin
            saveWindowPreferences()
        }
    }

    var active: ContestProfile {
        get { config.profiles.first(where: { $0.id == config.activeID }) ?? config.profiles[0] }
        set {
            if let index = config.profiles.firstIndex(where: { $0.id == config.activeID }) {
                config.profiles[index] = newValue
            }
        }
    }

    func edit(_ change: (inout ContestProfile) -> Void) {
        let before = feedSignature(active)
        var p = active
        change(&p)
        active = p
        if feedSignature(p) != before {
            // A different team, category or endpoint must never inherit scores
            // or deltas from the previous scoreboard source.
            snapshot = ScoreSnapshot(rank: nil, categoryRank: nil, score: nil,
                                     submissions: [], status: "排行榜配置已更改，请刷新")
            lastValidSnapshot = nil
            lastSyncedFeedSignature = nil
            scoreChanges = nil
            lastComparedUpdate = nil
            lastSuccessfulUpdate = nil
            scoreHistory = []
            lastFetch = .distantPast
        }
    }

    func save() {
        do {
            try FileManager.default.createDirectory(at: Self.configURL.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(config)
            try data.write(to: Self.configURL, options: .atomic)
        } catch { NSLog("CTFHUD: could not save preferences: %@", error.localizedDescription) }
    }

    func addProfile() {
        var p = ClockCore.newProfile()
        p.name = L10n.tr("新比赛（请设置）", choice: languageChoice)
        for i in p.milestones.indices {
            p.milestones[i].title = L10n.tr(p.milestones[i].title, choice: languageChoice)
        }
        config.profiles.append(p)
        switchProfile(to: p.id)
    }

    func deleteProfile() {
        guard config.profiles.count > 1 else { return }
        config.profiles.removeAll(where: { $0.id == config.activeID })
        switchProfile(to: config.profiles[0].id)
    }

    func switchProfile(to id: UUID) {
        guard config.profiles.contains(where: { $0.id == id }) else { return }
        config.activeID = id
        snapshot = ScoreSnapshot(rank: nil, categoryRank: nil, score: nil, submissions: [], status: "排行榜未接入")
        lastSuccessfulUpdate = nil
        lastValidSnapshot = nil
        lastSyncedFeedSignature = nil
        scoreChanges = nil
        lastComparedUpdate = nil
        scoreHistory = []
        lastFetch = .distantPast
        previousTick = Date()
        fetchScores(force: true)
    }

    func addMilestone() {
        edit { p in
            let soon = p.milestones.filter { $0.date > Date() }.map(\.date).sorted().first
                ?? Date().addingTimeInterval(3600)
            p.milestones.append(Milestone(title: L10n.tr("新阶段", choice: languageChoice), date: soon, kind: "phase"))
        }
    }

    func updateMilestone(_ milestone: Milestone) {
        edit { p in
            if let index = p.milestones.firstIndex(where: { $0.id == milestone.id }) {
                p.milestones[index] = milestone
            }
        }
    }

    func removeMilestone(id: UUID) {
        edit { p in
            if let milestone = p.milestones.first(where: { $0.id == id }), milestone.kind == "phase" {
                p.milestones.removeAll(where: { $0.id == id })
            }
        }
    }

    var upcoming: Milestone? { active.milestones.filter { $0.date > now }.min(by: { $0.date < $1.date }) }
    var end: Milestone? { active.milestones.filter { $0.kind == "end" }.max(by: { $0.date < $1.date }) }
    var log: [SubmissionEntry] {
        (active.manualSubmissions + snapshot.submissions).sorted { $0.time > $1.time }
    }

    func tick() {
        let current = Date()
        let p = active
        if p.soundEnabled {
            let alerts = ClockCore.dueAlerts(profile: p, previous: previousTick, now: current, fired: fired)
            for alert in alerts {
                fired.insert(alert.key)
                soundAlert(title: alert.stage.title, minutes: alert.minutes)
            }
        }
        previousTick = current
        now = current
        if current.timeIntervalSince(lastFetch) >= 120 { fetchScores(force: false) }
    }

    func soundAlert(title: String, minutes: Int) {
        NSSound(named: NSSound.Name("Glass"))?.play()
        let count = minutes >= 60 ? String(minutes / 60) : String(minutes)
        let unit = minutes >= 60 ? L10n.tr("小时", choice: languageChoice) : L10n.tr("分钟", choice: languageChoice)
        let notification = UNMutableNotificationContent()
        notification.title = "CTF HUD · \(L10n.tr(title, choice: languageChoice))"
        notification.body = L10n.format("距离该节点还有 {{count}} {{unit}}", choice: languageChoice,
                                        values: ["count": count, "unit": unit])
        // Audio is played directly; avoid a second notification sound.
        notification.sound = nil
        UNUserNotificationCenter.current().add(
            UNNotificationRequest(identifier: UUID().uuidString, content: notification, trigger: nil))
    }

    func recordSyncHistory(from parsed: ScoreSnapshot, at timestamp: Date) {
        var added: [ScoreHistoryPoint] = []
        let userTeam = parsed.standings.first(where: { $0.isUserTeam })
        let userDisplay = userTeam?.name ?? (active.teamName.isEmpty ? "Team" : active.teamName)
        let userKey = userTeam?.stableID ?? ClockCore.cleanName(userDisplay)
        if let score = parsed.score {
            added.append(ScoreHistoryPoint(
                timestamp: timestamp,
                seriesKey: userKey,
                teamName: userDisplay,
                score: score,
                rank: parsed.rank,
                isUserTeam: true
            ))
        }
        // Track up to 3 reference rivals (leader + immediate neighbors)
        var referenceTeams: [ScoreboardTeam] = []
        if let first = parsed.standings.first, !first.isUserTeam, first.score != nil {
            referenceTeams.append(first)
        }
        if let userIdx = parsed.standings.firstIndex(where: { $0.isUserTeam }) {
            for offset in [-1, 1] {
                let candidateIdx = userIdx + offset
                if candidateIdx >= 0 && candidateIdx < parsed.standings.count {
                    let candidate = parsed.standings[candidateIdx]
                    if !candidate.isUserTeam && candidate.score != nil &&
                       !referenceTeams.contains(where: { $0.stableID == candidate.stableID }) {
                        referenceTeams.append(candidate)
                    }
                }
            }
        }
        for rival in referenceTeams.prefix(3) {
            if let rScore = rival.score {
                added.append(ScoreHistoryPoint(
                    timestamp: timestamp,
                    seriesKey: rival.stableID,
                    teamName: rival.name,
                    score: rScore,
                    rank: rival.rank,
                    isUserTeam: false
                ))
            }
        }
        guard !added.isEmpty else { return }
        scoreHistory.append(contentsOf: added)
        if scoreHistory.count > 240 {
            scoreHistory = Array(scoreHistory.suffix(240))
        }
    }

    func fetchScores(force: Bool) {
        let p = active
        guard FeedProtocol.canonical(p.feedMode) != FeedProtocol.off else {
            snapshot.status = "排行榜未接入（可在设置中启用）"
            lastSyncedFeedSignature = nil
            scoreChanges = nil
            return
        }
        guard !fetching else { return }
        if !force && Date().timeIntervalSince(lastFetch) < 120 { return }
        lastFetch = Date()
        guard FeedProtocol.isValidEndpoint(p.feedURL),
              let url = URL(string: p.feedURL.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            snapshot.status = "请输入有效端点（远程须 HTTPS；本机可使用 HTTP）"
            return
        }
        fetching = true
        requestedProfile = p.id
        let cfg = URLSessionConfiguration.ephemeral
        cfg.httpShouldSetCookies = false
        cfg.httpCookieStorage = nil
        cfg.timeoutIntervalForRequest = 12
        let session = URLSession(configuration: cfg)
        var req = URLRequest(url: url)
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue("CTFHUD/2.0.0", forHTTPHeaderField: "User-Agent")
        session.dataTask(with: req) { [weak self] data, response, error in
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.fetching = false
                defer { session.finishTasksAndInvalidate() }
                guard self.config.activeID == p.id,
                      self.feedSignature(self.active) == self.feedSignature(p) else { return }
                if let error = error {
                    self.snapshot.status = "同步失败：\(error.localizedDescription)（原数据可能过时）"
                    return
                }
                guard let response = response as? HTTPURLResponse, (200..<300).contains(response.statusCode),
                      let data = data, data.count < 8_000_000 else {
                    self.snapshot.status = "无法读取排行榜（HTTP 状态异常或内容过大）"
                    return
                }
                do {
                    let parsed = try ClockCore.parseScoreboard(data, mode: p.feedMode,
                                                               teamName: p.teamName, category: p.category)
                    let signature = self.feedSignature(p)
                    let syncTime = Date()
                    if parsed.status == "已同步" &&
                       (parsed.rank != nil || parsed.categoryRank != nil || parsed.score != nil) {
                        if let last = self.lastValidSnapshot,
                           self.lastSyncedFeedSignature == signature,
                           let previousTime = self.lastSuccessfulUpdate {
                            let diff = ScoreChanges.between(last, parsed)
                            self.scoreChanges = diff
                            self.lastComparedUpdate = previousTime
                            // Trigger celebratory motion when real competition progress occurs
                            if (diff.overallRankImprovement ?? 0) > 0 || (diff.categoryRankImprovement ?? 0) > 0 {
                                self.overtakeCelebrationToken += 1
                            }
                            let newerSolveTime = parsed.lastSolveAt != nil && (last.lastSolveAt == nil || parsed.lastSolveAt! > last.lastSolveAt!)
                            let newerSubmission = (parsed.submissions.first?.time ?? .distantPast) > (last.submissions.first?.time ?? .distantPast)
                            if (diff.score ?? 0) > 0.005 || newerSolveTime || newerSubmission {
                                self.solveCelebrationToken += 1
                            }
                        } else {
                            self.scoreChanges = nil  // first usable sample is a baseline
                            self.lastComparedUpdate = nil
                        }
                        self.lastValidSnapshot = parsed
                        self.lastSyncedFeedSignature = signature
                        self.lastSuccessfulUpdate = syncTime
                        self.recordSyncHistory(from: parsed, at: syncTime)
                    } else {
                        self.scoreChanges = nil
                        self.lastComparedUpdate = nil
                        self.lastValidSnapshot = nil
                        self.lastSyncedFeedSignature = nil
                        self.lastSuccessfulUpdate = nil
                    }
                    self.snapshot = parsed
                } catch {
                    self.snapshot.status = "数据格式不匹配：\(error.localizedDescription)"
                }
            }
        }.resume()
    }

    func openOfficialScoreboard() {
        guard let url = URL(string: active.scoreboardURL), url.scheme == "https" else { return }
        NSWorkspace.shared.open(url)
    }

    // Allows deterministic QA visual snapshots with synthetic standings & trajectory data.
    func seedQASnapshot(snapshot: ScoreSnapshot, changes: ScoreChanges?, history: [ScoreHistoryPoint], updatedAt: Date) {
        self.lastSyncedFeedSignature = feedSignature(active)
        self.lastSuccessfulUpdate = updatedAt
        self.lastComparedUpdate = updatedAt.addingTimeInterval(-120)
        self.scoreChanges = changes
        self.scoreHistory = history
        self.snapshot = snapshot
        self.lastValidSnapshot = snapshot
    }
}

// MARK: - HUD Chronometer Value Block

private struct HUDValue: View {
    let label: String
    let value: String
    let detail: String
    let valueColor: Color
    let palette: SakuraPalette
    let textOpacity: Double
    let showLabel: Bool
    let showValue: Bool
    let showDetail: Bool
    let accentBar: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 3.5) {
            if showLabel {
                HStack(spacing: 5) {
                    if accentBar {
                        Capsule()
                            .fill(palette.roseGoldAccent.opacity(0.85 * textOpacity))
                            .frame(width: 2.2, height: 10)
                    }
                    Text(label)
                        .font(.system(size: 10.5, weight: .semibold))
                        .tracking(0.65)
                        .foregroundStyle(palette.textSecondary.opacity(textOpacity))
                        .lineLimit(1)
                }
            }
            if showValue {
                Text(value)
                    .font(.system(size: 28, weight: .semibold, design: .default))
                    .monospacedDigit()
                    .tracking(-0.5)
                    .foregroundStyle(valueColor.opacity(textOpacity))
                    .lineLimit(1)
                    .minimumScaleFactor(0.62)
            }
            if showDetail {
                Text(detail)
                    .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(palette.textTertiary.opacity(textOpacity))
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// Header-only dragging is reliable even when the rest of the HUD contains SwiftUI views.
private final class HUDNativeDragView: NSView {
    var dragEnabled = true

    override var mouseDownCanMoveWindow: Bool { false }
    override func mouseDown(with event: NSEvent) {
        guard dragEnabled else { return }
        window?.performDrag(with: event)
    }

    override func resetCursorRects() {
        super.resetCursorRects()
        if dragEnabled { addCursorRect(bounds, cursor: .openHand) }
    }
}

private struct HUDDragSurface: NSViewRepresentable {
    var enabled: Bool

    func makeNSView(context: Context) -> HUDNativeDragView {
        let view = HUDNativeDragView(frame: .zero)
        view.dragEnabled = enabled
        return view
    }

    func updateNSView(_ view: HUDNativeDragView, context: Context) {
        view.dragEnabled = enabled
        view.window?.invalidateCursorRects(for: view)
    }
}

// MARK: - HUDView (Floating Panel & 42pt Top Bar)

struct HUDView: View {
    @ObservedObject var store: HUDStore
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var palette: SakuraPalette {
        store.resolvedPalette(
            systemScheme: colorScheme,
            highContrast: colorSchemeContrast == .increased || NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
        )
    }

    private func t(_ key: String) -> String { L10n.tr(key, choice: store.languageChoice) }
    private func localizedResult(_ result: String) -> String {
        switch result.lowercased() {
        case "correct": return t("正确")
        case "incorrect": return t("错误")
        case "other": return t("其他")
        default: return t(result)
        }
    }
    private var ink: Double { store.textOpacity }
    private var bg: Double { store.backgroundOpacity }
    private var v: HUDVisibility { store.visibility }

    private var showFullHeader: Bool { v.brandIcon || v.eventName || v.liveIndicator }
    private var showStatusLine: Bool { v.clickThroughStatus || v.moveHint }
    private var showNextColumn: Bool {
        !ClockCore.isFinalPhase(profile: store.active, now: store.now) &&
        (v.nextLabel || v.nextCountdown || v.nextTime)
    }
    private var showEndColumn: Bool { v.endLabel || v.endCountdown || v.endTime }
    private var hasEnabledMetric: Bool {
        let s = store.snapshot
        return (v.overallRank && s.rank != nil) || (v.groupRank && s.categoryRank != nil) ||
               (v.currentScore && s.score != nil)
    }

    private var liveBadgeColor: Color {
        switch store.ambientState {
        case .activePhase, .finalPhase:
            return palette.statusSuccess
        case .preContest:
            return palette.statusWarning
        case .ended:
            return palette.textTertiary
        }
    }

    private var feedStatusColor: Color {
        let status = store.snapshot.status
        if status == "已同步" { return palette.statusSuccess }
        if status.hasPrefix("同步失败") || status.hasPrefix("无法读取") || status.hasPrefix("数据格式不匹配") {
            return palette.statusError
        }
        if status.contains("已更改") || status.contains("未找到") {
            return palette.statusWarning
        }
        return palette.textTertiary
    }

    var body: some View {
        Group {
            if store.layoutMode == .topBar {
                topBarBody
            } else {
                floatingBody
            }
        }
        .animation(reduceMotion ? .none : .easeInOut(duration: 0.38), value: palette.appearance)
    }

    private var floatingBody: some View {
        let p = store.active
        let cornerRadius: CGFloat = store.cleanMode ? 14 : 20
        return SakuraLiquidGlassVessel(
            palette: palette,
            cornerRadius: cornerRadius,
            bgOpacity: bg,
            showBorder: v.border,
            ambientState: store.ambientState,
            interactivePointer: !store.effectiveClickThrough,
            solveSweepToken: store.solveCelebrationToken,
            overtakeToken: store.overtakeCelebrationToken,
            staticSolveSweepProgress: store.qaStaticSolveSweepProgress,
            forceOvertakeGlow: store.qaForceOvertakeGlow
        ) {
            VStack(alignment: .leading, spacing: store.cleanMode ? 9 : 12) {
                // A move handle always appears while repositioning, even when all
                // optional components are off and the panel is normally click-through.
                if store.isAdjustingPosition {
                    adjustmentBar
                } else if !store.cleanMode {
                    if showFullHeader { fullHeader(p.name) }
                    if showStatusLine { statusLine }
                }

                countdowns(next: store.upcoming, end: store.end, zone: p.timeZoneID)

                if !store.cleanMode && v.phaseProgress, let progress = store.phaseProgress {
                    HStack(spacing: 8) {
                        SakuraPhaseFilament(progress: progress, palette: palette, inkOpacity: ink, height: 2.5)
                        Text(String(format: "%3.0f%%", progress * 100))
                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                            .monospacedDigit()
                            .foregroundStyle(palette.roseGoldInk.opacity(ink))
                    }
                }

                if store.hasLiveScoreboard && hasEnabledMetric {
                    if !store.cleanMode && v.divider {
                        SakuraHairlineDivider(palette: palette, opacity: ink)
                    }
                    metricRow(compact: store.cleanMode)
                }

                floatingFooter(profile: p)
            }
            .padding(store.cleanMode ? 12 : 16)
            .frame(width: 474)
        }
    }

    @ViewBuilder
    private func floatingFooter(profile p: ContestProfile) -> some View {
        let hasSubmission = v.latestSubmission && (store.cleanLog.first != nil || (store.hasLiveScoreboard && store.snapshot.lastSolveAt != nil))
        let hasUpdated = v.lastUpdated && store.lastSuccessfulUpdate != nil
        let hasFeedStatus = !store.cleanMode && v.feedStatus
        let hasTZ = v.timezone

        if hasSubmission || hasUpdated || hasFeedStatus || hasTZ {
            VStack(alignment: .leading, spacing: 5.5) {
                if v.latestSubmission, let submission = store.cleanLog.first {
                    submissionLine(submission)
                } else if v.latestSubmission, store.hasLiveScoreboard,
                          let lastSolve = store.snapshot.lastSolveAt {
                    HStack(spacing: 5) {
                        Image(systemName: "checkmark.seal")
                            .font(.system(size: 10, weight: .light))
                            .foregroundStyle(palette.roseGoldInk.opacity(ink))
                        Text(L10n.format("最后解题：{{time}}（API 只提供时间）", choice: store.languageChoice,
                                         values: ["time": ClockCore.format(lastSolve, "MM/dd HH:mm:ss", zone: p.timeZoneID)]))
                            .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                            .monospacedDigit()
                            .foregroundStyle(palette.textSecondary.opacity(ink))
                            .lineLimit(1)
                    }
                }

                if hasUpdated || hasFeedStatus || hasTZ {
                    HStack(spacing: 8) {
                        if hasFeedStatus {
                            HStack(spacing: 4.5) {
                                Circle()
                                    .fill(feedStatusColor.opacity(ink))
                                    .frame(width: 5, height: 5)
                                Text(L10n.status(store.snapshot.status, choice: store.languageChoice))
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(feedStatusColor.opacity(ink))
                                    .lineLimit(1)
                            }
                        }
                        if hasFeedStatus && hasUpdated {
                            Text("·")
                                .font(.system(size: 10))
                                .foregroundStyle(palette.textTertiary.opacity(ink))
                        }
                        if v.lastUpdated, let last = store.lastSuccessfulUpdate {
                            HStack(spacing: 4) {
                                Image(systemName: "arrow.clockwise")
                                    .font(.system(size: 9.5, weight: .light))
                                    .foregroundStyle(palette.textTertiary.opacity(ink))
                                Text(L10n.format("上次成功读取：{{time}}", choice: store.languageChoice,
                                                 values: ["time": ClockCore.format(last, "MM/dd HH:mm:ss", zone: p.timeZoneID)]))
                                if !store.hasLiveScoreboard {
                                    Text(t("(当前同步异常/配置已更改)"))
                                        .foregroundStyle(palette.statusWarning.opacity(ink))
                                }
                            }
                            .font(.system(size: 10, weight: .regular, design: .monospaced))
                            .monospacedDigit()
                            .foregroundStyle(palette.textSecondary.opacity(ink))
                            .lineLimit(1)
                        }
                        Spacer(minLength: 4)
                        if v.timezone {
                            Text(p.timeZoneID == "Asia/Hong_Kong" ? "HKT · UTC+8" : p.timeZoneID)
                                .font(.system(size: 10, weight: .medium, design: .monospaced))
                                .tracking(0.4)
                                .foregroundStyle(palette.textTertiary.opacity(ink))
                                .lineLimit(1)
                        }
                    }
                }
            }
        }
    }

    // The Top Bar is a genuine single-line ticker: 42 points tall on every
    // display. ViewThatFits selects a shorter *horizontal* variant when needed;
    // there is deliberately no VStack/two-row fallback.
    private var topBarBody: some View {
        SakuraLiquidGlassVessel(
            palette: palette,
            cornerRadius: 11,
            bgOpacity: bg,
            showBorder: v.border,
            ambientState: store.ambientState,
            interactivePointer: !store.effectiveClickThrough,
            solveSweepToken: store.solveCelebrationToken,
            overtakeToken: store.overtakeCelebrationToken,
            staticSolveSweepProgress: store.qaStaticSolveSweepProgress,
            forceOvertakeGlow: store.qaForceOvertakeGlow
        ) {
            ViewThatFits(in: .horizontal) {
                singleLineBar(density: 0) // Full labels, deltas and auxiliary data
                singleLineBar(density: 1) // Short labels; keep brand emblem, clocks and standings
                singleLineBar(density: 2) // Minimum viable one-line competition HUD
            }
            .frame(width: max(1, store.renderedBarWidth - 24),
                   height: CGFloat(HUDBarSizing.compactHeight), alignment: .center)
            .padding(.horizontal, 12)
            .frame(width: store.renderedBarWidth,
                   height: CGFloat(HUDBarSizing.compactHeight))
        }
        .opacity(1.0)
    }

    private func singleLineBar(density: Int) -> some View {
        HStack(alignment: .center, spacing: density == 0 ? 10 : 8) {
            if store.isAdjustingPosition {
                inlinePositionAdjustment
            } else if density < 2 {
                inlineDragHandle
            }
            if density == 0 && !store.cleanMode { inlineIdentity }
            else if density == 1 && !store.cleanMode {
                HStack(spacing: 6) {
                    if v.brandIcon {
                        SakuraPrismEmblem(size: 12.5, strokeColor: palette.roseGoldAccent.opacity(ink), coreColor: palette.sakuraHighlight.opacity(ink))
                    }
                    if v.eventName {
                        Text(t(store.active.name))
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(palette.textPrimary.opacity(ink))
                            .lineLimit(1)
                            .frame(maxWidth: 162)
                    }
                    if v.liveIndicator {
                        SakuraStatusDot(color: liveBadgeColor.opacity(ink), size: 5)
                    }
                }
            } else if density == 2 && !store.cleanMode && v.brandIcon {
                SakuraPrismEmblem(size: 12, strokeColor: palette.roseGoldAccent.opacity(ink), coreColor: palette.sakuraHighlight.opacity(ink))
            }
            if showNextColumn { inlineCountdown(isEnd: false, density: density) }
            if showNextColumn && showEndColumn && v.divider {
                SakuraHairlineDivider(palette: palette, vertical: true, opacity: ink)
                    .frame(height: 16)
            }
            if showEndColumn { inlineCountdown(isEnd: true, density: density) }
            if store.hasLiveScoreboard && hasEnabledMetric {
                if v.divider {
                    SakuraHairlineDivider(palette: palette, vertical: true, opacity: ink)
                        .frame(height: 16)
                }
                inlineStandings(density: density)
            }
            if density == 0 { inlineAuxiliary }
            else if density == 1, v.lastUpdated, let last = store.lastSuccessfulUpdate {
                HStack(spacing: 3) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 9, weight: .light))
                    Text(ClockCore.format(last, "HH:mm:ss", zone: store.active.timeZoneID))
                        .monospacedDigit()
                }
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(palette.textTertiary.opacity(ink))
                .lineLimit(1)
            }
        }
        .frame(height: CGFloat(HUDBarSizing.compactHeight))
        .fixedSize(horizontal: true, vertical: false)
    }

    @ViewBuilder
    private var inlineDragHandle: some View {
        if !store.effectiveClickThrough && !store.effectivePositionLocked {
            Image(systemName: "line.3.horizontal")
                .font(.system(size: 11, weight: .light))
                .foregroundStyle(palette.roseGoldInk.opacity(ink))
                .frame(width: 18, height: 30)
                .overlay(HUDDragSurface(enabled: true))
                .help(t("拖动左侧手柄移动横幅"))
        }
    }

    private var inlinePositionAdjustment: some View {
        HStack(spacing: 5) {
            Image(systemName: "arrow.left.and.right")
                .font(.system(size: 11.5, weight: .regular))
                .foregroundStyle(palette.sakuraHighlight.opacity(ink))
                .frame(width: 24, height: 28)
                .overlay(HUDDragSurface(enabled: true))
                .help(t("调整位置 · 点击穿透暂时关闭 · 拖动此处"))
            Button(t("完成")) { store.finishPositionAdjustment() }
                .buttonStyle(SakuraProminentButtonStyle(palette: palette, isCompact: true))
        }
    }

    @ViewBuilder
    private var inlineIdentity: some View {
        if showFullHeader || showStatusLine {
            HStack(spacing: 6) {
                if v.brandIcon {
                    SakuraPrismEmblem(size: 13, strokeColor: palette.roseGoldAccent.opacity(ink), coreColor: palette.sakuraHighlight.opacity(ink))
                }
                if v.eventName {
                    Text(t(store.active.name))
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(palette.textPrimary.opacity(ink))
                        .lineLimit(1).truncationMode(.tail)
                        .frame(maxWidth: 152)
                }
                if v.liveIndicator {
                    HStack(spacing: 4) {
                        SakuraStatusDot(color: liveBadgeColor.opacity(ink), size: 5)
                        Text(t("LIVE HUD"))
                            .font(.system(size: 9.5, weight: .semibold))
                            .tracking(0.6)
                            .foregroundStyle(liveBadgeColor.opacity(ink))
                    }
                    .lineLimit(1)
                }
                if v.clickThroughStatus {
                    Circle()
                        .fill((store.effectiveClickThrough ? palette.statusWarning : palette.statusSuccess).opacity(ink))
                        .frame(width: 5.5, height: 5.5)
                        .help(t("点击穿透：") + t(store.clickThrough ? "开启" : "关闭"))
                }
                if v.moveHint {
                    Image(systemName: store.effectivePositionLocked ? "lock" : "hand.draw")
                        .font(.system(size: 10, weight: .light))
                        .foregroundStyle(palette.textTertiary.opacity(ink))
                }
            }
        }
    }

    private func inlineCountdown(isEnd: Bool, density: Int) -> some View {
        let stage = isEnd ? store.end : store.upcoming
        let showLabel = isEnd ? v.endLabel : v.nextLabel
        let showCountdown = isEnd ? v.endCountdown : v.nextCountdown
        let showTime = isEnd ? v.endTime : v.nextTime
        return HStack(alignment: .firstTextBaseline, spacing: 5) {
            if showLabel {
                // Short labels avoid expanding the bar when users give a phase
                // a long title. The full title remains in Control Center.
                Text(isEnd ? t("END") : t("NEXT"))
                    .font(.system(size: 9.5, weight: .semibold))
                    .tracking(0.7)
                    .foregroundStyle(palette.textSecondary.opacity(ink))
                    .lineLimit(1)
            }
            if showCountdown {
                Text(stage.map { ClockCore.countdown(to: $0.date, now: store.now) } ?? "--:--:--")
                    .font(.system(size: density == 2 ? 14 : 16, weight: .semibold, design: .default))
                    .monospacedDigit()
                    .tracking(-0.3)
                    .foregroundStyle((isEnd ? palette.textPrimary : palette.sakuraHighlight).opacity(ink))
                    .lineLimit(1)
            }
            if showTime && density < 2 {
                Text(stage.map { ClockCore.format($0.date, "MM/dd HH:mm", zone: store.active.timeZoneID) } ?? "—")
                    .font(.system(size: 9.5, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(palette.textTertiary.opacity(ink))
                    .lineLimit(1)
            }
        }
    }

    @ViewBuilder
    private func inlineStandings(density: Int) -> some View {
        HStack(spacing: density == 0 ? 10 : 6) {
            if v.overallRank, let rank = store.snapshot.rank {
                inlineMetric(label: density == 0 ? t(store.snapshot.rankDerived ? "全场序位*" : "全场排名") : "R",
                             value: "#\(rank)",
                             change: (density < 2 && v.overallRankDelta) ? rankChange(store.scoreChanges?.overallRankImprovement) : nil,
                             color: changeColor(store.scoreChanges?.overallRankImprovement.map(Double.init)))
            }
            if v.groupRank, let rank = store.snapshot.categoryRank {
                inlineMetric(label: density == 0 ? t(store.snapshot.categoryRankDerived ? "组别序位*" : "组别排名") : "G",
                             value: "#\(rank)",
                             change: (density < 2 && v.groupRankDelta) ? rankChange(store.scoreChanges?.categoryRankImprovement) : nil,
                             color: changeColor(store.scoreChanges?.categoryRankImprovement.map(Double.init)))
            }
            if v.currentScore, let score = store.snapshot.score {
                inlineMetric(label: density == 0 ? t("当前积分") : "PTS",
                             value: String(format: "%.2f", score),
                             change: (density < 2 && v.scoreDelta) ? scoreChange(store.scoreChanges?.score) : nil,
                             color: changeColor(store.scoreChanges?.score))
            }
        }
    }

    private func inlineMetric(label: String, value: String, change: String?, color: Color) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 3.5) {
            Text(label)
                .font(.system(size: 9.5, weight: .medium))
                .foregroundStyle(palette.textTertiary.opacity(ink))
            Text(value)
                .font(.system(size: 13, weight: .semibold, design: .default))
                .monospacedDigit()
                .foregroundStyle(palette.textPrimary.opacity(ink))
            if let change = change {
                Text(change)
                    .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(color.opacity(ink))
            }
        }
        .lineLimit(1)
    }

    @ViewBuilder
    private var inlineAuxiliary: some View {
        if v.latestSubmission, let submission = store.cleanLog.first {
            Text(submission.challenge + " · " + localizedResult(submission.result))
                .lineLimit(1).truncationMode(.tail)
                .frame(maxWidth: 112, alignment: .leading)
                .font(.system(size: 10))
                .foregroundStyle(palette.textSecondary.opacity(ink))
        } else if v.latestSubmission, store.hasLiveScoreboard,
                  let lastSolve = store.snapshot.lastSolveAt {
            HStack(spacing: 3) {
                Image(systemName: "checkmark.seal")
                    .font(.system(size: 9.5, weight: .light))
                Text(ClockCore.format(lastSolve, "HH:mm:ss", zone: store.active.timeZoneID))
                    .monospacedDigit()
            }
            .font(.system(size: 10, design: .monospaced))
            .foregroundStyle(palette.textSecondary.opacity(ink))
            .lineLimit(1)
        }
        if v.lastUpdated, let last = store.lastSuccessfulUpdate {
            HStack(spacing: 3) {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 9, weight: .light))
                Text(ClockCore.format(last, "HH:mm:ss", zone: store.active.timeZoneID))
                    .monospacedDigit()
            }
            .font(.system(size: 10, design: .monospaced))
            .foregroundStyle(palette.textTertiary.opacity(ink))
            .lineLimit(1)
        }
        if !store.cleanMode && v.feedStatus {
            Text(L10n.status(store.snapshot.status, choice: store.languageChoice))
                .font(.system(size: 10))
                .foregroundStyle(feedStatusColor.opacity(ink))
                .lineLimit(1).truncationMode(.tail)
                .frame(maxWidth: 64, alignment: .leading)
        }
        if v.timezone {
            Text(store.active.timeZoneID == "Asia/Hong_Kong" ? "HKT" : store.active.timeZoneID)
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(palette.textTertiary.opacity(ink))
                .lineLimit(1)
        }
    }

    private var adjustmentBar: some View {
        HStack(spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "arrow.up.left.and.arrow.down.right")
                    .font(.system(size: 11, weight: .light))
                Text(t("调整位置 · 点击穿透暂时关闭 · 拖动此处"))
                Spacer(minLength: 0)
            }
            .font(.system(size: 10.5, weight: .medium))
            .foregroundStyle(palette.sakuraHighlight.opacity(ink))
            .padding(.horizontal, 8)
            .frame(height: 26)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(palette.userTeamTint)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(palette.userTeamBorder, lineWidth: 0.8)
            )
            .overlay(HUDDragSurface(enabled: true))
            Button(t("完成")) { store.finishPositionAdjustment() }
                .buttonStyle(SakuraProminentButtonStyle(palette: palette, isCompact: true))
        }
    }

    private func fullHeader(_ name: String) -> some View {
        HStack(spacing: 8) {
            if v.brandIcon {
                SakuraPrismEmblem(
                    size: 16,
                    strokeColor: palette.roseGoldAccent.opacity(ink),
                    coreColor: palette.sakuraHighlight.opacity(ink)
                )
            }
            if v.eventName {
                Text(t(name))
                    .font(.system(size: 14, weight: .semibold))
                    .tracking(-0.15)
                    .foregroundStyle(palette.textPrimary.opacity(ink))
                    .lineLimit(1)
            }
            Spacer(minLength: 6)
            if v.liveIndicator {
                HStack(spacing: 5) {
                    SakuraStatusDot(color: liveBadgeColor.opacity(ink), size: 5.5)
                    Text(t("LIVE HUD"))
                        .font(.system(size: 10, weight: .semibold))
                        .tracking(0.75)
                        .foregroundStyle(liveBadgeColor.opacity(ink))
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 3.5)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(palette.metricWellFill.opacity(bg))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(liveBadgeColor.opacity(0.28 * bg), lineWidth: 0.75)
                )
            }
        }
        .frame(height: 24)
        .overlay {
            HUDDragSurface(enabled: !store.effectivePositionLocked && !store.effectiveClickThrough)
        }
    }

    private var statusLine: some View {
        HStack(spacing: 7) {
            if v.clickThroughStatus {
                HStack(spacing: 5) {
                    Circle()
                        .fill((store.effectiveClickThrough ? palette.statusWarning : palette.statusSuccess).opacity(ink))
                        .frame(width: 6, height: 6)
                    Text(t("点击穿透：") + t(store.clickThrough ? "开启" : "关闭"))
                }
            }
            Spacer(minLength: 0)
            if v.moveHint {
                HStack(spacing: 4) {
                    Image(systemName: store.effectiveClickThrough ? "cursorarrow.rays" : (store.effectivePositionLocked ? "lock" : "hand.draw"))
                        .font(.system(size: 9.5, weight: .light))
                    Text(t(store.effectiveClickThrough ? "菜单栏 → 调整位置" :
                            (store.effectivePositionLocked ? "位置已锁定" : "拖动顶部标题栏移动")))
                }
            }
        }
        .font(.system(size: 10.5, weight: .medium))
        .foregroundStyle(palette.textSecondary.opacity(ink))
    }

    @ViewBuilder
    private func countdowns(next: Milestone?, end: Milestone?, zone: String) -> some View {
        if showNextColumn || showEndColumn {
            HStack(spacing: 14) {
                if showNextColumn {
                    HUDValue(
                        label: "\(t("NEXT")) · \(next.map { t($0.title) } ?? t("没有下一阶段"))",
                        value: next.map { ClockCore.countdown(to: $0.date, now: store.now) } ?? "--:--:--",
                        detail: next.map { ClockCore.format($0.date, "MM/dd HH:mm", zone: zone) } ?? "—",
                        valueColor: palette.sakuraHighlight,
                        palette: palette,
                        textOpacity: ink,
                        showLabel: v.nextLabel,
                        showValue: v.nextCountdown,
                        showDetail: v.nextTime,
                        accentBar: true
                    )
                }
                if showNextColumn && showEndColumn && v.divider {
                    SakuraHairlineDivider(palette: palette, vertical: true, opacity: ink)
                        .frame(height: 58)
                }
                if showEndColumn {
                    HUDValue(
                        label: "\(t("END")) · \(t("比赛结束"))",
                        value: end.map { ClockCore.countdown(to: $0.date, now: store.now) } ?? "--:--:--",
                        detail: end.map { ClockCore.format($0.date, "MM/dd HH:mm", zone: zone) } ?? "—",
                        valueColor: palette.textPrimary,
                        palette: palette,
                        textOpacity: ink,
                        showLabel: v.endLabel,
                        showValue: v.endCountdown,
                        showDetail: v.endTime,
                        accentBar: false
                    )
                }
            }
        }
    }

    private func rankChange(_ value: Int?) -> String? {
        guard let value = value else { return nil }
        return value > 0 ? "↑\(value)" : value < 0 ? "↓\(-value)" : "→0"
    }

    private func scoreChange(_ value: Double?) -> String? {
        guard let value = value else { return nil }
        if abs(value) < 0.005 { return "±0.00" }
        return String(format: "%+.2f", value)
    }

    private func changeColor(_ value: Double?) -> Color {
        guard let value = value else { return palette.textTertiary }
        return value > 0.004 ? palette.statusSuccess : value < -0.004 ? palette.statusWarning : palette.textTertiary
    }

    @ViewBuilder
    private func metricRow(compact: Bool) -> some View {
        HStack(spacing: compact ? 6 : 10) {
            if v.overallRank, let rank = store.snapshot.rank {
                metricCard(
                    title: t(store.snapshot.rankDerived ? "全场序位*" : "全场排名")
                           + (store.snapshot.overallRankTieCount > 1 ? t("（并列）") : ""),
                    change: v.overallRankDelta ? rankChange(store.scoreChanges?.overallRankImprovement) : nil,
                    changeColor: changeColor(store.scoreChanges?.overallRankImprovement.map(Double.init)),
                    compact: compact,
                    highlightOvertake: true
                ) {
                    SakuraAnimatedRankText(
                        value: Double(rank),
                        font: .system(size: compact ? 18 : 20, weight: .semibold, design: .default),
                        color: palette.textPrimary.opacity(ink)
                    )
                    .animation(reduceMotion ? .none : .timingCurve(0.22, 1.0, 0.36, 1.0, duration: 0.55), value: rank)
                }
            }
            if v.groupRank, let rank = store.snapshot.categoryRank {
                metricCard(
                    title: t(store.snapshot.categoryRankDerived ? "组别序位*" : "组别排名")
                           + (store.snapshot.categoryRankTieCount > 1 ? t("（并列）") : ""),
                    change: v.groupRankDelta ? rankChange(store.scoreChanges?.categoryRankImprovement) : nil,
                    changeColor: changeColor(store.scoreChanges?.categoryRankImprovement.map(Double.init)),
                    compact: compact,
                    highlightOvertake: false
                ) {
                    SakuraAnimatedRankText(
                        value: Double(rank),
                        font: .system(size: compact ? 18 : 20, weight: .semibold, design: .default),
                        color: palette.textPrimary.opacity(ink)
                    )
                    .animation(reduceMotion ? .none : .timingCurve(0.22, 1.0, 0.36, 1.0, duration: 0.55), value: rank)
                }
            }
            if v.currentScore, let score = store.snapshot.score {
                metricCard(
                    title: t("当前积分"),
                    change: v.scoreDelta ? scoreChange(store.scoreChanges?.score) : nil,
                    changeColor: changeColor(store.scoreChanges?.score),
                    compact: compact,
                    highlightOvertake: false
                ) {
                    SakuraAnimatedScoreText(
                        value: score,
                        font: .system(size: compact ? 18 : 20, weight: .semibold, design: .default),
                        color: palette.sakuraHighlight.opacity(ink)
                    )
                    .animation(reduceMotion ? .none : .timingCurve(0.22, 1.0, 0.36, 1.0, duration: 0.55), value: score)
                }
            }
        }
    }

    private func metricCard<ValueView: View>(
        title: String,
        change: String?,
        changeColor: Color,
        compact: Bool,
        highlightOvertake: Bool,
        @ViewBuilder valueContent: () -> ValueView
    ) -> some View {
        let radius: CGFloat = compact ? 8 : 10
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.system(size: 10, weight: .medium))
                .tracking(0.35)
                .foregroundStyle(palette.textSecondary.opacity(ink))
                .lineLimit(1)
            valueContent()
            if let change = change {
                Text(t("Δ ") + change)
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(changeColor.opacity(ink))
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, compact ? 7 : 10)
        .padding(.vertical, compact ? 6 : 8.5)
        .background {
            if v.metricBackground {
                ZStack {
                    shape.fill(palette.metricWellFill).opacity(bg)
                    shape.fill(
                        LinearGradient(
                            colors: [palette.internalSheenTop.opacity(0.65), .clear],
                            startPoint: .top,
                            endPoint: .center
                        )
                    ).opacity(bg)
                }
            }
        }
        .overlay {
            if v.metricBackground {
                shape.strokeBorder(palette.metricWellBorder, lineWidth: 0.75).opacity(bg)
            }
        }
        .overlay {
            if highlightOvertake {
                SakuraOvertakeOverlay(
                    palette: palette,
                    cornerRadius: radius,
                    trigger: store.overtakeCelebrationToken,
                    forceActive: store.qaForceOvertakeGlow
                )
            }
        }
    }

    private func submissionLine(_ entry: SubmissionEntry) -> some View {
        let resultTint: Color = entry.result == "correct" ? palette.statusSuccess
            : entry.result == "incorrect" ? palette.statusError
            : palette.textSecondary
        return HStack(spacing: 6) {
            Image(systemName: entry.result == "correct" ? "checkmark.seal" : (entry.result == "incorrect" ? "xmark.circle" : "clock"))
                .font(.system(size: 10, weight: .light))
                .foregroundStyle(resultTint.opacity(ink))
            Text(L10n.format("最近提交：{{challenge}} · {{result}}", choice: store.languageChoice,
                             values: ["challenge": entry.challenge, "result": localizedResult(entry.result)]))
                .lineLimit(1)
            Spacer(minLength: 4)
            Text(ClockCore.format(entry.time, "HH:mm:ss", zone: store.active.timeZoneID))
                .monospacedDigit()
                .lineLimit(1)
        }
        .font(.system(size: 10.5, weight: .medium))
        .foregroundStyle(palette.textSecondary.opacity(ink))
    }
}

// MARK: - SettingsView (Sakura Liquid Glass Contest Control Center)

struct SettingsView: View {
    @ObservedObject var store: HUDStore
    @State private var selectedTab: ControlCenterTab
    @State private var selectedChartMode: SakuraChartMode
    @State private var newChallenge = ""
    @State private var newResult = "correct"
    @State private var newPoints = ""
    @Namespace private var tabIndicatorNS

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    init(store: HUDStore,
         initialTab: ControlCenterTab = .telemetry,
         initialChartMode: SakuraChartMode = .trajectory) {
        self.store = store
        _selectedTab = State(initialValue: initialTab)
        _selectedChartMode = State(initialValue: initialChartMode)
    }

    private var palette: SakuraPalette {
        store.resolvedPalette(
            systemScheme: colorScheme,
            highContrast: colorSchemeContrast == .increased || NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
        )
    }

    private func t(_ key: String) -> String { L10n.tr(key, choice: store.languageChoice) }
    private func localizedResult(_ result: String) -> String {
        switch result.lowercased() {
        case "correct": return t("正确")
        case "incorrect": return t("错误")
        case "other": return t("其他")
        default: return t(result)
        }
    }

    private func binding<T>(_ keyPath: WritableKeyPath<ContestProfile, T>) -> Binding<T> {
        Binding(get: { store.active[keyPath: keyPath] },
                set: { value in store.edit { $0[keyPath: keyPath] = value } })
    }

    private func visibilityToggle(_ title: String, _ key: WritableKeyPath<HUDVisibility, Bool>) -> some View {
        Toggle(title, isOn: Binding(
            get: { store.visibility[keyPath: key] },
            set: { enabled in
                var options = store.visibility
                options[keyPath: key] = enabled
                store.visibility = options
            }
        ))
        .toggleStyle(.checkbox)
        .font(.system(size: 12))
        .foregroundStyle(palette.textPrimary)
    }

    private func visibilitySection(_ title: String, @ViewBuilder options: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .tracking(0.5)
                .foregroundStyle(palette.roseGoldInk)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())],
                      alignment: .leading, spacing: 8) {
                options()
            }
        }
    }

    private func milestoneBinding(_ id: UUID) -> Binding<Milestone> {
        Binding(get: { store.active.milestones.first(where: { $0.id == id })
                     ?? Milestone(title: t("已删除"), date: Date(), kind: "phase") },
                set: { store.updateMilestone($0) })
    }

    var body: some View {
        VStack(spacing: 0) {
            // Top Floating Command Header & Navigation Rail (optical clearance for macOS traffic lights)
            commandHeader
                .padding(.top, 28)
                .padding(.horizontal, 22)
                .padding(.bottom, 14)

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    switch selectedTab {
                    case .telemetry:
                        telemetryTabContent
                    case .timeline:
                        timelineTabContent
                    case .scoreboard:
                        scoreboardTabContent
                    case .appearance:
                        appearanceTabContent
                    }
                }
                .padding(.horizontal, 22)
                .padding(.top, 2)
                .padding(.bottom, 24)
            }
        }
        .background {
            canvasBackground.ignoresSafeArea()
        }
        .preferredColorScheme(store.themeMode == .system ? nil : (palette.isDark ? .dark : .light))
        .tint(palette.sakuraHighlight)
        .animation(reduceMotion ? .none : .easeInOut(duration: 0.36), value: palette.appearance)
        .frame(minWidth: 840, minHeight: 650)
    }

    private var canvasBackground: some View {
        ZStack {
            // Tier 0: Refined Sakura Canvas (pure SwiftUI layered background so
            // AppKit subviews never occlude foreground headers or cards)
            LinearGradient(
                colors: [palette.canvasElevated, palette.canvasBase],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            // Delicate, restrained ambient illumination tied to competition state
            GeometryReader { geo in
                RadialGradient(
                    colors: [palette.ambientGlowColor(for: store.ambientState), .clear],
                    center: UnitPoint(x: 0.12, y: 0.04),
                    startRadius: 20,
                    endRadius: max(geo.size.width * 0.65, 380)
                )
                .animation(reduceMotion ? .none : .easeInOut(duration: 1.15), value: store.ambientState)

                RadialGradient(
                    colors: [palette.canvasAmbientBottomRight, .clear],
                    center: UnitPoint(x: 0.90, y: 0.96),
                    startRadius: 10,
                    endRadius: max(geo.size.width * 0.50, 320)
                )
            }
            .allowsHitTesting(false)
        }
    }

    private var commandHeader: some View {
        VStack(spacing: 12) {
            HStack(alignment: .center, spacing: 10) {
                HStack(spacing: 10) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(palette.userTeamTint)
                            .frame(width: 34, height: 34)
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(palette.userTeamBorder, lineWidth: 0.9)
                            )
                        SakuraPrismEmblem(size: 18, strokeColor: palette.roseGoldAccent, coreColor: palette.sakuraHighlight)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(t("CTF HUD · 比赛控制中心"))
                            .font(.system(size: 15.5, weight: .semibold))
                            .tracking(-0.2)
                            .foregroundStyle(palette.textPrimary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                        HStack(spacing: 6) {
                            SakuraStatusDot(color: store.hasLiveScoreboard ? palette.statusSuccess : palette.roseGoldAccent, size: 5.5)
                            Text(t(store.active.name))
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(palette.textSecondary)
                                .lineLimit(1)
                            Text("·")
                                .foregroundStyle(palette.textTertiary)
                            Text(L10n.status(store.snapshot.status, choice: store.languageChoice))
                                .font(.system(size: 11))
                                .foregroundStyle(palette.textTertiary)
                                .lineLimit(1)
                        }
                    }
                }
                .layoutPriority(1)

                Spacer(minLength: 6)

                // Quick Appearance Pill Switcher (Midnight Sakura / Pearl Sakura / System)
                HStack(spacing: 2) {
                    quickThemeChip(mode: .midnightSakura, icon: "moon.stars", label: t("午夜樱晶"))
                    quickThemeChip(mode: .pearlSakura, icon: "sun.max", label: t("珠光樱晶"))
                    quickThemeChip(mode: .system, icon: "circle.lefthalf.filled", label: t("自动"))
                }
                .padding(3)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(palette.fieldFill)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(palette.containerBorder, lineWidth: 0.8)
                )
                .fixedSize(horizontal: true, vertical: false)

                Button {
                    store.fetchScores(force: true)
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 11.5, weight: .regular))
                }
                .buttonStyle(SakuraGlassButtonStyle(palette: palette, isCompact: true))
                .help(t("立即刷新"))
                .accessibilityLabel(t("立即刷新"))
                .disabled(FeedProtocol.canonical(store.active.feedMode) == FeedProtocol.off)

                Button {
                    store.openOfficialScoreboard()
                } label: {
                    Label(t("打开排行榜网页"), systemImage: "arrow.up.right.square")
                        .lineLimit(1)
                }
                .buttonStyle(SakuraProminentButtonStyle(palette: palette, isCompact: true))
                .fixedSize(horizontal: true, vertical: false)
            }

            // Floating Functional Navigation Bar (Liquid Glass Tier 3)
            HStack(spacing: 5) {
                ForEach(ControlCenterTab.allCases) { tab in
                    let isSelected = selectedTab == tab
                    Button {
                        withAnimation(reduceMotion ? .none : .spring(response: 0.34, dampingFraction: 0.84)) {
                            selectedTab = tab
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: tab.iconName)
                                .font(.system(size: 12, weight: isSelected ? .medium : .light))
                            Text(t(tab.titleKey))
                                .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
                        }
                        .foregroundStyle(isSelected ? palette.sakuraHighlight : palette.textSecondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background {
                            if isSelected {
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .fill(palette.controlSelectedFill)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                                            .strokeBorder(palette.userTeamBorder, lineWidth: 0.9)
                                    )
                                    .matchedGeometryEffect(id: "ActiveTabGlass", in: tabIndicatorNS)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(4)
            .sakuraFloatingGlass(cornerRadius: 13, palette: palette, tintStrength: 0.06, interactive: false)
        }
    }

    private func quickThemeChip(mode: HUDThemeMode, icon: String, label: String) -> some View {
        let active = store.themeMode == mode
        return Button {
            withAnimation(reduceMotion ? .none : .easeInOut(duration: 0.36)) {
                store.themeMode = mode
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 10, weight: .light))
                Text(label)
                    .font(.system(size: 10.5, weight: active ? .semibold : .medium))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .foregroundStyle(active ? palette.sakuraHighlight : palette.textSecondary)
            .padding(.horizontal, 7.5)
            .padding(.vertical, 4.5)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(active ? palette.controlSelectedFill : .clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(active ? palette.userTeamBorder : .clear, lineWidth: 0.8)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Tab 1: Overview & Live Esports Telemetry

    private var telemetryTabContent: some View {
        let p = store.active
        return VStack(alignment: .leading, spacing: 16) {
            // Match Chronometer Summary Banner
            SakuraSectionCard(palette: palette, cornerRadius: 16, padding: 16) {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .top, spacing: 16) {
                        telemetryKPI(
                            eyebrow: t("NEXT") + " · " + (store.upcoming.map { t($0.title) } ?? t("没有下一阶段")),
                            value: store.upcoming.map { ClockCore.countdown(to: $0.date, now: store.now) } ?? "--:--:--",
                            detail: store.upcoming.map { ClockCore.format($0.date, "MM/dd HH:mm", zone: p.timeZoneID) } ?? "—",
                            accent: true
                        )
                        SakuraHairlineDivider(palette: palette, vertical: true).frame(height: 52)
                        telemetryKPI(
                            eyebrow: t("END") + " · " + t("比赛结束"),
                            value: store.end.map { ClockCore.countdown(to: $0.date, now: store.now) } ?? "--:--:--",
                            detail: store.end.map { ClockCore.format($0.date, "MM/dd HH:mm", zone: p.timeZoneID) } ?? "—",
                            accent: false
                        )
                        SakuraHairlineDivider(palette: palette, vertical: true).frame(height: 52)
                        telemetryKPI(
                            eyebrow: t("全场排名"),
                            value: store.snapshot.rank.map { "#\($0)" } ?? "—",
                            detail: store.snapshot.categoryRank.map { "\(t("组别排名")) #\($0)" } ?? t("排行榜未接入"),
                            accent: false
                        )
                        SakuraHairlineDivider(palette: palette, vertical: true).frame(height: 52)
                        telemetryKPI(
                            eyebrow: t("当前积分"),
                            value: store.snapshot.score.map { String(format: "%.2f", $0) } ?? "—",
                            detail: store.lastSuccessfulUpdate.map { ClockCore.format($0, "HH:mm:ss", zone: p.timeZoneID) } ?? "—",
                            accent: true
                        )
                    }

                    if let progress = store.phaseProgress {
                        HStack(spacing: 10) {
                            Text(t("阶段进度"))
                                .font(.system(size: 10.5, weight: .semibold))
                                .tracking(0.5)
                                .foregroundStyle(palette.textTertiary)
                            SakuraPhaseFilament(progress: progress, palette: palette, height: 3.0)
                            Text(String(format: "%.0f%%", progress * 100))
                                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                .monospacedDigit()
                                .foregroundStyle(palette.roseGoldInk)
                        }
                    }
                }
            }

            // Data Visualization Card (Swift Charts)
            SakuraTelemetryChartCard(
                palette: palette,
                languageChoice: store.languageChoice,
                timeZoneID: p.timeZoneID,
                scoreHistory: store.scoreHistory,
                standings: store.snapshot.standings,
                hasLiveScoreboard: store.hasLiveScoreboard,
                selectedMode: $selectedChartMode
            )

            // Live Standings Leaderboard Card
            SakuraLiveLeaderboardCard(
                palette: palette,
                languageChoice: store.languageChoice,
                standings: store.snapshot.standings,
                overtakeToken: store.overtakeCelebrationToken,
                forceOvertakeHighlight: store.qaForceOvertakeGlow
            ) {
                withAnimation(reduceMotion ? .none : .spring(response: 0.34, dampingFraction: 0.84)) {
                    selectedTab = .scoreboard
                }
            }
        }
    }

    private func telemetryKPI(eyebrow: String, value: String, detail: String, accent: Bool) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(eyebrow)
                .font(.system(size: 10, weight: .semibold))
                .tracking(0.6)
                .foregroundStyle(palette.textTertiary)
                .lineLimit(1)
            Text(value)
                .font(.system(size: 22, weight: .semibold, design: .default))
                .monospacedDigit()
                .tracking(-0.4)
                .foregroundStyle(accent ? palette.sakuraHighlight : palette.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(detail)
                .font(.system(size: 10.5, weight: .regular, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(palette.textSecondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Tab 2: Contest Profiles, Timeline & Sound Alerts

    private var timelineTabContent: some View {
        let p = store.active
        return VStack(alignment: .leading, spacing: 16) {
            SakuraSectionCard(
                title: t("比赛配置"),
                subtitle: t("可创建多个比赛配置，分别设置时间轴和排名来源。所有资料保存在本机。"),
                icon: "flag",
                palette: palette
            ) {
                VStack(alignment: .leading, spacing: 11) {
                    HStack(spacing: 10) {
                        Text(t("当前比赛"))
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(palette.textSecondary)
                            .frame(width: 116, alignment: .leading)
                        Picker("", selection: Binding(get: { store.config.activeID },
                            set: { store.switchProfile(to: $0) })) {
                            ForEach(store.config.profiles, id: \.id) { prof in
                                Text(t(prof.name)).tag(prof.id)
                            }
                        }
                        .labelsHidden()
                        Button(t("＋新比赛")) { store.addProfile() }
                            .buttonStyle(SakuraGlassButtonStyle(palette: palette, isCompact: true))
                        Button(t("删除比赛")) { store.deleteProfile() }
                            .buttonStyle(SakuraGlassButtonStyle(palette: palette, isCompact: true))
                            .disabled(store.config.profiles.count < 2)
                    }
                    HStack(spacing: 10) {
                        Text(t("名称"))
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(palette.textSecondary)
                            .frame(width: 116, alignment: .leading)
                        TextField(t("比赛名称"), text: binding(\.name))
                            .sakuraFieldStyle(palette)
                    }
                    HStack(spacing: 10) {
                        Text(t("时区"))
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(palette.textSecondary)
                            .frame(width: 116, alignment: .leading)
                        TextField(t("Asia/Hong_Kong"), text: binding(\.timeZoneID))
                            .sakuraFieldStyle(palette)
                    }
                }
            }

            SakuraSectionCard(
                title: t("比赛时间轴 · 日期选择器使用比赛时区"),
                subtitle: t("阶段自动按时间排序"),
                icon: "calendar.badge.clock",
                palette: palette
            ) {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(p.milestones.sorted(by: { $0.date < $1.date }), id: \.id) { stage in
                        let stageBinding = milestoneBinding(stage.id)
                        HStack(spacing: 10) {
                            Text(t(stage.kind == "start" ? "起" : stage.kind == "end" ? "终" : "阶"))
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(stage.kind == "end" ? palette.textPrimary : palette.sakuraHighlight)
                                .frame(width: 24, height: 24)
                                .background(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .fill(stage.kind == "end" ? palette.metricWellFill : palette.userTeamTint)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .strokeBorder(palette.containerBorder, lineWidth: 0.75)
                                )
                            TextField(t("阶段名称"), text: stageBinding.title)
                                .sakuraFieldStyle(palette)
                                .frame(minWidth: 140)
                            DatePicker("", selection: stageBinding.date,
                                       displayedComponents: [.date, .hourAndMinute])
                                .labelsHidden()
                                .environment(\.timeZone, TimeZone(identifier: p.timeZoneID) ?? .current)
                            if stage.kind == "phase" {
                                Button(role: .destructive) { store.removeMilestone(id: stage.id) } label: {
                                    Image(systemName: "minus.circle")
                                        .font(.system(size: 13, weight: .light))
                                        .foregroundStyle(palette.statusError)
                                }
                                .buttonStyle(.plain)
                                .frame(width: 24, height: 24)
                            } else {
                                Image(systemName: "lock")
                                    .font(.system(size: 11.5, weight: .light))
                                    .foregroundStyle(palette.textTertiary)
                                    .frame(width: 24, height: 24)
                            }
                        }
                    }

                    HStack {
                        Button(t("＋ 添加阶段")) { store.addMilestone() }
                            .buttonStyle(SakuraGlassButtonStyle(palette: palette, isCompact: true))
                        Spacer()
                    }
                    .padding(.top, 2)

                    SakuraHairlineDivider(palette: palette)

                    Toggle(t("进入最后阶段后隐藏「下一阶段」整栏，只保留比赛结束倒计时"),
                           isOn: binding(\.hideNextInFinalPhase))
                        .font(.system(size: 12))
                        .foregroundStyle(palette.textPrimary)
                    Text(t("最后阶段从最后一个非结束节点开始；若只有开始和结束两个节点，则比赛开始后进入最后阶段。此选项只改变显示，不影响提醒。"))
                        .font(.system(size: 11))
                        .foregroundStyle(palette.textSecondary)
                }
            }

            SakuraSectionCard(
                title: t("声音提醒"),
                icon: "bell",
                palette: palette
            ) {
                VStack(alignment: .leading, spacing: 11) {
                    Toggle(t("启用提醒声和系统通知"), isOn: binding(\.soundEnabled))
                        .font(.system(size: 12.5))
                        .foregroundStyle(palette.textPrimary)
                    Toggle(t("每个阶段均提醒（否则只提醒比赛结束）"), isOn: binding(\.notifyAllStages))
                        .font(.system(size: 12.5))
                        .foregroundStyle(palette.textPrimary)
                    HStack(spacing: 8) {
                        ForEach([120, 60, 30, 15, 5, 1], id: \.self) { mins in
                            let selected = store.active.alertMinutes.contains(mins)
                            Button {
                                store.edit { prof in
                                    if selected { prof.alertMinutes.removeAll(where: { $0 == mins }) }
                                    else { prof.alertMinutes = Array(Set(prof.alertMinutes + [mins])).sorted() }
                                }
                            } label: {
                                Text(mins >= 60 ? "\(mins / 60)h" : "\(mins)m")
                                    .monospacedDigit()
                                    .frame(minWidth: 38)
                            }
                            .buttonStyle(SakuraGlassButtonStyle(palette: palette, isSelected: selected, isCompact: true))
                        }
                        Spacer(minLength: 0)
                    }
                }
            }
        }
    }

    // MARK: - Tab 3: Scoreboard Feed, Submissions & Dynamic Formula Reference

    private var scoreboardTabContent: some View {
        let p = store.active
        return VStack(alignment: .leading, spacing: 16) {
            SakuraSectionCard(
                title: t("排行榜 · 协议 / Endpoint"),
                subtitle: t("状态：") + L10n.status(store.snapshot.status, choice: store.languageChoice),
                icon: "antenna.radiowaves.left.and.right",
                palette: palette
            ) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 10) {
                        Text(t("官方榜单"))
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(palette.textSecondary)
                            .frame(width: 128, alignment: .leading)
                        TextField(t("https://example.org/scoreboard"), text: binding(\.scoreboardURL))
                            .sakuraFieldStyle(palette)
                    }
                    HStack(spacing: 10) {
                        Text(t("队伍标识"))
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(palette.textSecondary)
                            .frame(width: 128, alignment: .leading)
                        TextField(t("HKCTF 填 ID；CTFd 填队名或 account_id"), text: binding(\.teamName))
                            .sakuraFieldStyle(palette)
                    }
                    HStack(spacing: 10) {
                        Text(t("组别名称"))
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(palette.textSecondary)
                            .frame(width: 128, alignment: .leading)
                        TextField(t("可留空；CTFd 可使用 bracket_name"), text: binding(\.category))
                            .sakuraFieldStyle(palette)
                    }
                    HStack(spacing: 10) {
                        Text(t("数据协议"))
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(palette.textSecondary)
                            .frame(width: 128, alignment: .leading)
                        Picker("", selection: Binding(
                            get: { FeedProtocol.canonical(store.active.feedMode) },
                            set: { mode in
                                store.edit { profile in
                                    profile.feedMode = FeedProtocol.canonical(mode)
                                    if profile.feedURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                                       let suggested = FeedProtocol.defaultEndpoint(mode) {
                                        profile.feedURL = suggested
                                    }
                                }
                            })) {
                            Text(t("关闭（手动查看网页）")).tag(FeedProtocol.off)
                            Text(t("HKCTF2026")).tag(FeedProtocol.hkctf2026)
                            Text(t("CTFd · 官方 Scoreboard API")).tag(FeedProtocol.ctfd)
                            Text(t("Custom JSON · 通用 JSON")).tag(FeedProtocol.custom)
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                    }
                    HStack(spacing: 10) {
                        Text(t("JSON 端点"))
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(palette.textSecondary)
                            .frame(width: 128, alignment: .leading)
                        TextField(t("https://example.org/api/v1/scoreboard"), text: binding(\.feedURL))
                            .sakuraFieldStyle(palette)
                            .disabled(FeedProtocol.canonical(p.feedMode) == FeedProtocol.off)
                        Button(t("恢复协议默认值")) {
                            if let endpoint = FeedProtocol.defaultEndpoint(p.feedMode) {
                                store.edit { $0.feedURL = endpoint }
                            }
                        }
                        .buttonStyle(SakuraGlassButtonStyle(palette: palette, isCompact: true))
                        .disabled(FeedProtocol.defaultEndpoint(p.feedMode) == nil)
                        Button(t("立即刷新")) { store.fetchScores(force: true) }
                            .buttonStyle(SakuraProminentButtonStyle(palette: palette, isCompact: true))
                            .disabled(FeedProtocol.canonical(p.feedMode) == FeedProtocol.off)
                    }

                    Group {
                        switch FeedProtocol.canonical(p.feedMode) {
                        case FeedProtocol.hkctf2026:
                            Text(t("HKCTF2026：默认读取公开的 teams[]、team_id、display_name、rank、score、last_solve_at。可覆盖 Endpoint；组别名次属推算值。"))
                        case FeedProtocol.ctfd:
                            Text(t("CTFd：填写该比赛实例的完整 /api/v1/scoreboard 地址；使用标准 success + data[] 和 pos、name、score、bracket_name 字段。"))
                        case FeedProtocol.custom:
                            Text(t("Custom JSON：接受 teams[] / data[] / standings[]；可选 submissions[]。字段格式见 README。"))
                        default:
                            Text(t("关闭同步：比赛时钟正常运行，不下载排行榜数据。"))
                        }
                    }
                    .font(.system(size: 11.5))
                    .foregroundStyle(palette.textPrimary.opacity(0.9))

                    Text(t("仅向配置的端点发送无凭证 GET，每 120 秒检查一次。网址不可包含用户名、密码或 Token；私人凭证不要放入源码或仓库。"))
                        .font(.system(size: 11))
                        .foregroundStyle(palette.textSecondary)
                }
            }

            SakuraSectionCard(
                title: t("提交记录 · 手动保存 / 可选 JSON 同步"),
                icon: "checkmark.seal",
                palette: palette
            ) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) {
                        TextField(t("挑战名称"), text: $newChallenge)
                            .sakuraFieldStyle(palette)
                        Picker("", selection: $newResult) {
                            Text(t("正确")).tag("correct")
                            Text(t("错误")).tag("incorrect")
                            Text(t("其他")).tag("other")
                        }
                        .labelsHidden()
                        .frame(width: 112)
                        TextField(t("得分（可选）"), text: $newPoints)
                            .sakuraFieldStyle(palette)
                            .frame(width: 132)
                        Button(t("记录")) {
                            let name = newChallenge.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !name.isEmpty else { return }
                            let recordedResult = newResult
                            store.edit { $0.manualSubmissions.append(
                                SubmissionEntry(time: Date(), challenge: name, result: recordedResult,
                                                points: Int(newPoints))) }
                            if recordedResult == "correct" {
                                store.solveCelebrationToken += 1
                            }
                            newChallenge = ""; newPoints = ""
                        }
                        .buttonStyle(SakuraProminentButtonStyle(palette: palette, isCompact: true))
                        .disabled(newChallenge.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }

                    if store.log.isEmpty {
                        Text(t("暂无提交。自动提交同步仅适用于提供授权 JSON 数据的比赛。"))
                            .font(.system(size: 11.5))
                            .foregroundStyle(palette.textSecondary)
                            .padding(.vertical, 6)
                    } else {
                        VStack(spacing: 5) {
                            ForEach(Array(store.log.prefix(8)), id: \.id) { entry in
                                let badgeColor = entry.result == "correct" ? palette.statusSuccess
                                    : entry.result == "incorrect" ? palette.statusError
                                    : palette.textSecondary
                                HStack(spacing: 10) {
                                    Text(ClockCore.format(entry.time, "MM/dd HH:mm:ss", zone: p.timeZoneID))
                                        .font(.system(size: 11, design: .monospaced))
                                        .monospacedDigit()
                                        .foregroundStyle(palette.textTertiary)
                                    Text(entry.challenge)
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundStyle(palette.textPrimary)
                                        .lineLimit(1)
                                    Spacer()
                                    if let pts = entry.points {
                                        Text("+\(pts)")
                                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                            .monospacedDigit()
                                            .foregroundStyle(palette.roseGoldInk)
                                    }
                                    Text(localizedResult(entry.result))
                                        .font(.system(size: 10.5, weight: .semibold))
                                        .foregroundStyle(badgeColor)
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 2)
                                        .background(
                                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                                .fill(badgeColor.opacity(0.14))
                                        )
                                    if p.manualSubmissions.contains(where: { $0.id == entry.id }) {
                                        Button(role: .destructive) {
                                            store.edit { $0.manualSubmissions.removeAll(where: { $0.id == entry.id }) }
                                        } label: {
                                            Image(systemName: "trash")
                                                .font(.system(size: 11, weight: .light))
                                                .foregroundStyle(palette.textTertiary)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(palette.metricWellFill.opacity(0.55))
                                )
                            }
                        }
                    }
                }
            }

            scoringExplanation
        }
    }

    private var scoringExplanation: some View {
        SakuraSectionCard(
            title: t("动态计分与排名差值说明"),
            icon: "function",
            palette: palette
        ) {
            VStack(alignment: .leading, spacing: 7) {
                Text(t("HKCERT 2026：单项成就得分 = 0.1 × M + 0.9 × M ÷ [1 + (max(0, x−1) ÷ 11.92201)^1.206069]。x 为解锁该成就的队伍数，M 为该成就的最高分（通常 500）；每项先保留两位小数，再相加。"))
                Text(t("HUD 显示的是排行榜接口返回的当前总分，不会把每次提交所记录的得分永久累加。随着其他队伍完成相同成就，总分可能降低。"))
                Text(t("积分 Δ = 本次成功读取的总分 − 上次成功读取的总分；全场 / 组别排名 Δ = 上次名次 − 本次名次。↑ 表示名次上升，↓ 表示下降，首次成功读取不显示 Δ。"))
                Text(t("全场序位* / 组别序位* 表示数据源没有提供相应官方名次，而是按返回列表推算。HKCERT 提供全场 rank，但组别序位* 是根据 S/T/O/I 队伍编号、总分及可用的最后解题时间推算；同分且无法明确分出先后时标记「并列」，不能作为官方晋级名次。"))
                Text(t("HKCERT 的 last_solve_at 只能表示最后解题时间；该接口不包含题目级别的提交历史。"))
                Text(t("更新时间为 HUD 在本机最后成功读取可用数据的时刻（按比赛时区显示），不等于比赛服务器最后修改榜单的时间。只有两次可比较的有效快照才显示 Δ。"))
                if let time = store.lastComparedUpdate {
                    Text(t("本次 Δ 的对比基准：") + ClockCore.format(time, "MM/dd HH:mm:ss", zone: store.active.timeZoneID))
                        .font(.system(size: 11, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(palette.roseGoldInk)
                }
            }
            .font(.system(size: 11.5))
            .foregroundStyle(palette.textSecondary)
        }
    }

    // MARK: - Tab 4: Sakura Appearance, HUD Glass Material & Visibility Matrix

    private var appearanceTabContent: some View {
        VStack(alignment: .leading, spacing: 16) {
            SakuraSectionCard(
                title: t("樱晶主题与语言"),
                subtitle: t("切换外观时自动平滑过渡；Midnight Sakura 为默认深色外观，Pearl Sakura 为浅色磨砂外观。"),
                icon: "paintpalette",
                palette: palette
            ) {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 12) {
                        themeSwatchCard(
                            mode: .midnightSakura,
                            title: t("午夜樱晶"),
                            subtitle: t("默认深色 · 深李与玫瑰金玻璃"),
                            previewPalette: SakuraPalette.midnight()
                        )
                        themeSwatchCard(
                            mode: .pearlSakura,
                            title: t("珠光樱晶"),
                            subtitle: t("浅色磨砂 · 珠白与柔粉光泽"),
                            previewPalette: SakuraPalette.pearl()
                        )
                        themeSwatchCard(
                            mode: .system,
                            title: t("跟随系统外观"),
                            subtitle: t("自动匹配 macOS 浅色 / 深色"),
                            previewPalette: palette
                        )
                    }

                    SakuraHairlineDivider(palette: palette)

                    HStack(spacing: 12) {
                        Text(t("界面语言"))
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(palette.textSecondary)
                            .frame(width: 136, alignment: .leading)
                        Picker("", selection: $store.languageChoice) {
                            Text(t("系统默认")).tag("system")
                            Text(t("简体中文")).tag("zh-Hans")
                            Text(t("繁體中文")).tag("zh-Hant")
                            Text(t("英语")).tag("en")
                            Text(t("日语")).tag("ja")
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        .frame(maxWidth: 220)
                        Spacer()
                        Button {
                            store.previewSignatureMotion()
                        } label: {
                            Label(t("预览解题流光动效"), systemImage: "wand.and.rays")
                        }
                        .buttonStyle(SakuraGlassButtonStyle(palette: palette, isCompact: true))
                    }
                    Text(t("切换后立即生效，比赛和队伍资料不会被翻译或修改。"))
                        .font(.system(size: 11))
                        .foregroundStyle(palette.textTertiary)
                }
            }

            SakuraSectionCard(
                title: t("悬浮窗 · 位置与外观"),
                icon: "macwindow.on.rectangle",
                palette: palette
            ) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 12) {
                        Text(t("窗口布局"))
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(palette.textSecondary)
                            .lineLimit(1)
                            .frame(width: 164, alignment: .leading)
                        SakuraSegmentedControl(
                            options: [
                                (value: HUDLayoutMode.floating, label: t("普通悬浮窗"), icon: "macwindow"),
                                (value: HUDLayoutMode.topBar, label: t("顶部横幅"), icon: "rectangle.topthird.inset.filled")
                            ],
                            selection: $store.layoutMode,
                            palette: palette
                        )
                    }

                    if store.layoutMode == .topBar {
                        HStack(spacing: 12) {
                            Text(t("横幅宽度"))
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(palette.textSecondary)
                                .lineLimit(1)
                                .frame(width: 164, alignment: .leading)
                            Slider(value: $store.topBarWidthFraction, in: 0.70...0.98, step: 0.02)
                            Text("\(Int(store.topBarWidthFraction * 100))%")
                                .font(.system(size: 12, design: .monospaced))
                                .monospacedDigit()
                                .foregroundStyle(palette.textPrimary)
                                .frame(width: 48, alignment: .trailing)
                        }
                        Text(t("顶部横幅默认放在菜单栏下方的屏幕顶部；可通过位置调整模式拖动，切换回普通悬浮窗不会丢失原来的位置。"))
                            .font(.system(size: 11))
                            .foregroundStyle(palette.textSecondary)
                    }

                    HStack(spacing: 12) {
                        Text(t("显示内容模式"))
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(palette.textSecondary)
                            .lineLimit(1)
                            .frame(width: 164, alignment: .leading)
                        SakuraSegmentedControl(
                            options: [
                                (value: false, label: t("完整模式"), icon: "rectangle.grid.1x2"),
                                (value: true, label: t("纯净模式"), icon: "minus.rectangle")
                            ],
                            selection: $store.cleanMode,
                            palette: palette
                        )
                    }

                    Text(t("纯净模式只保留两个倒计时及目标时间；排行榜的全场排名、组别排名、积分，和最近提交记录，仅在有相应真实数据时显示。"))
                        .font(.system(size: 11))
                        .foregroundStyle(palette.textSecondary)

                    HStack(spacing: 16) {
                        Toggle(t("点击穿透"), isOn: $store.clickThrough)
                            .toggleStyle(.switch)
                            .controlSize(.small)
                            .font(.system(size: 12))
                            .foregroundStyle(palette.textPrimary)
                        Toggle(t("锁定位置"), isOn: $store.positionLocked)
                            .toggleStyle(.switch)
                            .controlSize(.small)
                            .font(.system(size: 12))
                            .foregroundStyle(palette.textPrimary)
                        Spacer()
                        Button(t(store.isAdjustingPosition ? "完成位置调整" : "调整 HUD 位置")) {
                            if store.isAdjustingPosition { store.finishPositionAdjustment() }
                            else { store.startPositionAdjustment() }
                        }
                        .buttonStyle(SakuraGlassButtonStyle(palette: palette, isSelected: store.isAdjustingPosition, isCompact: true))
                        Button(t(store.layoutMode == .topBar ? "重置到顶部中央" : "重置到右上角")) {
                            store.onResetWindowPosition?()
                        }
                        .buttonStyle(SakuraGlassButtonStyle(palette: palette, isCompact: true))
                    }

                    HStack(spacing: 12) {
                        Text(t("背景透明度"))
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(palette.textSecondary)
                            .lineLimit(1)
                            .frame(width: 164, alignment: .leading)
                        Slider(value: Binding(get: { 1.0 - store.backgroundOpacity },
                            set: { store.backgroundOpacity = 1.0 - $0 }), in: 0.0...1.0, step: 0.05)
                        Text("\(Int((1.0 - store.backgroundOpacity) * 100))%")
                            .font(.system(size: 12, design: .monospaced))
                            .monospacedDigit()
                            .foregroundStyle(palette.textPrimary)
                            .frame(width: 48, alignment: .trailing)
                    }
                    HStack(spacing: 12) {
                        Text(t("文字透明度"))
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(palette.textSecondary)
                            .lineLimit(1)
                            .frame(width: 164, alignment: .leading)
                        Slider(value: Binding(get: { 1.0 - store.textOpacity },
                            set: { store.textOpacity = 1.0 - $0 }), in: 0.0...0.90, step: 0.05)
                        Text("\(Int((1.0 - store.textOpacity) * 100))%")
                            .font(.system(size: 12, design: .monospaced))
                            .monospacedDigit()
                            .foregroundStyle(palette.textPrimary)
                            .frame(width: 48, alignment: .trailing)
                    }

                    Text(t("透明度 0% = 完全不透明；100% = 完全透明。背景与文字独立调节，不再降低整个窗口的不透明度。"))
                        .font(.system(size: 11))
                        .foregroundStyle(palette.textSecondary)

                    HStack(spacing: 6) {
                        SakuraStatusDot(color: store.isAdjustingPosition ? palette.statusWarning : palette.roseGoldAccent, size: 5.5)
                        Text((store.isAdjustingPosition && store.layoutMode == .topBar
                            ? t("● 顶部横幅调整中：点击穿透已临时关闭；拖动顶部临时手柄，按完成后恢复原设置。")
                            : store.isAdjustingPosition
                            ? t("● 位置调整中：点击穿透已临时关闭、位置锁定已临时解除。直接拖动 HUD 顶部标题栏；按「完成位置调整」恢复原设置。")
                            : L10n.format("● 当前：点击穿透{{click}} · 位置{{lock}}。移动位置会自动保存，下次启动恢复。",
                                     choice: store.languageChoice, values: [
                                        "click": t(store.clickThrough ? "开启" : "关闭"),
                                        "lock": t(store.positionLocked ? "锁定" : "可移动")]))
                            .replacingOccurrences(of: "● ", with: ""))
                    }
                    .font(.system(size: 11))
                    .foregroundStyle(palette.textSecondary)

                    Text(t("配置：~/Library/Application Support/CTFHUD/config.json；窗口偏好单独保存在 macOS UserDefaults。"))
                        .font(.system(size: 10.5))
                        .foregroundStyle(palette.textTertiary)
                }
            }

            visibilitySettings
        }
    }

    private func themeSwatchCard(mode: HUDThemeMode, title: String, subtitle: String, previewPalette: SakuraPalette) -> some View {
        let isSelected = store.themeMode == mode
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return Button {
            withAnimation(reduceMotion ? .none : .easeInOut(duration: 0.36)) {
                store.themeMode = mode
            }
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                // Miniature glass preview bar
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: mode == .system
                                    ? [SakuraPalette.midnight().vesselTintTop, SakuraPalette.pearl().vesselTintBottom]
                                    : [previewPalette.vesselTintTop, previewPalette.vesselTintBottom],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(height: 36)
                        .overlay(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .strokeBorder(previewPalette.specularMid, lineWidth: 0.9)
                        )
                    HStack(spacing: 6) {
                        SakuraPrismEmblem(size: 12, strokeColor: previewPalette.roseGoldAccent, coreColor: previewPalette.sakuraHighlight)
                        RoundedRectangle(cornerRadius: 2).fill(previewPalette.sakuraHighlight).frame(width: 34, height: 5)
                        Spacer()
                        Circle().fill(previewPalette.statusSuccess).frame(width: 5, height: 5)
                    }
                    .padding(.horizontal, 10)
                }

                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text(title)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(palette.textPrimary)
                        Spacer(minLength: 0)
                        if isSelected {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 12))
                                .foregroundStyle(palette.sakuraHighlight)
                        }
                    }
                    Text(subtitle)
                        .font(.system(size: 10.5))
                        .foregroundStyle(palette.textSecondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(shape.fill(isSelected ? palette.userTeamTint : palette.metricWellFill.opacity(0.65)))
            .overlay(
                shape.strokeBorder(
                    isSelected ? palette.userTeamBorder : palette.containerBorder,
                    lineWidth: isSelected ? 1.2 : 0.8
                )
            )
        }
        .buttonStyle(.plain)
    }

    private var visibilitySettings: some View {
        SakuraSectionCard(
            title: t("HUD 元素 · 逐项显示 / 隐藏"),
            subtitle: t("每个项目单独控制。纯净模式仍隐藏完整模式的顶部标题与状态栏；调整位置时始终显示临时拖动条。"),
            icon: "checklist",
            palette: palette
        ) {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Spacer()
                    Button(t("恢复全部显示")) { store.visibility = HUDVisibility() }
                        .buttonStyle(SakuraGlassButtonStyle(palette: palette, isCompact: true))
                }
                visibilitySection(t("标题与状态（完整模式）")) {
                    visibilityToggle(t("赛事图标 ◆"), \.brandIcon)
                    visibilityToggle(t("赛事名称"), \.eventName)
                    visibilityToggle(t("LIVE HUD"), \.liveIndicator)
                    visibilityToggle(t("点击穿透状态"), \.clickThroughStatus)
                    visibilityToggle(t("移动位置提示"), \.moveHint)
                }
                visibilitySection(t("下一阶段")) {
                    visibilityToggle(t("下一阶段标签"), \.nextLabel)
                    visibilityToggle(t("下一阶段倒计时"), \.nextCountdown)
                    visibilityToggle(t("下一阶段目标时间"), \.nextTime)
                }
                visibilitySection(t("比赛结束")) {
                    visibilityToggle(t("结束标签"), \.endLabel)
                    visibilityToggle(t("结束倒计时"), \.endCountdown)
                    visibilityToggle(t("结束目标时间"), \.endTime)
                }
                visibilitySection(t("榜单及其变化（仅数据有效时显示）")) {
                    visibilityToggle(t("全场排名"), \.overallRank)
                    visibilityToggle(t("组别排名"), \.groupRank)
                    visibilityToggle(t("当前积分"), \.currentScore)
                    visibilityToggle(t("全场排名 Δ"), \.overallRankDelta)
                    visibilityToggle(t("组别排名 Δ"), \.groupRankDelta)
                    visibilityToggle(t("积分 Δ"), \.scoreDelta)
                }
                visibilitySection(t("补充信息与外观")) {
                    visibilityToggle(t("最近提交"), \.latestSubmission)
                    visibilityToggle(t("最后数据更新时间"), \.lastUpdated)
                    visibilityToggle(t("数据源状态（完整模式）"), \.feedStatus)
                    visibilityToggle(t("时区标记"), \.timezone)
                    visibilityToggle(t("阶段进度条"), \.phaseProgress)
                    visibilityToggle(t("分割线"), \.divider)
                    visibilityToggle(t("窗口边框"), \.border)
                    visibilityToggle(t("排名卡片背景"), \.metricBackground)
                }
                Text(t("注意：关闭「点击穿透状态」只隐藏 HUD 上的文字，不会关闭真正的点击穿透功能；仍可在设置或菜单栏修改。"))
                    .font(.system(size: 11))
                    .foregroundStyle(palette.textSecondary)
            }
        }
    }
}

// MARK: - AppKit Window & Menu Bar Controller

final class HUDPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

final class CTFApp: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let store = HUDStore()
    var panel: HUDPanel!
    private var hostingView: NSHostingView<HUDView>!
    var settings: NSWindow!
    var statusItem: NSStatusItem!
    var timer: Timer?
    private var restoringWindowPosition = false
    private var adjustItem: NSMenuItem?
    private var clickThroughItem: NSMenuItem?
    private var lockItem: NSMenuItem?
    private var cleanModeItem: NSMenuItem?
    private var layoutItem: NSMenuItem?
    private var resetPositionItem: NSMenuItem?
    private var midnightThemeItem: NSMenuItem?
    private var pearlThemeItem: NSMenuItem?
    private var systemThemeItem: NSMenuItem?
    private var appliedLayout: HUDLayoutMode?

    func applicationDidFinishLaunching(_ note: Notification) {
        NSApp.setActivationPolicy(.accessory)
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert]) { _, _ in }
        hostingView = NSHostingView(rootView: HUDView(store: store))
        let frame = NSRect(x: 0, y: 0, width: 474, height: 276)
        panel = HUDPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
                         backing: .buffered, defer: false)
        panel.contentView = hostingView
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.isMovableByWindowBackground = false  // Dragging is header-only.
        panel.delegate = self
        panel.hidesOnDeactivate = false
        appliedLayout = store.layoutMode
        restoringWindowPosition = true
        updateHUDSize()
        restoreWindowPosition()
        restoringWindowPosition = false
        store.onWindowStateChanged = { [weak self] in self?.applyWindowState() }
        store.onResetWindowPosition = { [weak self] in self?.resetWindowPosition() }
        applyWindowState()
        panel.orderFrontRegardless()
        settings = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 900, height: 720),
                            styleMask: [.titled, .closable, .resizable, .miniaturizable, .fullSizeContentView],
                            backing: .buffered, defer: false)
        // The control center is a persistent window. Closing it must not
        // release the NSWindow while the menu-bar controller still owns it.
        // AppKit's default release-on-close behavior can otherwise leave the
        // next openSettings() call talking to a deallocated window.
        settings.isReleasedWhenClosed = false
        settings.delegate = self
        settings.titlebarAppearsTransparent = true
        settings.titleVisibility = .hidden
        settings.isOpaque = false
        settings.backgroundColor = .clear
        settings.title = L10n.tr("CTF HUD 设置", choice: store.languageChoice)
        settings.contentView = NSHostingView(rootView: SettingsView(store: store))
        applySettingsAppearance()
        settings.center()
        setupMenu()
        store.onLanguageChanged = { [weak self] in
            guard let self = self else { return }
            self.settings.title = L10n.tr("CTF HUD 设置", choice: self.store.languageChoice)
            self.setupMenu()
            self.updateHUDSize()
        }
        timer = Timer.scheduledTimer(timeInterval: 1, target: self,
                                     selector: #selector(tick), userInfo: nil, repeats: true)
        if let timer = timer { RunLoop.main.add(timer, forMode: .common) }
        store.fetchScores(force: true)
    }

    private func applySettingsAppearance() {
        guard settings != nil else { return }
        switch store.themeMode {
        case .midnightSakura:
            settings.appearance = NSAppearance(named: .darkAqua)
        case .pearlSakura:
            settings.appearance = NSAppearance(named: .aqua)
        case .system:
            settings.appearance = nil
        }
    }

    private func menuItem(_ title: String, _ action: Selector) -> NSMenuItem {
        let item = NSMenuItem(title: L10n.tr(title, choice: store.languageChoice), action: action, keyEquivalent: "")
        item.target = self
        return item
    }

    private func setupMenu() {
        // Reuse the one status item when language changes. Allocating a fresh
        // NSStatusItem here on each switch leaks menu-bar items and menus.
        if statusItem == nil {
            statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        }
        statusItem.button?.image = SakuraIconography.makeMenuBarTemplateImage()
        statusItem.button?.imagePosition = .imageLeading
        statusItem.button?.title = " CTF"
        let menu = NSMenu()
        menu.addItem(menuItem("打开比赛控制中心…", #selector(openSettings)))
        menu.addItem(menuItem("打开官方排行榜", #selector(openLeaderboard)))
        menu.addItem(menuItem("刷新排名", #selector(refreshScores)))
        menu.addItem(.separator())
        menu.addItem(menuItem("显示 / 隐藏 HUD", #selector(toggleHUD)))
        layoutItem = menuItem("顶部横幅模式", #selector(toggleLayout))
        menu.addItem(layoutItem!)
        cleanModeItem = menuItem("纯净模式", #selector(toggleCleanMode))
        menu.addItem(cleanModeItem!)
        adjustItem = menuItem("调整悬浮窗位置…", #selector(togglePositionAdjustment))
        menu.addItem(adjustItem!)
        clickThroughItem = menuItem("点击穿透", #selector(toggleClickThrough))
        menu.addItem(clickThroughItem!)
        lockItem = menuItem("锁定位置", #selector(togglePositionLock))
        menu.addItem(lockItem!)
        resetPositionItem = menuItem("位置重置到右上角", #selector(resetWindowPositionAction))
        menu.addItem(resetPositionItem!)
        menu.addItem(.separator())
        midnightThemeItem = menuItem("午夜樱晶", #selector(selectMidnightSakura))
        menu.addItem(midnightThemeItem!)
        pearlThemeItem = menuItem("珠光樱晶", #selector(selectPearlSakura))
        menu.addItem(pearlThemeItem!)
        systemThemeItem = menuItem("跟随系统外观", #selector(selectSystemSakura))
        menu.addItem(systemThemeItem!)
        menu.addItem(.separator())
        menu.addItem(menuItem("退出 CTF HUD", #selector(quit)))
        statusItem.menu = menu
        updateMenuState()
    }

    private func applyWindowState() {
        guard panel != nil else { return }
        panel.ignoresMouseEvents = store.effectiveClickThrough
        // Background and text transparency are independent SwiftUI properties.
        panel.alphaValue = 1.0
        applySettingsAppearance()
        if appliedLayout != store.layoutMode {
            // Preserve positions independently across the two window modes.
            appliedLayout = store.layoutMode
            restoringWindowPosition = true
            updateHUDSize()
            restoreWindowPosition()
            restoringWindowPosition = false
        }
        DispatchQueue.main.async { [weak self] in self?.updateHUDSize() }
        updateMenuState()
    }

    private func updateHUDSize() {
        guard panel != nil, hostingView != nil else { return }
        let desiredWidth: CGFloat
        let height: CGFloat
        if store.layoutMode == .topBar {
            let area = (panel.screen ?? NSScreen.main ?? NSScreen.screens.first)?.visibleFrame
            let available = Double(area?.width ?? 1200)
            desiredWidth = CGFloat(HUDBarSizing.barWidth(available: available,
                                                        fraction: store.topBarWidthFraction))
            if abs(store.renderedBarWidth - desiredWidth) > 0.5 {
                store.renderedBarWidth = desiredWidth
                hostingView.invalidateIntrinsicContentSize()
            }
            // Fixed 42 pt: neither narrow screens nor position adjustment
            // may turn the top bar into a two-row panel.
            height = CGFloat(HUDBarSizing.compactHeight)
        } else {
            desiredWidth = 474
            hostingView.layoutSubtreeIfNeeded()
            let measured = hostingView.fittingSize
            height = ceil(max(96, measured.height))
        }
        let old = panel.frame
        guard abs(old.height - height) > 1 || abs(old.width - desiredWidth) > 1 else { return }
        let wasRestoring = restoringWindowPosition
        restoringWindowPosition = true
        let candidate: NSPoint
        if store.layoutMode == .topBar {
            candidate = NSPoint(x: old.midX - desiredWidth / 2, y: old.maxY - height)
        } else {
            candidate = NSPoint(x: old.minX, y: old.maxY - height)
        }
        let dimensions = NSSize(width: desiredWidth, height: height)
        panel.setFrame(NSRect(origin: safeOrigin(candidate, size: dimensions), size: dimensions),
                       display: true, animate: false)
        restoringWindowPosition = wasRestoring
        if !wasRestoring { persistPanelPosition() }
    }

    private func persistPanelPosition() {
        let origin = WindowOrigin(x: Double(panel.frame.minX), y: Double(panel.frame.minY))
        if store.layoutMode == .topBar { store.topBarOrigin = origin }
        else { store.windowOrigin = origin }
    }

    private func updateMenuState() {
        layoutItem?.state = store.layoutMode == .topBar ? .on : .off
        resetPositionItem?.title = L10n.tr(store.layoutMode == .topBar ?
            "重置到顶部中央" : "位置重置到右上角", choice: store.languageChoice)
        cleanModeItem?.title = L10n.format("纯净模式：{{state}}", choice: store.languageChoice,
                                          values: ["state": L10n.tr(store.cleanMode ? "开启" : "关闭", choice: store.languageChoice)])
        cleanModeItem?.state = store.cleanMode ? .on : .off
        adjustItem?.title = L10n.tr(store.isAdjustingPosition ? "✓ 完成位置调整" : "调整悬浮窗位置…", choice: store.languageChoice)
        clickThroughItem?.title = store.isAdjustingPosition
            ? L10n.format("点击穿透：临时关闭（原设置{{state}}）", choice: store.languageChoice,
                           values: ["state": L10n.tr(store.clickThrough ? "开" : "关", choice: store.languageChoice)])
            : L10n.format("点击穿透：{{state}}", choice: store.languageChoice,
                           values: ["state": L10n.tr(store.clickThrough ? "开启" : "关闭", choice: store.languageChoice)])
        clickThroughItem?.state = store.clickThrough ? .on : .off
        lockItem?.title = store.isAdjustingPosition
            ? L10n.tr("位置锁定：临时解除", choice: store.languageChoice)
            : L10n.format("位置锁定：{{state}}", choice: store.languageChoice,
                           values: ["state": L10n.tr(store.positionLocked ? "开启" : "关闭", choice: store.languageChoice)])
        lockItem?.state = store.positionLocked ? .on : .off
        midnightThemeItem?.state = store.themeMode == .midnightSakura ? .on : .off
        pearlThemeItem?.state = store.themeMode == .pearlSakura ? .on : .off
        systemThemeItem?.state = store.themeMode == .system ? .on : .off
    }

    private func safeOrigin(_ candidate: NSPoint, size: NSSize) -> NSPoint {
        let wanted = NSRect(origin: candidate, size: size)
        let screens = NSScreen.screens
        guard let screen = screens.first(where: {
            $0.visibleFrame.intersection(wanted).width > 80 &&
            $0.visibleFrame.intersection(wanted).height > 40
        }) ?? NSScreen.main ?? screens.first else { return candidate }
        let area = screen.visibleFrame
        return NSPoint(x: max(area.minX, min(candidate.x, area.maxX - size.width)),
                       y: max(area.minY, min(candidate.y, area.maxY - size.height)))
    }

    private func defaultOrigin() -> NSPoint {
        guard let area = (panel.screen ?? NSScreen.main ?? NSScreen.screens.first)?.visibleFrame else {
            return NSPoint(x: 100, y: 100)
        }
        if store.layoutMode == .topBar {
            // NSScreen.visibleFrame excludes the macOS menu bar / Dock and
            // therefore avoids placing the HUD over the menu bar or notch.
            return NSPoint(x: area.midX - panel.frame.width / 2,
                           y: area.maxY - panel.frame.height - 8)
        }
        return NSPoint(x: area.maxX - panel.frame.width - 20,
                       y: area.maxY - panel.frame.height - 20)
    }

    private func restoreWindowPosition() {
        let savedOrigin = store.layoutMode == .topBar ? store.topBarOrigin : store.windowOrigin
        let saved = savedOrigin.map { NSPoint(x: $0.x, y: $0.y) }
        let origin = safeOrigin(saved ?? defaultOrigin(), size: panel.frame.size)
        panel.setFrameOrigin(origin)
    }

    private func resetWindowPosition() {
        restoringWindowPosition = true
        // Clearing just this mode's saved position lets an upgraded app use
        // the top-centre default even if the floating panel was moved before.
        if store.layoutMode == .topBar { store.topBarOrigin = nil }
        else { store.windowOrigin = nil }
        panel.setFrameOrigin(safeOrigin(defaultOrigin(), size: panel.frame.size))
        restoringWindowPosition = false
        persistPanelPosition()
    }

    func windowDidMove(_ notification: Notification) {
        // We are also the control center's delegate. Only a HUD movement
        // should update the saved overlay position.
        guard !restoringWindowPosition,
              let movingWindow = notification.object as? NSWindow,
              movingWindow === panel else { return }
        persistPanelPosition()
    }

    func windowDidChangeScreen(_ notification: Notification) {
        guard let movingWindow = notification.object as? NSWindow,
              movingWindow === panel, store.layoutMode == .topBar else { return }
        DispatchQueue.main.async { [weak self] in self?.updateHUDSize() }
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        guard sender === settings else { return true }
        // Hide rather than close/destroy the SwiftUI hosting window. The same
        // object can be reopened indefinitely from the status-bar menu.
        sender.orderOut(nil)
        return false
    }

    @objc private func tick() {
        store.tick()
        DispatchQueue.main.async { [weak self] in self?.updateHUDSize() }
    }
    @objc private func openSettings() {
        NSApp.activate(ignoringOtherApps: true)
        settings.makeKeyAndOrderFront(nil)
    }
    @objc private func openLeaderboard() { store.openOfficialScoreboard() }
    @objc private func refreshScores() { store.fetchScores(force: true) }
    @objc private func toggleHUD() {
        if panel.isVisible { panel.orderOut(nil); store.isVisible = false }
        else { panel.orderFrontRegardless(); store.isVisible = true }
    }
    @objc private func toggleLayout() {
        store.layoutMode = store.layoutMode == .floating ? .topBar : .floating
    }
    @objc private func toggleCleanMode() { store.cleanMode.toggle() }
    @objc private func toggleClickThrough() { store.clickThrough.toggle() }
    @objc private func togglePositionLock() { store.positionLocked.toggle() }
    @objc private func togglePositionAdjustment() {
        if store.isAdjustingPosition { store.finishPositionAdjustment() }
        else {
            if !panel.isVisible { panel.orderFrontRegardless(); store.isVisible = true }
            store.startPositionAdjustment()
        }
    }
    @objc private func selectMidnightSakura() { store.themeMode = .midnightSakura }
    @objc private func selectPearlSakura() { store.themeMode = .pearlSakura }
    @objc private func selectSystemSakura() { store.themeMode = .system }
    @objc private func resetWindowPositionAction() { resetWindowPosition() }
    @objc private func quit() { NSApp.terminate(nil) }
}

let app = NSApplication.shared
let delegate = CTFApp()
app.delegate = delegate
app.run()
