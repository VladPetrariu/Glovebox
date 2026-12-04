import SwiftData
import SwiftUI

/// One maintenance item: why it matters, what to check yourself, and logging it as done.
struct MaintenanceItemSheet: View {
    @Bindable var car: Car
    let itemID: String

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var logging = false
    @State private var date = Date.now
    @State private var odometerText = ""
    @State private var note = ""
    @State private var saved = 0

    var body: some View {
        NavigationStack {
            Group {
                if let item = car.plan(insights: car.insights).first(where: { $0.id == itemID }) {
                    ScrollViewReader { proxy in content(item, proxy: proxy) }
                } else {
                    ContentUnavailableView("Not in your plan", systemImage: "eye.slash", description: Text("This item is hidden for this car."))
                }
            }
            .background(Theme.background)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                        .accessibilityLabel("Close")
                }
            }
        }
        .sensoryFeedback(.success, trigger: saved)
    }

    private static let logFormID = "logForm"

    private func content(_ item: PlanItem, proxy: ScrollViewProxy) -> some View {
        let spec = car.spec
        let history = car.records.filter { $0.taskKey == item.task.key }.sorted { $0.date > $1.date }

        return ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 14) {
                    IconTile(symbol: item.task.symbol, tint: item.status.color, size: 56)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(item.task.title).font(.title2.bold())
                        StatusPill(text: item.isDueNow ? "Due now" : item.status.label, color: item.status.color)
                    }
                }
                .padding(.bottom, 4)

                VStack(alignment: .leading, spacing: 6) {
                    Text(item.dueText(for: spec)).font(.headline).foregroundStyle(item.status == .upcoming ? Color.primary : item.status.color)
                    Text(item.interval.describe(in: spec.unit)).foregroundStyle(.secondary)
                    if let last = item.lastDone {
                        Text("Last done \(last.date.formatted(date: .abbreviated, time: .omitted)) at \(last.odometer.formatted()) \(spec.unit.symbol)")
                            .foregroundStyle(.secondary)
                    } else if item.status == .noRecord {
                        Text("Your car is past the first interval and there's no record of this yet. If you have a receipt, log it below. If not, ask about it at your next service.")
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .card()

                if let reason = toughReason(item) {
                    Label {
                        Text(reason).fixedSize(horizontal: false, vertical: true)
                    } icon: {
                        Image(systemName: item.modelFlags.isEmpty ? "mountain.2.fill" : "exclamationmark.bubble.fill")
                            .foregroundStyle(.orange)
                    }
                    .font(.subheadline)
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
                }

                InfoBlock(title: "Why it matters", text: item.task.why, symbol: "lightbulb.fill")
                InfoBlock(title: item.task.isSelfCheck ? "How to do it" : "What you can check", text: item.task.howTo, symbol: "checklist")

                if !history.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("History").font(.headline)
                        ForEach(history) { record in
                            VStack(alignment: .leading, spacing: 2) {
                                HStack {
                                    Text(record.date.formatted(date: .abbreviated, time: .omitted))
                                    Spacer()
                                    Text("\(record.odometer.formatted()) \(spec.unit.symbol)").foregroundStyle(.secondary)
                                }
                                if !record.note.isEmpty {
                                    Text(record.note).foregroundStyle(.secondary)
                                }
                            }
                            .font(.subheadline)
                        }
                    }
                    .card()
                }

                if logging {
                    logForm(unit: spec.unit)
                        .id(Self.logFormID)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .padding(20)
        }
        .scrollDismissesKeyboard(.interactively)
        .onChange(of: logging) { _, isLogging in
            // The form opens at the end of the sheet, below the fold, so bring it into view.
            guard isLogging else { return }
            DispatchQueue.main.async {
                withAnimation(.snappy) { proxy.scrollTo(Self.logFormID, anchor: .bottom) }
            }
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 10) {
                if logging {
                    Button("Save") { save(item) }
                        .buttonStyle(.primaryPill)
                    Button("Cancel") { withAnimation(.snappy) { logging = false } }
                        .font(.subheadline.weight(.semibold))
                } else {
                    Button(item.task.isSelfCheck ? "I did it today" : "Mark as done") {
                        if item.task.isSelfCheck {
                            date = .now
                            odometerText = car.odometer.formatted()
                            save(item)
                        } else {
                            startLogging()
                        }
                    }
                    .buttonStyle(.primaryPill)
                    if item.task.canHide {
                        Button("Doesn't apply to my car") {
                            car.hiddenTaskKeys.append(item.task.key)
                            try? context.save()
                            dismiss()
                        }
                        .buttonStyle(.softPill)
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 10)
            .padding(.bottom, 8)
            .background(.bar)
        }
    }

    private func logForm(unit: OdometerUnit) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Log this service").font(.headline)
            VStack(spacing: 0) {
                DatePicker("Date", selection: $date, in: ...Date.now, displayedComponents: .date)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                Divider().padding(.leading, 16)
                HStack {
                    Text("Odometer")
                    Spacer()
                    GroupedNumberField(text: $odometerText)
                        .accessibilityLabel("Odometer")
                    Text(unit.symbol).foregroundStyle(.secondary)
                }
                .padding(16)
                Divider().padding(.leading, 16)
                TextField("Note (optional): shop, cost, parts", text: $note, axis: .vertical)
                    .lineLimit(1...4)
                    // Multi-line fields don't capitalize sentences unless asked to.
                    .textInputAutocapitalization(.sentences)
                    .padding(16)
            }
            .card(padding: 0)
        }
    }

    /// Why this item uses its shorter interval, or why owners of this model should watch the area.
    private func toughReason(_ item: PlanItem) -> String? {
        // Some items (the battery test, wiper blades) have the same interval either way.
        let shorter = item.usesToughInterval && item.interval != item.task.normal
        if let flag = item.modelFlags.first {
            let complaints = "\(flag.count.formatted()) complaints about the \(flag.area.title.lowercased()) with NHTSA"
            guard shorter else {
                return "Common on the \(car.title): owners filed \(complaints). \(flag.area.advice)"
            }
            return car.driving == .severe
                ? "You drive in tough conditions, and owners of the \(car.title) filed \(complaints), so Glovebox uses the shorter interval here."
                : "Common on the \(car.title): owners filed \(complaints), so Glovebox uses the shorter interval here."
        }
        if shorter {
            return "You drive in tough conditions, so Glovebox uses the shorter \"severe service\" interval."
        }
        return nil
    }

    private func startLogging() {
        date = .now
        odometerText = car.odometer.formatted()
        note = ""
        withAnimation(.snappy) { logging = true }
    }

    private func save(_ item: PlanItem) {
        let odometer = NumberInput.value(odometerText) ?? car.odometer
        let record = ServiceRecord(taskKey: item.task.key, title: item.task.title, date: date, odometer: odometer, note: note.trimmed)
        context.insert(record)
        record.car = car
        if odometer > car.odometer {
            car.odometer = odometer
            car.odometerUpdatedAt = .now
        }
        try? context.save()
        saved += 1
        dismiss()
    }
}

