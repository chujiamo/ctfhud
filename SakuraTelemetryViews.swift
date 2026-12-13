import Charts
import SwiftUI

// MARK: - Horological Phase Progress Filament

struct SakuraPhaseFilament: View {
    let progress: Double
    let palette: SakuraPalette
    var inkOpacity: Double = 1.0
    var height: CGFloat = 3.0

    var body: some View {
        let clamped = min(1.0, max(0.0, progress))
        GeometryReader { geo in
            let w = max(1, geo.size.width)
            let fillW = max(height, w * CGFloat(clamped))
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(palette.roseGoldAccent.opacity(0.18 * inkOpacity))
                    .frame(height: height)
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [
                                palette.roseGoldAccent.opacity(0.85 * inkOpacity),
                                palette.chartPrimaryLine.opacity(0.95 * inkOpacity)
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: fillW, height: height)
                Circle()
                    .fill(palette.isDark ? palette.champagneRose : palette.sakuraHighlight)
                    .frame(width: height + 3.5, height: height + 3.5)
                    .overlay(
                        Circle()
                            .strokeBorder(palette.canvasBase.opacity(0.75), lineWidth: 1)
                    )
                    .offset(x: max(0, min(w - (height + 3.5), fillW - (height + 3.5) * 0.5)))
                    .opacity(inkOpacity)
            }
            .frame(height: height + 4)
        }
        .frame(height: height + 4)
        .accessibilityLabel(String(format: "%.0f%%", clamped * 100))
    }
}

// MARK: - Esports Data Visualization Card (Swift Charts)

enum SakuraChartMode: String, CaseIterable, Identifiable {
    case trajectory
    case standingsField
    case dynamicDecay

    var id: String { rawValue }

    var titleKey: String {
        switch self {
        case .trajectory: return "积分轨迹"
        case .standingsField: return "赛场分差"
        case .dynamicDecay: return "动态衰减"
        }
    }

    var iconName: String {
        switch self {
        case .trajectory: return "chart.xyaxis.line"
        case .standingsField: return "chart.bar.xaxis"
        case .dynamicDecay: return "waveform.path.ecg"
        }
    }
}

private struct DecayCurveSample: Identifiable {
    let solves: Int
    let points: Double
    var id: Int { solves }
}

private struct FieldBarEntry: Identifiable {
    let id: String
    let displayLabel: String
    let rank: Int
    let score: Double
    let isUserTeam: Bool
}

struct SakuraTelemetryChartCard: View {
    let palette: SakuraPalette
    let languageChoice: String
    let timeZoneID: String
    let scoreHistory: [ScoreHistoryPoint]
    let standings: [ScoreboardTeam]
    let hasLiveScoreboard: Bool
    @Binding var selectedMode: SakuraChartMode

    @State private var hoveredDecaySolves: Int? = nil
    @State private var hoveredTimestamp: Date? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private func t(_ key: String) -> String { L10n.tr(key, choice: languageChoice) }

    private var decaySamples: [DecayCurveSample] {
        (1...48).map { x in
            DecayCurveSample(solves: x, points: ClockCore.achievementPoints(maxPoints: 500, solves: x))
        }
    }

    private var fieldEntries: [FieldBarEntry] {
        let valid = standings.filter { $0.score != nil }
        guard !valid.isEmpty else { return [] }
        let slice: [ScoreboardTeam]
        if valid.count <= 8 {
            slice = valid
        } else if let idx = valid.firstIndex(where: { $0.isUserTeam }) {
            let start = max(0, min(idx - 3, valid.count - 8))
            slice = Array(valid[start..<min(valid.count, start + 8)])
        } else {
            slice = Array(valid.prefix(8))
        }
        return slice.enumerated().map { offset, team in
            let r = team.rank ?? (offset + 1)
            let short = team.name.count > 16 ? String(team.name.prefix(15)) + "…" : team.name
            return FieldBarEntry(
                id: "\(r)-\(team.stableID)",
                displayLabel: "#\(r) \(short)",
                rank: r,
                score: team.score ?? 0,
                isUserTeam: team.isUserTeam
            )
        }
    }

