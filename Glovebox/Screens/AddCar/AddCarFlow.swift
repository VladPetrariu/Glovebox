import SwiftData
import SwiftUI

/// Everything the add-car steps collect, before it becomes a `Car`.
@Observable
final class CarDraft {
    var year: Int
    var make = ""
    var model = ""
    var vin = ""
    var odometerText = ""
    var unit: OdometerUnit = .km
    var fuel: FuelType = .gas
    var transmission: Transmission = .automatic
    var drivetrain: Drivetrain = .fwd
    var driving: DrivingStyle = .normal
    var knowsLastOilChange = true
    var lastOilDate: Date
    var lastOilOdometerText = ""
    var nickname = ""
    var notes = ""
    /// Model lists already fetched, keyed by "year-make".
    var modelCache: [String: [String]] = [:]

    init(now: Date = .now) {
        year = Calendar.current.component(.year, from: now) - 6
        lastOilDate = Calendar.current.date(byAdding: .month, value: -3, to: now) ?? now
    }

    var odometer: Int? { NumberInput.value(odometerText) }
    var lastOilOdometer: Int? { NumberInput.value(lastOilOdometerText) }
    var title: String { "\(year) \(make) \(model)" }

    func apply(_ result: NHTSAClient.VINResult, vin: String) {
        self.vin = vin
        year = result.year
        make = result.make
        model = result.model
        if let fuel = result.fuel { self.fuel = fuel }
        if let transmission = result.transmission { self.transmission = transmission }
        if let drivetrain = result.drivetrain { self.drivetrain = drivetrain }
    }
}

enum AddCarStep: Int, CaseIterable {
    case year, make, model, odometer, powertrain, driving, oilChange, details, review
}

/// Adds a car one question per screen, then builds its plan from NHTSA data.
struct AddCarFlow: View {
    let ownerEmail: String
    var onFinish: (Car) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var draft = CarDraft()
    @State private var step: AddCarStep = .year
    @State private var movingForward = true
    @State private var savedCar: Car?
    @State private var showingVINLookup = false

    /// Electric cars skip the oil change question.
    private var steps: [AddCarStep] {
        AddCarStep.allCases.filter { $0 != .oilChange || draft.fuel.hasEngine }
    }

    private var stepIndex: Int { steps.firstIndex(of: step) ?? 0 }

    var body: some View {
        NavigationStack {
            if let savedCar {
                BuildingPlanView(car: savedCar) { onFinish(savedCar) }
            } else {
                questions
            }
        }
        .interactiveDismissDisabled()
    }

    private var questions: some View {
        VStack(spacing: 0) {
            ProgressView(value: Double(stepIndex + 1), total: Double(steps.count))
                .tint(Color.accentColor)
                .padding(.horizontal, 20)
                .padding(.top, 4)
                .animation(.snappy, value: stepIndex)
            ScrollView {
                stepContent
                    .padding(.horizontal, 20)
                    .padding(.vertical, 24)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .id(step)
                    .transition(.asymmetric(
                        insertion: .move(edge: movingForward ? .trailing : .leading).combined(with: .opacity),
                        removal: .opacity
                    ))
            }
            .scrollDismissesKeyboard(.interactively)
            Button(step == .review ? "Build my maintenance plan" : "Continue", action: advance)
                .buttonStyle(.primaryPill)
                .disabled(!canContinue)
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
        }
        .background(Theme.background)
        .navigationTitle("Step \(stepIndex + 1) of \(steps.count)")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                if stepIndex == 0 {
                    Button("Cancel") { dismiss() }
                } else {
                    Button(action: goBack) { Image(systemName: "chevron.left") }
                        .accessibilityLabel("Back")
                }
            }
        }
        .sheet(isPresented: $showingVINLookup) {
            VINLookupView { result, vin in
                draft.apply(result, vin: vin)
                showingVINLookup = false
                movingForward = true
                withAnimation(.snappy) { step = .odometer }
            }
            .presentationDetents([.large])
        }
    }

    @ViewBuilder
    private var stepContent: some View {
        switch step {
        case .year: YearStep(draft: draft) { showingVINLookup = true }
        case .make: MakeStep(draft: draft, onPick: advance)
        case .model: ModelStep(draft: draft, onPick: advance)
        case .odometer: OdometerStep(draft: draft)
        case .powertrain: PowertrainStep(draft: draft)
        case .driving: DrivingStep(draft: draft)
        case .oilChange: OilChangeStep(draft: draft)
        case .details: DetailsStep(draft: draft)
        case .review: ReviewStep(draft: draft)
        }
    }

    private var canContinue: Bool {
        switch step {
        case .year, .powertrain, .driving, .details, .review: true
        case .make: !draft.make.trimmed.isEmpty
        case .model: !draft.model.trimmed.isEmpty
        case .odometer: draft.odometer != nil
        case .oilChange: !draft.knowsLastOilChange || draft.lastOilOdometer != nil
        }
    }

    private func advance() {
        if step == .review {
            save()
            return
        }
        guard stepIndex + 1 < steps.count else { return }
        movingForward = true
        withAnimation(.snappy) { step = steps[stepIndex + 1] }
    }

    private func goBack() {
        guard stepIndex > 0 else { return }
        movingForward = false
        withAnimation(.snappy) { step = steps[stepIndex - 1] }
    }

    private func save() {
        guard let odometer = draft.odometer else { return }
        let car = Car(
            ownerEmail: ownerEmail,
            year: draft.year,
            make: draft.make.trimmed,
            model: draft.model.trimmed,
            nickname: draft.nickname.trimmed,
            vin: draft.vin,
            odometer: odometer,
            unit: draft.unit,
            fuel: draft.fuel,
            transmission: draft.fuel == .electric ? .automatic : draft.transmission,
            drivetrain: draft.drivetrain,
            driving: draft.driving,
            notes: draft.notes.trimmed
        )
        context.insert(car)
        if draft.fuel.hasEngine, draft.knowsLastOilChange, let oilOdometer = draft.lastOilOdometer {
            let record = ServiceRecord(
                taskKey: "oil",
                title: "Oil and filter change",
                date: draft.lastOilDate,
                odometer: min(oilOdometer, odometer),
                note: "Entered when the car was added"
            )
            context.insert(record)
            record.car = car
        }
        try? context.save()
        withAnimation(.snappy) { savedCar = car }
    }
}

