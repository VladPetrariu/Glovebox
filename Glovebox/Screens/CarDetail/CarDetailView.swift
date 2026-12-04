import SwiftData
import SwiftUI

/// The maintenance log for one car: what needs attention, what's coming, recalls,
/// what owners of this model report to NHTSA, and the service history.
struct CarDetailView: View {
    @Bindable var car: Car

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var selectedItemID: String?
    @State private var selectedRecall: Recall?
    @State private var showingOdometer = false
    @State private var confirmingDelete = false
    @State private var refreshing = false
    @State private var refreshFailed = false
    @State private var refreshingFromMenu = false
    @State private var showingRefreshError = false

    var body: some View {
        let insights = car.insights
        let plan = car.plan(insights: insights)
        let attention = plan.filter { $0.status == .overdue || $0.status == .dueSoon }
        let catchUp = plan.filter { $0.status == .noRecord }
        let upcoming = plan.filter { $0.status == .upcoming }
        let openRecalls = car.openRecalls(in: insights)

        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    header
                    summary(plan: plan, openRecalls: insights == nil ? nil : openRecalls.count)
                    if Date.now.timeIntervalSince(car.odometerUpdatedAt) > 30 * 24 * 3600 {
                        staleOdometerBanner
                    }

                    VStack(alignment: .leading, spacing: 12) {
                        SectionHeader(title: "Needs attention")
                        if attention.isEmpty && openRecalls.isEmpty {
                            Label("You're all caught up. Nice.", systemImage: "checkmark.seal.fill")
                                .foregroundStyle(Color.accentColor)
                                .card()
                        } else {
                            // One row stands in for the open recalls, which are listed in full further down.
                            rows(attention, openRecalls: openRecalls.count) {
                                withAnimation(.snappy) { proxy.scrollTo(Self.recallsSection, anchor: .top) }
                            }
                        }
                    }

                    if !catchUp.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            SectionHeader(
                                title: "No record yet",
                                caption: "Your car is past the first interval for these, and Glovebox has no record of them. Log the date from a receipt, or ask about them at your next service."
                            )
                            rows(catchUp)
                        }
                    }

                    if !upcoming.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            SectionHeader(title: "Coming up")
                            rows(upcoming)
                        }
                    }

                    troubleSpots(insights)
                    recallHistory(insights)
                        .id(Self.recallsSection)
                    serviceHistory

                    if !car.notes.isEmpty {
                        InfoBlock(title: "Your notes", text: car.notes, symbol: "note.text")
                    }

                    Text(sourcesNote(insights))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 4)
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 40)
            }
        }
        .background(Theme.background)
        .navigationTitle(car.displayName)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbarMenu }
        .refreshable { await refresh() }
        .task { if car.insights == nil { await refresh() } }
        .alert("Couldn't reach NHTSA", isPresented: $showingRefreshError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Check your connection and try again. Glovebox is still showing the data it saved earlier.")
        }
        .sheet(item: $selectedItemID) { id in
            MaintenanceItemSheet(car: car, itemID: id)
        }
        .sheet(item: $selectedRecall) { recall in
            RecallSheet(car: car, recall: recall)
        }
        .sheet(isPresented: $showingOdometer) {
            UpdateOdometerSheet(car: car)
        }
        .confirmationDialog("Delete \(car.displayName)?", isPresented: $confirmingDelete, titleVisibility: .visible) {
            Button("Delete car and its history", role: .destructive, action: deleteCar)
        } message: {
            Text("This removes the car and every service you logged for it from this iPhone.")
        }
    }

    // MARK: - Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                if !car.nickname.isEmpty {
                    Text(car.title).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                } else {
                    Text(String(car.year)).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                }
                Text(car.nickname.isEmpty ? "\(car.make) \(car.model)" : car.nickname)
                    .font(.largeTitle.bold())
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    Button { showingOdometer = true } label: {
                        Label("\(car.odometer.formatted()) \(car.unit.symbol)", systemImage: "gauge.with.dots.needle.67percent")
                    }
                    .buttonStyle(ChipStyle(prominent: true))
                    .accessibilityHint("Update the odometer")
                    chip(car.fuel.label, symbol: car.fuel.symbol)
                    if car.fuel.hasEngine { chip(car.transmission.label, symbol: "gearshape.2.fill") }
                    chip(car.drivetrain.short, symbol: "car.side.fill")
                    if car.driving == .severe { chip("Tough conditions", symbol: DrivingStyle.severe.symbol) }
                }
            }
            .scrollClipDisabled()
        }
    }

    private func chip(_ text: String, symbol: String) -> some View {
        Label(text, systemImage: symbol)
            .font(.subheadline.weight(.medium))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Theme.card, in: Capsule())
    }

    /// `openRecalls` is nil until NHTSA has answered: a 0 there would wrongly suggest the car has none.
    private func summary(plan: [PlanItem], openRecalls: Int?) -> some View {
        HStack(spacing: 12) {
            tile(count: plan.filter { $0.status == .overdue }.count, label: "Overdue", color: .red)
            tile(count: plan.filter { $0.status == .dueSoon }.count, label: "Due soon", color: .orange)
            tile(count: openRecalls, label: openRecalls == 1 ? "Open recall" : "Open recalls", color: .red)
        }
    }

    private func tile(count: Int?, label: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(count.map { "\($0)" } ?? "–")
                .font(.system(size: 30, weight: .bold, design: .rounded))
                .foregroundStyle((count ?? 0) > 0 ? color : Color.secondary)
                .accessibilityLabel(count.map { "\($0)" } ?? "Not loaded yet")
            Text(label).font(.footnote.weight(.medium)).foregroundStyle(.secondary)
        }
        .card(padding: 14)
        .accessibilityElement(children: .combine)
    }

    private var staleOdometerBanner: some View {
        Button { showingOdometer = true } label: {
            HStack(spacing: 12) {
                IconTile(symbol: "gauge.with.dots.needle.67percent", tint: .orange, size: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Update your odometer").font(.headline).foregroundStyle(.primary)
                    Text("Last updated \(car.odometerUpdatedAt.formatted(.relative(presentation: .named))). Due dates are only as good as this number.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
            }
            .card()
        }
        .buttonStyle(.plain)
    }

    // MARK: - Plan rows

    private static let recallsSection = "recalls"

    private func rows(_ items: [PlanItem], openRecalls: Int = 0, showRecalls: @escaping () -> Void = {}) -> some View {
        VStack(spacing: 0) {
            if openRecalls > 0 {
                Button(action: showRecalls) { OpenRecallsRow(count: openRecalls) }
                    .buttonStyle(.plain)
                    .accessibilityHint("Scrolls to the recall list")
                if !items.isEmpty { Divider().padding(.leading, 70) }
            }
            ForEach(items) { item in
                Button { selectedItemID = item.id } label: { PlanItemRow(item: item, car: car.spec) }
                    .buttonStyle(.plain)
                if item.id != items.last?.id { Divider().padding(.leading, 70) }
            }
        }
        .card(padding: 0)
    }

    // MARK: - Model data

    @ViewBuilder
    private func troubleSpots(_ insights: ModelInsights?) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if let insights {
                if insights.complaintCount == 0 {
                    SectionHeader(title: "What owners report")
                    Text("NHTSA has no owner complaints on file for the \(car.title). That isn't proof of no problems: sometimes a model is filed under a different name.")
                        .foregroundStyle(.secondary)
                        .card()
                } else {
                    SectionHeader(
                        title: "What owners report",
                        caption: "From \(insights.complaintCount.formatted()) complaints owners of the \(car.title) filed with NHTSA. Services tied to the most common areas use the shorter interval."
                    )
                    let top = Array(insights.areas.prefix(5))
                    let maxCount = max(top.first?.count ?? 1, 1)
                    let notable = Set(insights.notableAreas.map(\.area))
                    VStack(alignment: .leading, spacing: 16) {
                        ForEach(top) { area in
                            TroubleSpotRow(area: area, fraction: Double(area.count) / Double(maxCount), isNotable: notable.contains(area.area))
                        }
                    }
                    .card()
                }
            } else {
                SectionHeader(title: "What owners report")
                HStack(spacing: 12) {
                    if refreshing {
                        ProgressView()
                        Text("Checking NHTSA…").foregroundStyle(.secondary)
                    } else {
                        Image(systemName: "wifi.exclamationmark").foregroundStyle(.secondary)
                        Text(refreshFailed ? "Couldn't reach NHTSA. Pull down to try again." : "Pull down to load recalls and complaints.")
                            .foregroundStyle(.secondary)
                    }
                }
                .card()
            }
        }
    }

    @ViewBuilder
    private func recallHistory(_ insights: ModelInsights?) -> some View {
        if let insights, !insights.recalls.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(
                    title: "Recalls",
                    caption: "Recalls apply to specific VINs, so not every \(car.title) is affected. Repairs are free at any \(car.make) dealer."
                )
                VStack(spacing: 0) {
                    ForEach(insights.recalls) { recall in
                        Button { selectedRecall = recall } label: {
                            RecallRow(recall: recall, isFixed: car.fixedRecallIDs.contains(recall.id))
                        }
                        .buttonStyle(.plain)
                        if recall.id != insights.recalls.last?.id { Divider().padding(.leading, 70) }
                    }
                }
                .card(padding: 0)
            }
        }
    }

    @ViewBuilder
    private var serviceHistory: some View {
        let records = car.records.sorted { ($0.date, $0.odometer) > ($1.date, $1.odometer) }
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Service history")
            if records.isEmpty {
                Text("Nothing logged yet. Tap any item above and choose \"Mark as done\" to start your record.")
                    .foregroundStyle(.secondary)
                    .card()
            } else {
                VStack(spacing: 0) {
                    ForEach(records) { record in
                        HStack(alignment: .top, spacing: 14) {
                            IconTile(symbol: "checkmark", tint: .green, size: 36)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(record.title).font(.body.weight(.semibold))
                                Text("\(record.date.formatted(date: .abbreviated, time: .omitted)) · \(record.odometer.formatted()) \(car.unit.symbol)")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                if !record.note.isEmpty {
                                    Text(record.note).font(.subheadline).foregroundStyle(.secondary)
                                }
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .contextMenu {
                            Button(role: .destructive) {
                                context.delete(record)
                                try? context.save()
                            } label: {
                                Label("Delete record", systemImage: "trash")
                            }
                        }
                        if record.id != records.last?.id { Divider().padding(.leading, 66) }
                    }
                }
                .card(padding: 0)
            }
        }
    }

    // MARK: - Actions

    @ToolbarContentBuilder
    private var toolbarMenu: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                Button { showingOdometer = true } label: {
                    Label("Update odometer", systemImage: "gauge.with.dots.needle.67percent")
                }
                Button {
                    Task {
                        // Pull to refresh has its own spinner; the menu shows one in place of its icon.
                        refreshingFromMenu = true
                        await refresh()
                        refreshingFromMenu = false
                    }
                } label: {
                    Label("Refresh NHTSA data", systemImage: "arrow.clockwise")
                }
                if !car.hiddenTaskKeys.isEmpty {
                    Button { car.hiddenTaskKeys = [] } label: {
                        Label("Show hidden items", systemImage: "eye")
                    }
                }
                Divider()
                Button(role: .destructive) { confirmingDelete = true } label: {
                    Label("Delete car", systemImage: "trash")
                }
            } label: {
                if refreshingFromMenu {
                    ProgressView()
                } else {
                    Image(systemName: "ellipsis.circle")
                }
            }
            .accessibilityLabel("More")
        }
    }

    private func refresh() async {
        refreshing = true
        do {
            car.insights = try await NHTSAClient().insights(make: car.make, model: car.model, year: car.year)
            refreshFailed = false
            try? context.save()
        } catch {
            refreshFailed = true
            // With no saved data the section itself says so; otherwise say it here.
            showingRefreshError = car.insights != nil && !Task.isCancelled
        }
        refreshing = false
    }

    private func sourcesNote(_ insights: ModelInsights?) -> String {
        var note = "Recalls and complaints come from NHTSA's public APIs (U.S. data, which covers most cars sold in Canada). Service intervals are general guidance based on typical manufacturer schedules; your owner's manual comes first."
        if let insights {
            note += " NHTSA data last checked \(insights.fetchedAt.formatted(date: .abbreviated, time: .shortened))."
        }
        return note
    }

    private func deleteCar() {
        let doomed = car
        dismiss()
        // Delete after the pop animation so the view never reads a deleted model.
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(500))
            context.delete(doomed)
            try? context.save()
        }
    }
}

