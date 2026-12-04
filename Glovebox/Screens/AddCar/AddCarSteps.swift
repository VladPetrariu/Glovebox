import SwiftUI

struct StepHeader: View {
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.title.bold())
                .fixedSize(horizontal: false, vertical: true)
            Text(subtitle)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.bottom, 4)
    }
}

// MARK: - 1. Year

struct YearStep: View {
    @Bindable var draft: CarDraft
    var onVIN: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            StepHeader(title: "What year is your car?", subtitle: "It's on your registration and insurance papers.")
            Picker("Model year", selection: $draft.year) {
                ForEach(CarCatalog.years, id: \.self) { year in
                    Text(String(year)).tag(year)
                }
            }
            .pickerStyle(.wheel)
            .card(padding: 4)

            Button(action: onVIN) {
                HStack(spacing: 14) {
                    IconTile(symbol: "barcode.viewfinder")
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Have your VIN?").font(.headline).foregroundStyle(.primary)
                        Text("Fill in the year, make and model automatically.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                }
                .card()
            }
            .buttonStyle(.plain)
        }
    }
}

// MARK: - 2. Make

struct MakeStep: View {
    @Bindable var draft: CarDraft
    var onPick: () -> Void
    @State private var search = ""

    private var matches: [String] {
        let query = search.trimmed
        return query.isEmpty ? CarCatalog.popularMakes : CarCatalog.popularMakes.filter { $0.localizedCaseInsensitiveContains(query) }
    }

    private var showsCustomRow: Bool {
        let query = search.trimmed
        return !query.isEmpty && !matches.contains { $0.caseInsensitiveCompare(query) == .orderedSame }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            StepHeader(title: "Which make?", subtitle: "The brand of your \(String(draft.year)) car.")
            SearchField(text: $search, prompt: "Search makes")
            VStack(spacing: 0) {
                ForEach(matches, id: \.self) { make in
                    OptionRow(title: make, isSelected: draft.make == make) { pick(make) }
                    if make != matches.last || showsCustomRow { Divider().padding(.leading, 16) }
                }
                if showsCustomRow {
                    OptionRow(title: "Use “\(search.trimmed)”", systemImage: "plus.circle.fill") { pick(search.trimmed) }
                }
            }
            .card(padding: 0)
        }
    }

    private func pick(_ make: String) {
        if draft.make != make { draft.model = "" }
        draft.make = make
        onPick()
    }
}

// MARK: - 3. Model

struct ModelStep: View {
    @Bindable var draft: CarDraft
    var onPick: () -> Void
    @State private var models: [String] = []
    @State private var loading = true
    @State private var failed = false
    @State private var search = ""

    private var cacheKey: String { "\(draft.year)-\(draft.make)" }

    private var matches: [String] {
        let query = search.trimmed
        return query.isEmpty ? models : models.filter { $0.localizedCaseInsensitiveContains(query) }
    }

