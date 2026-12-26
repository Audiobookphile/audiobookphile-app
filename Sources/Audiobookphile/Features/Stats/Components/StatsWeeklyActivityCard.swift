//
//  StatsWeeklyActivityCard.swift
//  Audiobookphile
//
//  "Last 7 Days Activity" bar chart card for the "My Listening" tab.
//  Compatible with Swift 6.3 and Skip.
//

import SwiftUI

/// Weekly listening bar chart card on the "My Listening" tab.
struct StatsWeeklyActivityCard: View {
    let weeklyActivity: [StatsView.DayActivity]

    var body: some View {
        let maxMinutes = max(weeklyActivity.map(\.minutes).max() ?? 60, 60)
        let totalWeekMinutes = weeklyActivity.map(\.minutes).reduce(0, +)
        let averageDailyMinutes = totalWeekMinutes / 7

        return VStack(alignment: .leading, spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Last 7 Days Activity")
                        .font(.headline)
                        .foregroundStyle(.primary)
                    Text("\(totalWeekMinutes / 60)h \(totalWeekMinutes % 60)m total • ~\(averageDailyMinutes)m / day")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Image(systemName: "calendar")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            // Bars
            HStack(alignment: .bottom, spacing: 12) {
                ForEach(weeklyActivity) { day in
                    VStack(spacing: 6) {
                        // Minutes callout
                        if day.minutes > 0 {
                            Text("\(day.minutes)m")
                                .font(.system(size: 9, weight: .bold, design: .rounded))
                                .foregroundStyle(day.isToday ? Color.appPrimary : .secondary)
                        } else {
                            Text("-")
                                .font(.system(size: 9))
                                .foregroundStyle(.tertiary)
                        }

                        // Bar
                        let barHeight = max(CGFloat(day.minutes) / CGFloat(maxMinutes) * 90, 6)
                        RoundedRectangle(cornerRadius: 6)
                            .fill(
                                day.isToday ?
                                    LinearGradient(colors: [.appPrimary, .appAccent], startPoint: .top, endPoint: .bottom) :
                                    LinearGradient(colors: [Color.appPrimary.opacity(day.minutes > 0 ? 0.75 : 0.2), Color.appPrimary.opacity(day.minutes > 0 ? 0.45 : 0.1)], startPoint: .top, endPoint: .bottom)
                            )
                            .frame(height: barHeight)

                        // Weekday label
                        Text(day.weekday)
                            .font(.caption2.weight(day.isToday ? .bold : .regular))
                            .foregroundStyle(day.isToday ? Color.appPrimary : .secondary)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 130)
            .padding(.top, 4)
        }
        .padding(18)
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .overlay(
            RoundedRectangle(cornerRadius: 20)
                .strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
        )
    }
}
