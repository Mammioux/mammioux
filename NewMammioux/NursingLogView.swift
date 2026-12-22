//
//  NursingLogView.swift
//  NewMammioux
//
//  Created by Teresa Van Dusen on 8/28/20.
//

import CoreData
import SwiftUI

struct NursingLogView: View {
    @Environment(\.managedObjectContext) private var viewContext
    @Environment(UserSettings.self) private var settings

    @FetchRequest(
        sortDescriptors: [SortDescriptor(\NursingEvent.timestamp, order: .forward)],
        animation: .default
    )
    private var events: FetchedResults<NursingEvent>

    /// Feeding sessions, newest first.
    private var sessions: [FeedingSummary] {
        FeedingSessionBuilder.sessions(from: events.map(\.record)).reversed()
    }

    var body: some View {
        let sessions = sessions

        NavigationStack {
            Group {
                if sessions.isEmpty {
                    ContentUnavailableView(
                        "No Feedings Yet",
                        systemImage: "list.bullet.clipboard",
                        description: Text("Tap a side or the bottle to start logging a feeding.")
                    )
                } else {
                    List {
                        ForEach(days(sessions), id: \.date) { day in
                            Section {
                                ForEach(day.sessions) { session in
                                    FeedingSessionRow(session: session, unit: settings.bottleUnit)
                                }
                                .onDelete { offsets in
                                    delete(offsets.map { day.sessions[$0] })
                                }
                            } header: {
                                Text(dayTitle(day.date))
                            } footer: {
                                Text(dayFooter(day.sessions))
                            }
                        }
                    }
                }
            }
            .navigationTitle("Feeding Log")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    NavigationLink {
                        UserSettingsView()
                    } label: {
                        Label("Settings", systemImage: "gear")
                    }
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    let export = FeedingLogExport(sessions: sessions, unit: settings.bottleUnit, babyName: settings.babyName)
                    ShareLink(item: export, preview: SharePreview(export.title)) {
                        Label("Share Log", systemImage: "square.and.arrow.up")
                    }
                    .disabled(sessions.isEmpty)

                    NavigationLink {
                        InfoWebView()
                    } label: {
                        Label("Feeding Guidelines", systemImage: "info.circle")
                    }
                }
            }
        }
    }

    // MARK: - Grouping

    private struct Day {
        var date: Date
        var sessions: [FeedingSummary]
    }

    private func days(_ sessions: [FeedingSummary]) -> [Day] {
        let calendar = Calendar.current
        let grouped = Dictionary(grouping: sessions) { calendar.startOfDay(for: $0.start) }
        return grouped
            .map { Day(date: $0.key, sessions: $0.value) }
            .sorted { $0.date > $1.date }
    }

    private func dayTitle(_ date: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) { return String(localized: "Today") }
        if calendar.isDateInYesterday(date) { return String(localized: "Yesterday") }
        return date.formatted(.dateTime.weekday(.wide).month().day())
    }

    private func dayFooter(_ sessions: [FeedingSummary]) -> String {
        var parts = [String(localized: "\(sessions.count) feedings")]
        let bottleTotal = sessions.reduce(0) { $0 + $1.bottleML }
        if bottleTotal > 0 {
            parts.append(String(localized: "\(settings.bottleUnit.format(milliliters: bottleTotal)) from bottles"))
        }
        return parts.joined(separator: " · ")
    }

    // MARK: - Deleting

    private func delete(_ sessions: [FeedingSummary]) {
        for id in sessions.flatMap(\.eventIDs) {
            viewContext.delete(viewContext.object(with: id))
        }
        save()
    }

    private func save() {
        do {
            try viewContext.save()
        } catch {
            viewContext.rollback()
        }
    }
}

/// One feeding: start time, length, time on each side and bottle amount.
struct FeedingSessionRow: View {
    let session: FeedingSummary
    let unit: VolumeUnit

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(session.start, style: .time)
                    .font(.headline)
                Spacer()
                if session.isInProgress {
                    Text("In progress")
                        .font(.subheadline)
                        .foregroundStyle(.green)
                } else {
                    Text(session.duration.feedingDurationText)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            if session.leftSeconds > 0 {
                LabeledContent("Left side", value: session.leftSeconds.feedingDurationText)
            }
            if session.rightSeconds > 0 {
                LabeledContent("Right side", value: session.rightSeconds.feedingDurationText)
            }
            if session.usedBottle {
                LabeledContent("Bottle", value: session.bottleML > 0 ? unit.format(milliliters: session.bottleML) : "–")
            }
        }
        .font(.subheadline)
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    NursingLogView()
        .environment(\.managedObjectContext, PersistenceController.preview.container.viewContext)
        .environment(UserSettings.shared)
}