/// Shows each public-data lookup as it happens, then hands over to the plan.
struct BuildingPlanView: View {
    let car: Car
    var onDone: () -> Void

    @Environment(\.modelContext) private var context
    @State private var phase = 0
    @State private var recallCount: Int?
    @State private var complaintSummary: (count: Int, areas: [AreaCount])?
    @State private var failed = false

    var body: some View {
        VStack(spacing: 28) {
            Spacer()
            ZStack {
                Circle()
                    .fill(Color.accentColor.opacity(0.12))
                    .frame(width: 120, height: 120)
                Image(systemName: phase >= 3 ? "checkmark" : "car.side.fill")
                    .font(.system(size: 48, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                    .contentTransition(.symbolEffect(.replace))
            }
            VStack(spacing: 6) {
                Text(phase >= 3 ? "Your plan is ready" : "Building your plan")
                    .font(.title.bold())
                    .contentTransition(.opacity)
                Text(car.title).foregroundStyle(.secondary)
            }
            VStack(alignment: .leading, spacing: 18) {
                row(0, title: "Safety recalls from NHTSA", detail: recallDetail)
                row(1, title: "Owner complaints for this model", detail: complaintDetail)
                row(2, title: "Service schedule for how you drive", detail: scheduleDetail)
            }
            .card(padding: 20)
            if failed {
                Text("Couldn't reach NHTSA right now. Your schedule is ready, and you can refresh recalls later from the car's page.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            Spacer()
            Button("See my plan", action: onDone)
                .buttonStyle(.primaryPill)
                .opacity(phase >= 3 ? 1 : 0)
                .disabled(phase < 3)
        }
        .padding(24)
        .background(Theme.background)
        .navigationBarBackButtonHidden()
        .task { await build() }
    }

    private func row(_ index: Int, title: String, detail: String?) -> some View {
        HStack(alignment: .top, spacing: 12) {
            ZStack {
                if phase > index {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.accentColor)
                } else if phase == index {
                    ProgressView()
                } else {
                    Image(systemName: "circle").foregroundStyle(.tertiary)
                }
            }
            .font(.title3)
            .frame(width: 28, height: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                if phase > index, let detail {
                    Text(detail).font(.subheadline).foregroundStyle(.secondary)
                }
            }
        }
    }

    private var recallDetail: String? {
        guard let recallCount else { return "Not available right now" }
        return recallCount == 0 ? "No recalls on file" : recallCount == 1 ? "1 recall found" : "\(recallCount) recalls found"
    }

    private var complaintDetail: String? {
        guard let complaintSummary else { return "Not available right now" }
        guard complaintSummary.count > 0 else { return "No complaints on file" }
        let top = complaintSummary.areas.first.map { ", most about \($0.area.title.lowercased())" } ?? ""
        return "\(complaintSummary.count.formatted()) complaints\(top)"
    }

    private var scheduleDetail: String? {
        let plan = car.plan(insights: car.insights)
        let attention = plan.filter { $0.status == .overdue || $0.status == .dueSoon }.count
        return "\(plan.count) items, \(attention) need attention"
    }

    /// Fetches recalls, then complaints, one at a time so each row reflects real progress.
    private func build() async {
        guard phase == 0 else { return }
        let client = NHTSAClient()
        let recalls = try? await client.recalls(make: car.make, model: car.model, year: car.year)
        recallCount = recalls?.count
        withAnimation(.snappy) { phase = 1 }

        let complaints = try? await client.complaints(make: car.make, model: car.model, year: car.year)
        complaintSummary = complaints
        withAnimation(.snappy) { phase = 2 }

        if let recalls, let complaints {
            car.insights = ModelInsights(recalls: recalls, complaintCount: complaints.count, areas: complaints.areas, fetchedAt: .now)
            try? context.save()
        } else {
            failed = true
        }
        try? await Task.sleep(for: .milliseconds(500))
        withAnimation(.snappy) { phase = 3 }
    }
}