    private var showsCustomRow: Bool {
        let query = search.trimmed
        return !query.isEmpty && !matches.contains { $0.caseInsensitiveCompare(query) == .orderedSame }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            StepHeader(title: "Which model?", subtitle: "Models NHTSA lists for the \(String(draft.year)) \(draft.make).")
            SearchField(text: $search, prompt: "Search or type your model")
            if loading {
                HStack(spacing: 12) {
                    ProgressView()
                    Text("Loading models from NHTSA…").foregroundStyle(.secondary)
                }
                .card()
            } else {
                if !matches.isEmpty || showsCustomRow {
                    VStack(spacing: 0) {
                        ForEach(matches, id: \.self) { model in
                            OptionRow(title: model, isSelected: draft.model == model) { pick(model) }
                            if model != matches.last || showsCustomRow { Divider().padding(.leading, 16) }
                        }
                        if showsCustomRow {
                            OptionRow(title: "Use “\(search.trimmed)”", systemImage: "plus.circle.fill") { pick(search.trimmed) }
                        }
                    }
                    .card(padding: 0)
                }
                if failed {
                    Label("Couldn't load NHTSA's model list. Type your model in the search box, then tap it.", systemImage: "wifi.exclamationmark")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } else if models.isEmpty {
                    Text("NHTSA doesn't list models for this year and make. Type yours in the search box, then tap it.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .task(id: cacheKey) { await load() }
    }

    private func load() async {
        if let cached = draft.modelCache[cacheKey] {
            models = cached
            loading = false
            return
        }
        loading = true
        failed = false
        do {
            models = try await NHTSAClient().models(make: draft.make, year: draft.year)
            draft.modelCache[cacheKey] = models
        } catch {
            models = []
            failed = true
        }
        loading = false
    }

    private func pick(_ model: String) {
        draft.model = model
        onPick()
    }
}

// MARK: - 4. Odometer

struct OdometerStep: View {
    @Bindable var draft: CarDraft

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            StepHeader(title: "What's on the odometer?", subtitle: "Check the dashboard. A close estimate is fine.")
            VStack(spacing: 16) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    GroupedNumberField(text: $draft.odometerText, style: .large, focusOnAppear: draft.odometerText.isEmpty)
                        .alignedToTextBaseline()
                        .accessibilityLabel("Odometer")
                    Text(draft.unit.symbol)
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                Picker("Unit", selection: $draft.unit) {
                    ForEach(OdometerUnit.allCases) { unit in
                        Text(unit.name).tag(unit)
                    }
                }
                .pickerStyle(.segmented)
            }
            .card()
            Text("Car imported from the U.S.? If the odometer reads in miles, pick Miles and Glovebox will use mile-based intervals.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }
}

// MARK: - 5. Powertrain

struct PowertrainStep: View {
    @Bindable var draft: CarDraft

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            StepHeader(title: "What powers it?", subtitle: "This decides which services your car needs.")

            VStack(alignment: .leading, spacing: 10) {
                Text("Fuel").font(.headline)
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                    ForEach(FuelType.allCases) { fuel in
                        ChoiceTile(title: fuel.label, symbol: fuel.symbol, isSelected: draft.fuel == fuel) {
                            draft.fuel = fuel
                        }
                    }
                }
            }

            if draft.fuel != .electric {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Transmission").font(.headline)
                    VStack(spacing: 0) {
                        ForEach(Transmission.allCases) { transmission in
                            OptionRow(title: transmission.label, subtitle: transmission.detail, isSelected: draft.transmission == transmission) {
                                draft.transmission = transmission
                            }
                            if transmission != Transmission.allCases.last { Divider().padding(.leading, 16) }
                        }
                    }
                    .card(padding: 0)
                }
                .transition(.opacity)
            }

            VStack(alignment: .leading, spacing: 10) {
                Text("Drive").font(.headline)
                Picker("Drive", selection: $draft.drivetrain) {
                    ForEach(Drivetrain.allCases) { drivetrain in
                        Text(drivetrain.short).tag(drivetrain)
                    }
                }
                .pickerStyle(.segmented)
                Text(draft.drivetrain.label).font(.footnote).foregroundStyle(.secondary)
            }
        }
        .animation(.snappy, value: draft.fuel)
    }
}

// MARK: - 6. Driving

struct DrivingStep: View {
    @Bindable var draft: CarDraft

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            StepHeader(
                title: "How do you usually drive?",
                subtitle: "Carmakers publish a shorter \"severe service\" schedule for tough conditions."
            )
            ForEach(DrivingStyle.allCases) { style in
                let selected = draft.driving == style
                Button { draft.driving = style } label: {
                    HStack(alignment: .top, spacing: 14) {
                        IconTile(symbol: style.symbol, tint: selected ? .accentColor : .secondary)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(style.label).font(.headline).foregroundStyle(.primary)
                            Text(style.detail)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                            .font(.title3)
                            .foregroundStyle(selected ? Color.accentColor : Color.secondary)
                    }
                    .card()
                    .overlay(
                        RoundedRectangle(cornerRadius: Theme.corner, style: .continuous)
                            .strokeBorder(selected ? Color.accentColor : Color.clear, lineWidth: 2)
                    )
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
            Text("Not sure? If that second list sounds like most of your week, pick tough conditions. It only means shorter intervals.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .animation(.snappy, value: draft.driving)
    }
}

// MARK: - 7. Last oil change

struct OilChangeStep: View {
    @Bindable var draft: CarDraft

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            StepHeader(
                title: "When was the last oil change?",
                subtitle: "Look for the reminder sticker in the top corner of the windshield, or your last receipt."
            )
            Picker("Do you know?", selection: $draft.knowsLastOilChange) {
                Text("I know").tag(true)
                Text("Not sure").tag(false)
            }
            .pickerStyle(.segmented)

            if draft.knowsLastOilChange {
                VStack(spacing: 0) {
                    DatePicker("Date", selection: $draft.lastOilDate, in: ...Date.now, displayedComponents: .date)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                    Divider().padding(.leading, 16)
                    HStack {
                        Text("Odometer")
                        Spacer()
                        GroupedNumberField(text: $draft.lastOilOdometerText, placeholder: "e.g. \(125_000.formatted())")
                            .accessibilityLabel("Odometer at the last oil change")
                        Text(draft.unit.symbol).foregroundStyle(.secondary)
                    }
                    .padding(16)
                }
                .card(padding: 0)
                .transition(.opacity)
            } else {
                Label("No problem. Glovebox will list an oil change as due now, so you start with a fresh record.", systemImage: "info.circle")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .card()
                    .transition(.opacity)
            }
        }
        .animation(.snappy, value: draft.knowsLastOilChange)
    }
}

// MARK: - 8. Nickname and notes