extension String: @retroactive Identifiable {
    public var id: String { self }
}

// MARK: - Rows

struct PlanItemRow: View {
    let item: PlanItem
    let car: CarSpec

    var body: some View {
        HStack(spacing: 14) {
            IconTile(symbol: item.task.symbol, tint: item.status.color)
            VStack(alignment: .leading, spacing: 3) {
                Text(item.task.title)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.leading)
                Text(item.dueText(for: car))
                    .font(.subheadline)
                    .foregroundStyle(item.status == .upcoming ? Color.secondary : item.status.color)
                if !item.modelFlags.isEmpty {
                    Label("Common issue on this model", systemImage: "exclamationmark.bubble.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.orange)
                }
            }
            Spacer(minLength: 8)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .contentShape(Rectangle())
    }
}

struct RecallRow: View {
    let recall: Recall
    let isFixed: Bool

    var body: some View {
        HStack(spacing: 14) {
            IconTile(symbol: isFixed ? "checkmark.shield.fill" : "exclamationmark.triangle.fill", tint: isFixed ? .green : .red)
            VStack(alignment: .leading, spacing: 3) {
                Text("Recall: \(recall.componentTitle)")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.leading)
                Text(isFixed ? "Marked as fixed" : "Check if it was done on your car")
                    .font(.subheadline)
                    .foregroundStyle(isFixed ? Color.secondary : Color.red)
            }
            Spacer(minLength: 8)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .contentShape(Rectangle())
    }
}

/// Sums up the open recalls in "Needs attention"; the recalls themselves are listed lower down.
struct OpenRecallsRow: View {
    let count: Int