    private var rivalSeriesKeys: [String] {
        var seen: [String] = []
        for pt in scoreHistory where !pt.isUserTeam {
            if !seen.contains(pt.seriesKey) { seen.append(pt.seriesKey) }
        }
        return Array(seen.prefix(3))
    }

    private func rivalColor(for index: Int) -> Color {
        switch index % 3 {
        case 0: return palette.chartRivalOne
        case 1: return palette.chartRivalTwo
        default: return palette.chartRivalThree
        }
    }

    var body: some View {
        SakuraSectionCard(palette: palette, cornerRadius: 16, padding: 16) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .center, spacing: 10) {
                    Image(systemName: selectedMode.iconName)
                        .font(.system(size: 13.5, weight: .light))
                        .foregroundStyle(palette.roseGoldInk)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(t("数据遥测与评分曲线"))
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(palette.textPrimary)
                        Text(subtitleText)
                            .font(.system(size: 11))
                            .foregroundStyle(palette.textSecondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 8)
                    modeSwitcher
                }

                Group {
                    switch selectedMode {
                    case .trajectory:
                        trajectoryChartView
                    case .standingsField:
                        standingsFieldChartView
                    case .dynamicDecay:
                        dynamicDecayChartView
                    }
                }
                .animation(reduceMotion ? .none : .timingCurve(0.22, 1.0, 0.36, 1.0, duration: 0.42), value: selectedMode)
            }
        }
    }

    private var subtitleText: String {
        switch selectedMode {
        case .trajectory:
            return t("基于真实同步快照的阶梯积分走势，不篡改或伪造赛况")
        case .standingsField:
            return t("当前实时榜单相邻队伍积分对比，零点基线严格等比")
        case .dynamicDecay:
            return t("HKCERT 2026 动态计分模型（M = 500）随解出队伍数衰减")
        }
    }

    private var modeSwitcher: some View {
        HStack(spacing: 3) {
            ForEach(SakuraChartMode.allCases) { mode in
                let active = selectedMode == mode
                Button {
                    withAnimation(reduceMotion ? .none : .spring(response: 0.32, dampingFraction: 0.84)) {
                        selectedMode = mode
                    }
                } label: {
                    Text(t(mode.titleKey))
                        .font(.system(size: 11, weight: active ? .semibold : .medium))
                        .foregroundStyle(active ? palette.sakuraHighlight : palette.textSecondary)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4.5)
                        .background(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(active ? palette.controlSelectedFill : .clear)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .strokeBorder(active ? palette.userTeamBorder.opacity(0.85) : .clear, lineWidth: 0.85)
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(palette.fieldFill)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(palette.containerBorder, lineWidth: 0.8)
        )
    }

    @ViewBuilder
    private var trajectoryChartView: some View {
        let userPoints = scoreHistory.filter { $0.isUserTeam }.sorted { $0.timestamp < $1.timestamp }
        if userPoints.isEmpty {
            emptyChartPlaceholder(
                icon: "chart.xyaxis.line",
                title: t("等待实时榜单快照"),
                detail: t("接入公开排行榜并完成同步后，将自动记录本队与相邻竞争对手的真实积分曲线。"),
                actionTitle: t("查看动态衰减曲线")
            ) {
                selectedMode = .dynamicDecay
            }
        } else {
            let allScores = scoreHistory.map(\.score)
            let minVal = max(0, (allScores.min() ?? 0) * 0.92)
            let maxVal = max((allScores.max() ?? 100) * 1.06, minVal + 25)
            let rivals = rivalSeriesKeys

            VStack(alignment: .leading, spacing: 10) {
                Chart {
                    // Competing reference teams first (restrained secondary tones + dashed line)
                    ForEach(Array(rivals.enumerated()), id: \.element) { idx, key in
                        let pts = scoreHistory.filter { !$0.isUserTeam && $0.seriesKey == key }.sorted { $0.timestamp < $1.timestamp }
                        let color = rivalColor(for: idx)
                        ForEach(pts) { pt in
                            LineMark(
                                x: .value("Time", pt.timestamp),
                                y: .value("Score", pt.score),
                                series: .value("Team", pt.teamName)
                            )
                            .interpolationMethod(.stepEnd)
                            .foregroundStyle(color.opacity(0.86))
                            .lineStyle(StrokeStyle(lineWidth: 1.3, dash: [4, 3]))

                            PointMark(
                                x: .value("Time", pt.timestamp),
                                y: .value("Score", pt.score)
                            )
                            .symbol(.diamond)
                            .symbolSize(22)
                            .foregroundStyle(color.opacity(0.9))
                        }
                    }

                    // User's team primary Sakura Pink & Rose Gold series
                    ForEach(userPoints) { pt in
                        AreaMark(
                            x: .value("Time", pt.timestamp),
                            yStart: .value("Base", minVal),
                            yEnd: .value("Score", pt.score)
                        )
                        .interpolationMethod(.stepEnd)
                        .foregroundStyle(
                            LinearGradient(
                                colors: [palette.chartPrimaryAreaTop, palette.chartPrimaryAreaBottom],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )

                        LineMark(
                            x: .value("Time", pt.timestamp),
                            y: .value("Score", pt.score),
                            series: .value("Team", pt.teamName)
                        )
                        .interpolationMethod(.stepEnd)
                        .foregroundStyle(palette.chartPrimaryLine)
                        .lineStyle(StrokeStyle(lineWidth: 2.3, lineCap: .round, lineJoin: .round))

                        PointMark(
                            x: .value("Time", pt.timestamp),
                            y: .value("Score", pt.score)
                        )
                        .symbol(.circle)
                        .symbolSize(34)
                        .foregroundStyle(palette.chartPrimaryLine)
                    }

                    if let hoveredTime = hoveredTimestamp,
                       let nearest = userPoints.min(by: { abs($0.timestamp.timeIntervalSince(hoveredTime)) < abs($1.timestamp.timeIntervalSince(hoveredTime)) }) {
                        RuleMark(x: .value("Selected", nearest.timestamp))
                            .foregroundStyle(palette.roseGoldAccent.opacity(0.55))
                            .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                            .annotation(position: .top, alignment: .center, spacing: 4) {
                                chartReadoutBadge(
                                    primary: String(format: "%.2f", nearest.score),
                                    secondary: ClockCore.format(nearest.timestamp, "HH:mm:ss", zone: timeZoneID)
                                )
                            }
                    }
                }
                .chartYScale(domain: minVal...maxVal)
                .chartXAxis {
                    AxisMarks(values: .automatic(desiredCount: 5)) { value in
                        AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                            .foregroundStyle(palette.chartGridLine)
                        AxisValueLabel {
                            if let date = value.as(Date.self) {
                                Text(ClockCore.format(date, "HH:mm", zone: timeZoneID))
                                    .font(.system(size: 10, weight: .medium))
                                    .monospacedDigit()
                                    .foregroundStyle(palette.textTertiary)
                            }
                        }
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { value in
                        AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                            .foregroundStyle(palette.chartGridLine)
                        AxisValueLabel {
                            if let score = value.as(Double.self) {
                                Text(String(format: "%.0f", score))
                                    .font(.system(size: 10, weight: .medium))
                                    .monospacedDigit()
                                    .foregroundStyle(palette.textTertiary)
                            }
                        }
                    }
                }
                .chartLegend(.hidden)
                .chartOverlay { proxy in
                    GeometryReader { geo in
                        Rectangle()
                            .fill(.clear)
                            .contentShape(Rectangle())
                            .onContinuousHover(coordinateSpace: .local) { phase in
                                switch phase {
                                case .active(let location):
                                    let origin = geo[proxy.plotAreaFrame].origin
                                    let x = location.x - origin.x
                                    if let date: Date = proxy.value(atX: x) {
                                        hoveredTimestamp = date
                                    }
                                case .ended:
                                    hoveredTimestamp = nil
                                }
                            }
                    }
                }
                .frame(height: 184)
                .accessibilityElement(children: .contain)
                .accessibilityLabel(t("积分轨迹"))

                // Accessible non-color-only legend
                HStack(spacing: 14) {
                    if let userName = userPoints.last?.teamName {
                        legendItem(name: userName, color: palette.chartPrimaryLine, dashed: false, isPrimary: true)
                    }
                    ForEach(Array(rivals.enumerated()), id: \.element) { idx, key in
                        if let name = scoreHistory.last(where: { $0.seriesKey == key })?.teamName {
                            legendItem(name: name, color: rivalColor(for: idx), dashed: true, isPrimary: false)
                        }
                    }
                    Spacer(minLength: 0)
                    if userPoints.count == 1 {
                        Text(t("已采集基准点，下次刷新后连线"))
                            .font(.system(size: 10))
                            .foregroundStyle(palette.textTertiary)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var standingsFieldChartView: some View {
        let entries = fieldEntries
        if entries.isEmpty {
            emptyChartPlaceholder(
                icon: "chart.bar.xaxis",
                title: t("暂无实时赛场分差"),
                detail: t("启用公开排行榜同步后，此处展示相邻竞争队伍的精确分差对比。"),
                actionTitle: t("查看动态衰减曲线")
            ) {
                selectedMode = .dynamicDecay
            }
        } else {
            let topScore = max(entries.map(\.score).max() ?? 100, 10)
            Chart(entries) { entry in
                BarMark(
                    x: .value("Score", entry.score),
                    y: .value("Team", entry.displayLabel),
                    height: .fixed(13)
                )
                .cornerRadius(4)
                .foregroundStyle(
                    entry.isUserTeam
                        ? LinearGradient(
                            colors: [palette.roseGoldAccent, palette.chartPrimaryLine],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                        : LinearGradient(
                            colors: [palette.chartRivalOne.opacity(0.45), palette.chartRivalOne.opacity(0.78)],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                )
                .annotation(position: .trailing, alignment: .leading, spacing: 7) {
                    Text(String(format: "%.1f", entry.score))
                        .font(.system(size: 10.5, weight: entry.isUserTeam ? .semibold : .medium))
                        .monospacedDigit()
                        .foregroundStyle(entry.isUserTeam ? palette.sakuraHighlight : palette.textSecondary)
                }
            }
            .chartXScale(domain: 0...(topScore * 1.18))
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 4)) { value in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                        .foregroundStyle(palette.chartGridLine)
                    AxisValueLabel {
                        if let score = value.as(Double.self) {
                            Text(String(format: "%.0f", score))
                                .font(.system(size: 10, weight: .medium))
                                .monospacedDigit()
                                .foregroundStyle(palette.textTertiary)
                        }
                    }
                }
            }
            .chartYAxis {
                AxisMarks(preset: .aligned, position: .leading) { value in
                    AxisValueLabel(centered: true) {
                        if let label = value.as(String.self) {
                            let isUser = entries.first(where: { $0.displayLabel == label })?.isUserTeam ?? false
                            Text(label)
                                .font(.system(size: 11, weight: isUser ? .semibold : .medium))
                                .monospacedDigit()
                                .foregroundStyle(isUser ? palette.sakuraHighlight : palette.textSecondary)
                                .lineLimit(1)
                                .frame(width: 132, alignment: .trailing)
                                .padding(.trailing, 6)
                        }
                    }
                }
            }
            .frame(height: max(188, CGFloat(entries.count) * 28 + 24))
            .accessibilityElement(children: .contain)
            .accessibilityLabel(t("赛场分差"))
        }
    }

    private var dynamicDecayChartView: some View {
        let samples = decaySamples
        let milestones = [1, 10, 20, 35, 48]
        return VStack(alignment: .leading, spacing: 10) {
            Chart {
                ForEach(samples) { sample in
                    AreaMark(
                        x: .value("Solves", sample.solves),
                        yStart: .value("Min", 0),
                        yEnd: .value("Points", sample.points)
                    )
                    .interpolationMethod(.monotone)
                    .foregroundStyle(
                        LinearGradient(
                            colors: [palette.chartPrimaryAreaTop, palette.chartPrimaryAreaBottom],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )

                    LineMark(
                        x: .value("Solves", sample.solves),
                        y: .value("Points", sample.points)
                    )
                    .interpolationMethod(.monotone)
                    .foregroundStyle(
                        LinearGradient(
                            colors: [palette.chartPrimaryLine, palette.roseGoldAccent],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .lineStyle(StrokeStyle(lineWidth: 2.2, lineCap: .round))
                }

                ForEach(samples.filter { milestones.contains($0.solves) }) { sample in
                    PointMark(
                        x: .value("Solves", sample.solves),
                        y: .value("Points", sample.points)
                    )
                    .symbolSize(28)
                    .foregroundStyle(palette.chartPrimaryLine)
                }

                if let activeSolves = hoveredDecaySolves,
                   let match = samples.first(where: { $0.solves == activeSolves }) {
                    RuleMark(x: .value("Hovered", match.solves))
                        .foregroundStyle(palette.roseGoldAccent.opacity(0.65))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                        .annotation(position: .top, alignment: .center, spacing: 4) {
                            chartReadoutBadge(
                                primary: String(format: "%.2f pts", match.points),
                                secondary: L10n.format("{{count}} 队解出", choice: languageChoice, values: ["count": "\(match.solves)"])
                            )
                        }
                }
            }
            .chartXScale(domain: 1...48)
            .chartYScale(domain: 0...530)
            .chartXAxis {
                AxisMarks(values: [1, 10, 20, 30, 40, 48]) { value in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                        .foregroundStyle(palette.chartGridLine)
                    AxisValueLabel {
                        if let x = value.as(Int.self) {
                            Text("\(x)")
                                .font(.system(size: 10, weight: .medium))
                                .monospacedDigit()
                                .foregroundStyle(palette.textTertiary)
                        }
                    }
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading, values: [0, 100, 200, 300, 400, 500]) { value in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                        .foregroundStyle(palette.chartGridLine)
                    AxisValueLabel {
                        if let pts = value.as(Int.self) {
                            Text("\(pts)")
                                .font(.system(size: 10, weight: .medium))
                                .monospacedDigit()
                                .foregroundStyle(palette.textTertiary)
                        }
                    }
                }
            }
            .chartOverlay { proxy in
                GeometryReader { geo in
                    Rectangle()
                        .fill(.clear)
                        .contentShape(Rectangle())
                        .onContinuousHover(coordinateSpace: .local) { phase in
                            switch phase {
                            case .active(let location):
                                let origin = geo[proxy.plotAreaFrame].origin
                                let x = location.x - origin.x
                                if let val: Int = proxy.value(atX: x) {
                                    hoveredDecaySolves = min(48, max(1, val))
                                }
                            case .ended:
                                hoveredDecaySolves = nil
                            }
                        }
                }
            }
            .frame(height: 184)
            .accessibilityElement(children: .contain)
            .accessibilityLabel(t("动态衰减"))

            HStack(spacing: 16) {
                decayStatChip(label: t("一血满分"), value: "500.00")
                decayStatChip(label: "10 Solves", value: String(format: "%.2f", ClockCore.achievementPoints(maxPoints: 500, solves: 10)))
                decayStatChip(label: "25 Solves", value: String(format: "%.2f", ClockCore.achievementPoints(maxPoints: 500, solves: 25)))
                decayStatChip(label: t("保底分值"), value: "50.00")
                Spacer(minLength: 0)
            }
        }
    }

    private func decayStatChip(label: String, value: String) -> some View {
        HStack(spacing: 5) {
            Text(label)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(palette.textTertiary)
            Text(value)
                .font(.system(size: 10.5, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(palette.textPrimary)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(palette.metricWellFill)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .strokeBorder(palette.metricWellBorder, lineWidth: 0.75)
        )
    }

    private func chartReadoutBadge(primary: String, secondary: String) -> some View {
        VStack(spacing: 1) {
            Text(primary)
                .font(.system(size: 10.5, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(palette.textPrimary)
            Text(secondary)
                .font(.system(size: 9.5, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(palette.textSecondary)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(palette.modalFill)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .strokeBorder(palette.userTeamBorder, lineWidth: 0.85)
        )
    }

    private func legendItem(name: String, color: Color, dashed: Bool, isPrimary: Bool) -> some View {
        HStack(spacing: 5) {
            if dashed {
                Rectangle()
                    .stroke(style: StrokeStyle(lineWidth: 1.5, dash: [3, 2]))
                    .foregroundStyle(color)
                    .frame(width: 14, height: 1.5)
            } else {
                Capsule()
                    .fill(color)
                    .frame(width: 14, height: 2.5)
            }
            Text(name)
                .font(.system(size: 10.5, weight: isPrimary ? .semibold : .regular))
                .foregroundStyle(isPrimary ? palette.textPrimary : palette.textSecondary)
                .lineLimit(1)
        }
    }

    private func emptyChartPlaceholder(icon: String, title: String, detail: String, actionTitle: String, action: @escaping () -> Void) -> some View {
        VStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 20, weight: .ultraLight))
                .foregroundStyle(palette.roseGoldInk)
            Text(title)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(palette.textPrimary)
            Text(detail)
                .font(.system(size: 11))
                .foregroundStyle(palette.textSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)
            Button(actionTitle, action: action)
                .buttonStyle(SakuraGlassButtonStyle(palette: palette, isCompact: true))
                .padding(.top, 2)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 176)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(palette.metricWellFill.opacity(0.65))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(palette.metricWellBorder, lineWidth: 0.8)
        )
    }
}

// MARK: - Live Esports Standings Card (Physical Spring Movement & Translucent Pink Team Highlight)

struct SakuraLiveLeaderboardCard: View {
    let palette: SakuraPalette
    let languageChoice: String
    let standings: [ScoreboardTeam]
    let overtakeToken: Int
    var forceOvertakeHighlight: Bool = false
    let onConfigureFeed: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private func t(_ key: String) -> String { L10n.tr(key, choice: languageChoice) }

    var body: some View {
        SakuraSectionCard(
            title: t("实时积分榜"),
            subtitle: standings.isEmpty
                ? t("接入公开排行榜后自动展示前排与相邻竞争队伍")
                : L10n.format("展示 {{count}} 支真实队伍 · 本队以半透樱晶材质标示", choice: languageChoice, values: ["count": "\(standings.count)"]),
            icon: "list.number",
            palette: palette,
            cornerRadius: 16,
            padding: 16
        ) {
            if standings.isEmpty {
                HStack(spacing: 14) {
                    Image(systemName: "antenna.radiowaves.left.and.right")
                        .font(.system(size: 20, weight: .ultraLight))
                        .foregroundStyle(palette.roseGoldInk)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(t("尚未同步排行榜数据"))
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(palette.textPrimary)
                        Text(t("在「榜单与提交」中配置 HKCTF2026、CTFd 或 Custom JSON 公开端点即可查看实时排位。"))
                            .font(.system(size: 11))
                            .foregroundStyle(palette.textSecondary)
                    }
                    Spacer(minLength: 8)
                    Button(t("前往配置"), action: onConfigureFeed)
                        .buttonStyle(SakuraGlassButtonStyle(palette: palette, isCompact: true))
                }
                .padding(14)
                .background(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(palette.metricWellFill.opacity(0.65))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .strokeBorder(palette.metricWellBorder, lineWidth: 0.8)
                )
            } else {
                VStack(spacing: 5) {
                    // Column headers
                    HStack(spacing: 10) {
                        Text(t("名次"))
                            .frame(width: 48, alignment: .leading)
                        Text(t("队伍"))
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text(t("组别"))
                            .frame(width: 72, alignment: .center)
                        Text(t("积分"))
                            .frame(width: 96, alignment: .trailing)
                    }
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(0.6)
                    .foregroundStyle(palette.textTertiary)
                    .padding(.horizontal, 12)
                    .padding(.bottom, 2)

                    SakuraHairlineDivider(palette: palette)

                    VStack(spacing: 4) {
                        ForEach(Array(standings.enumerated()), id: \.element.stableID) { idx, team in
                            leaderboardRow(team: team, fallbackRank: idx + 1)
                        }
                    }
                    .animation(
                        reduceMotion ? .none : .spring(response: 0.52, dampingFraction: 0.84),
                        value: standings.map(\.stableID)
                    )
                }
            }
        }
    }

    private func leaderboardRow(team: ScoreboardTeam, fallbackRank: Int) -> some View {
        let rankValue = team.rank ?? fallbackRank
        let rowShape = RoundedRectangle(cornerRadius: 9, style: .continuous)

        return HStack(spacing: 10) {
            HStack(spacing: 4) {
                Text("#\(rankValue)")
                    .font(.system(size: 12, weight: team.isUserTeam || rankValue <= 3 ? .semibold : .medium))
                    .monospacedDigit()
                    .foregroundStyle(
                        team.isUserTeam ? palette.sakuraHighlight :
                        rankValue <= 3 ? palette.roseGoldInk : palette.textSecondary
                    )
            }
            .frame(width: 48, alignment: .leading)

            HStack(spacing: 7) {
                Text(team.name)
                    .font(.system(size: 12, weight: team.isUserTeam ? .semibold : .regular))
                    .foregroundStyle(palette.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                if team.isUserTeam {
                    Text(t("本队"))
                        .font(.system(size: 9.5, weight: .semibold))
                        .tracking(0.5)
                        .foregroundStyle(palette.sakuraHighlight)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(palette.userTeamTint)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .strokeBorder(palette.userTeamBorder, lineWidth: 0.75)
                        )
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Group {
                if let category = team.category, !category.isEmpty {
                    Text(category)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(palette.textSecondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(palette.metricWellFill)
                        )
                        .lineLimit(1)
                } else {
                    Text("—")
                        .font(.system(size: 10.5))
                        .foregroundStyle(palette.textTertiary)
                }
            }
            .frame(width: 72, alignment: .center)

            Text(team.score.map { String(format: "%.2f", $0) } ?? "—")
                .font(.system(size: 12.5, weight: team.isUserTeam ? .semibold : .medium))
                .monospacedDigit()
                .foregroundStyle(team.isUserTeam ? palette.sakuraHighlight : palette.textPrimary)
                .frame(width: 96, alignment: .trailing)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, team.isUserTeam ? 8.5 : 6.5)
        .background {
            if team.isUserTeam {
                // Distinctive translucent sakura-pink glass material (never harsh solid pink)
                ZStack {
                    rowShape.fill(palette.userTeamBase)
                    rowShape.fill(palette.userTeamTint)
                    rowShape.fill(
                        LinearGradient(
                            colors: [palette.internalSheenTop.opacity(0.9), .clear],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                }
            } else {
                rowShape.fill(palette.metricWellFill.opacity(0.32))
            }
        }
        .overlay {
            if team.isUserTeam {
                ZStack {
                    rowShape.strokeBorder(
                        LinearGradient(
                            colors: [palette.specularBright.opacity(0.65), palette.userTeamBorder, palette.roseGoldAccent.opacity(0.35)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1.0
                    )
                    SakuraOvertakeOverlay(
                        palette: palette,
                        cornerRadius: 9,
                        trigger: overtakeToken,
                        forceActive: forceOvertakeHighlight
                    )
                }
            } else {
                rowShape.strokeBorder(palette.containerBorder.opacity(0.35), lineWidth: 0.6)
            }
        }
    }
}