struct DetailsStep: View {
    @Bindable var draft: CarDraft

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            StepHeader(title: "Anything else?", subtitle: "Both are optional, and you can change them later.")
            VStack(alignment: .leading, spacing: 8) {
                Text("Nickname").font(.headline)
                TextField("e.g. Daily driver", text: $draft.nickname)
                    .textInputAutocapitalization(.sentences)
                    .padding(14)
                    .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("Notes").font(.headline)
                TextField("e.g. Small oil leak at the back of the engine. Winter tires go on in November.", text: $draft.notes, axis: .vertical)
                    .lineLimit(4...8)
                    // Multi-line fields don't capitalize sentences unless asked to.
                    .textInputAutocapitalization(.sentences)
                    .padding(14)
                    .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
        }
    }
}

// MARK: - 9. Review

struct ReviewStep: View {
    let draft: CarDraft

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            StepHeader(
                title: "Look right?",
                subtitle: "Glovebox will check NHTSA for recalls and owner complaints on the \(draft.title), then build your plan."
            )
            VStack(spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                    if index > 0 { Divider().padding(.leading, 16) }
                    HStack(alignment: .top, spacing: 16) {
                        Text(row.label).foregroundStyle(.secondary)
                        Spacer(minLength: 8)
                        Text(row.value).multilineTextAlignment(.trailing)
                    }
                    .padding(16)
                }
            }
            .card(padding: 0)
        }
    }

    private var rows: [(label: String, value: String)] {
        var rows = [
            ("Car", draft.title),
            ("Odometer", "\(draft.odometer?.formatted() ?? "–") \(draft.unit.symbol)"),
            ("Powertrain", powertrain),
            ("Driving", draft.driving.label),
        ]
        if draft.fuel.hasEngine { rows.append(("Last oil change", oilChange)) }
        if !draft.nickname.trimmed.isEmpty { rows.append(("Nickname", draft.nickname.trimmed)) }
        if !draft.notes.trimmed.isEmpty { rows.append(("Notes", draft.notes.trimmed)) }
        return rows
    }

    private var powertrain: String {
        draft.fuel == .electric
            ? "Electric · \(draft.drivetrain.short)"
            : "\(draft.fuel.label) · \(draft.transmission.label) · \(draft.drivetrain.short)"
    }

    private var oilChange: String {
        guard draft.knowsLastOilChange, let odometer = draft.lastOilOdometer else { return "Not sure" }
        return "\(draft.lastOilDate.formatted(date: .abbreviated, time: .omitted)) at \(odometer.formatted()) \(draft.unit.symbol)"
    }

}

// MARK: - VIN lookup

struct VINLookupView: View {
    var onUse: (NHTSAClient.VINResult, String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var vin = ""
    @State private var result: NHTSAClient.VINResult?
    @State private var errorMessage: String?
    @State private var loading = false

    private var cleaned: String { vin.uppercased().filter { $0.isASCII && ($0.isLetter || $0.isNumber) } }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 18) {
                StepHeader(
                    title: "Look up by VIN",
                    subtitle: "The 17-character VIN is on your registration, your insurance card, and the corner of the windshield."
                )
                TextField("e.g. 2HGFC2F59GH123456", text: $vin)
                    .font(.system(.title3, design: .monospaced))
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .padding(14)
                    .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .onChange(of: vin) { _, _ in
                        result = nil
                        errorMessage = nil
                    }
                Text("\(cleaned.count) of 17 characters")
                    .font(.caption)
                    .foregroundStyle(cleaned.count == 17 ? Color.accentColor : Color.secondary)

                if let result {
                    VStack(alignment: .leading, spacing: 12) {
                        Label("Found it", systemImage: "checkmark.circle.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.accentColor)
                        Text("\(String(result.year)) \(result.make) \(result.model)").font(.title3.bold())
                        let extras = [result.fuel?.label, result.transmission?.label, result.drivetrain?.short].compactMap { $0 }
                        if !extras.isEmpty {
                            Text(extras.joined(separator: " · ")).foregroundStyle(.secondary)
                        }
                        Button("Use this car") { onUse(result, cleaned) }
                            .buttonStyle(.primaryPill)
                    }
                    .card()
                }
                if let errorMessage {
                    Label(errorMessage, systemImage: "exclamationmark.circle.fill")
                        .font(.subheadline)
                        .foregroundStyle(.red)
                }
                Spacer()
                if result == nil {
                    Button {
                        Task { await lookUp() }
                    } label: {
                        if loading { ProgressView().tint(.white) } else { Text("Look up") }
                    }
                    .buttonStyle(.primaryPill)
                    .disabled(cleaned.count != 17 || loading)
                }
            }
            .padding(20)
            .background(Theme.background)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }

    private func lookUp() async {
        loading = true
        errorMessage = nil
        do {
            result = try await NHTSAClient().decodeVIN(cleaned)
        } catch {
            errorMessage = error.localizedDescription
        }
        loading = false
    }
}