    var body: some View {
        HStack(spacing: 14) {
            IconTile(symbol: "exclamationmark.triangle.fill", tint: .red)
            VStack(alignment: .leading, spacing: 3) {
                Text(count == 1 ? "1 open safety recall" : "\(count) open safety recalls")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.primary)
                Text(count == 1 ? "Check if it was done on your car" : "Check if they were done on your car")
                    .font(.subheadline)
                    .foregroundStyle(.red)
            }
            Spacer(minLength: 8)
            Image(systemName: "chevron.down")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .contentShape(Rectangle())
    }
}

struct TroubleSpotRow: View {
    let area: AreaCount
    let fraction: Double
    let isNotable: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: area.area.symbol)
                    .foregroundStyle(isNotable ? Color.orange : Color.secondary)
                    .frame(width: 22)
                Text(area.area.title).font(.subheadline.weight(.semibold))
                Spacer()
                Text("\(area.count.formatted()) · \(area.share.formatted(.percent.precision(.fractionLength(0))))")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.secondary.opacity(0.15))
                    Capsule()
                        .fill(isNotable ? Color.orange : Color.accentColor.opacity(0.6))
                        .frame(width: max(6, proxy.size.width * fraction))
                }
            }
            .frame(height: 6)
            if isNotable {
                Text(area.area.advice)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

struct ChipStyle: ButtonStyle {
    var prominent = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(prominent ? Color.accentColor : Color.secondary)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(prominent ? Color.accentColor.opacity(0.13) : Theme.card, in: Capsule())
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}