/// A recall: what's wrong, what could happen, the fix, and how to check your VIN.
struct RecallSheet: View {
    @Bindable var car: Car
    let recall: Recall

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    private var isFixed: Bool { car.fixedRecallIDs.contains(recall.id) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 14) {
                        IconTile(symbol: isFixed ? "checkmark.shield.fill" : "exclamationmark.triangle.fill", tint: isFixed ? .green : .red, size: 56)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Safety recall").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                            Text(recall.componentTitle).font(.title2.bold())
                        }
                    }
                    if recall.parkIt {
                        warning("NHTSA says not to drive affected cars until the repair is done.", symbol: "hand.raised.fill")
                    }
                    if recall.parkOutside {
                        warning("Fire risk: park affected cars outside and away from buildings until the repair is done.", symbol: "flame.fill")
                    }
                    if !recall.summary.isEmpty { InfoBlock(title: "What's wrong", text: recall.summary) }
                    if !recall.consequence.isEmpty { InfoBlock(title: "What could happen", text: recall.consequence) }
                    if !recall.remedy.isEmpty { InfoBlock(title: "The fix", text: recall.remedy) }
                    InfoBlock(
                        title: "Is your car affected?",
                        text: "Recalls apply to specific VINs, so not every \(car.title) is included. Call any \(car.make) dealer with your VIN, or look it up on NHTSA's site. Recall repairs are free.",
                        symbol: "magnifyingglass"
                    )
                    Link(destination: URL(string: "https://www.nhtsa.gov/recalls")!) {
                        Label("Look up your VIN on nhtsa.gov", systemImage: "arrow.up.right.square")
                            .font(.subheadline.weight(.semibold))
                    }
                    .padding(.horizontal, 4)
                    Text("NHTSA campaign \(recall.campaignNumber)\(recall.reportedOn.map { " · reported \($0.formatted(date: .abbreviated, time: .omitted))" } ?? "")")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 4)
                }
                .padding(20)
            }
            .background(Theme.background)
            .safeAreaInset(edge: .bottom) {
                Button(isFixed ? "Mark as not fixed" : "Mark as fixed or not affected") {
                    if isFixed {
                        car.fixedRecallIDs.removeAll { $0 == recall.id }
                    } else {
                        car.fixedRecallIDs.append(recall.id)
                    }
                    try? context.save()
                    dismiss()
                }
                .buttonStyle(.primaryPill)
                .padding(.horizontal, 20)
                .padding(.top, 10)
                .padding(.bottom, 8)
                .background(.bar)
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                        .accessibilityLabel("Close")
                }
            }
        }
    }

    private func warning(_ text: String, symbol: String) -> some View {
        Label {
            Text(text).fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: symbol).foregroundStyle(.red)
        }
        .font(.subheadline.weight(.semibold))
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.red.opacity(0.12), in: RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
    }
}

struct UpdateOdometerSheet: View {
    @Bindable var car: Car

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var text: String

    init(car: Car) {
        _car = Bindable(car)
        _text = State(initialValue: car.odometer.formatted())
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    GroupedNumberField(text: $text, style: .large, focusOnAppear: true)
                        .alignedToTextBaseline()
                        .accessibilityLabel("Odometer")
                    Text(car.unit.symbol).font(.title2.weight(.semibold)).foregroundStyle(.secondary)
                }
                .card()
                Text("Last updated \(car.odometerUpdatedAt.formatted(.relative(presentation: .named))).")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
                Spacer()
            }
            .padding(20)
            .background(Theme.background)
            .navigationTitle("Update odometer")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Save") {
                        if let value = NumberInput.value(text) {
                            car.odometer = value
                            car.odometerUpdatedAt = .now
                            try? context.save()
                        }
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(NumberInput.value(text) == nil)
                }
            }
        }
        .presentationDetents([.medium])
    }
}
