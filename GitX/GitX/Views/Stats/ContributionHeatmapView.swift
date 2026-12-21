import SwiftUI

struct ContributionHeatmapView: View {
    let weeks: [HeatmapWeek]
    var compact: Bool = false
    var onSelectDay: ((DailyContribution) -> Void)? = nil

    @Environment(\.colorScheme) private var scheme
    @State private var hoveredDay: DailyContribution?
    @State private var selectedDayId: String?

    private var cellSize: CGFloat { compact ? 11 : 13.5 }
    private var spacing: CGFloat { compact ? 3 : 3.5 }
    private let weekdayLabels = ["日", "", "二", "", "四", "", "六"]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 4) {
                    // Month headers
                    HStack(spacing: spacing) {
                        Spacer().frame(width: 20)
                        ForEach(weeks) { week in
                            ZStack(alignment: .leading) {
                                Color.clear.frame(width: cellSize, height: 14)
                                if let label = week.monthLabel {
                                    Text(label)
                                        .font(.system(size: 9.5, weight: .medium))
                                        .foregroundStyle(.secondary)
                                        .fixedSize()
                                }
                            }
                        }
                    }

                    // 7 x 53 heatmap grid
                    HStack(alignment: .top, spacing: spacing) {
                        VStack(spacing: spacing) {
                            ForEach(0..<7, id: \.self) { dayIdx in
                                Text(weekdayLabels[dayIdx])
                                    .font(.system(size: 9, weight: .medium))
                                    .foregroundStyle(.tertiary)
                                    .frame(width: 18, height: cellSize, alignment: .trailing)
                            }
                        }
                        .padding(.trailing, 2)

                        ForEach(weeks) { week in
                            VStack(spacing: spacing) {
                                ForEach(0..<7, id: \.self) { dayIdx in
                                    if let day = week.days[safe: dayIdx] ?? nil {
                                        let isHovered = hoveredDay?.id == day.id
                                        let isSelected = selectedDayId == day.id
                                        RoundedRectangle(cornerRadius: compact ? 2.5 : 3.2, style: .continuous)
                                            .fill(GitXTheme.heatmapColor(level: day.intensityLevel, scheme: scheme))
                                            .frame(width: cellSize, height: cellSize)
                                            .overlay {
                                                if isHovered || isSelected {
                                                    RoundedRectangle(cornerRadius: compact ? 2.5 : 3.2, style: .continuous)
                                                        .strokeBorder(Color.primary.opacity(0.65), lineWidth: 1.2)
                                                }
                                            }
                                            .onHover { hovering in
                                                hoveredDay = hovering ? day : (hoveredDay?.id == day.id ? nil : hoveredDay)
                                            }
                                            .onTapGesture {
                                                selectedDayId = day.id
                                                onSelectDay?(day)
                                            }
                                    } else {
                                        Color.clear.frame(width: cellSize, height: cellSize)
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(.vertical, 2)
            }

            // Footer: Live hover detail + intensity legend
            HStack(spacing: 12) {
                if let hoveredDay {
                    HStack(spacing: 6) {
                        Text(DateDisplay.fullDateString(from: hoveredDay.date))
                            .font(.system(size: 11, weight: .semibold))
                        Text("· \(hoveredDay.count) 次提交")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(hoveredDay.count > 0 ? Color(hex: 0x1E8E62) : .secondary)
                        if !hoveredDay.repoBreakdown.isEmpty {
                            let summary = hoveredDay.repoBreakdown
                                .sorted { $0.value > $1.value }
                                .prefix(3)
                                .map { "\($0.key) \($0.value)" }
                                .joined(separator: " / ")
                            Text("(\(summary))")
                                .font(.system(size: 10.5))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                } else {
                    Text(compact ? "悬停格子查看当日各仓库提交分布" : "悬停查看详情，点击任意日期可查看当日仓库明细")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.tertiary)
                }

                Spacer()

                HStack(spacing: 4) {
                    Text("少")
                        .font(.system(size: 9.5))
                        .foregroundStyle(.tertiary)
                    ForEach(0...4, id: \.self) { level in
                        RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                            .fill(GitXTheme.heatmapColor(level: level, scheme: scheme))
                            .frame(width: 10, height: 10)
                    }
                    Text("多")
                        .font(.system(size: 9.5))
                        .foregroundStyle(.tertiary)
                }
            }
        }
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
