import Foundation

/// The facts about a car the planner needs, as a plain value so it can be tested without SwiftData.
struct CarSpec: Hashable {
    var year: Int
    var odometer: Int
    var unit: OdometerUnit
    var fuel: FuelType
    var transmission: Transmission
    var drivetrain: Drivetrain
    var driving: DrivingStyle
    var addedAt: Date
    var odometerWhenAdded: Int
}

/// One logged service.
struct ServiceEvent: Hashable {
    var taskKey: String
    var date: Date
    var odometer: Int
}

enum MaintenanceStatus: Int, Comparable, CaseIterable {
    case overdue, dueSoon, noRecord, upcoming

    static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }

    var label: String {
        switch self {
        case .overdue: "Overdue"
        case .dueSoon: "Due soon"
        case .noRecord: "No record yet"
        case .upcoming: "Coming up"
        }
    }
}

struct PlanItem: Identifiable, Hashable {
    let task: MaintenanceTask
    let interval: Interval
    let usesToughInterval: Bool
    /// Complaint areas, common for this model, that made the planner use the tough interval.
    let modelFlags: [AreaCount]
    let lastDone: ServiceEvent?
    let dueOdometer: Int?
    let dueDate: Date?
    /// When the service is expected to come due, using the car's average distance per month.
    let projectedDate: Date?
    let status: MaintenanceStatus
    var isDueNow = false

    var id: String { task.key }
}

/// Turns a car, its service history and NHTSA's data for its model into a sorted maintenance plan.
struct MaintenancePlanner {
    var now: Date = .now
    var calendar: Calendar = .current

    func plan(for car: CarSpec, history: [ServiceEvent], insights: ModelInsights?) -> [PlanItem] {
        let notable = insights?.notableAreas ?? []
        let perMonth = monthlyDistance(for: car)
        return MaintenanceCatalog.tasks(for: car)
            .map { item(for: $0, car: car, history: history, notable: notable, perMonth: perMonth) }
            .sorted(by: Self.order)
    }

    /// Most urgent first, then soonest. Items due the same day (often several yearly items counted
    /// from the same date) go by whichever is due at the lower odometer reading, then by name.
    static func order(_ a: PlanItem, _ b: PlanItem) -> Bool {
        if a.status != b.status { return a.status < b.status }
        switch (a.projectedDate, b.projectedDate) {
        case let (x?, y?) where x != y: return x < y
        case (_?, nil): return true
        case (nil, _?): return false
        default: break
        }
        switch (a.dueOdometer, b.dueOdometer) {
        case let (x?, y?) where x != y: return x < y
        case (_?, nil): return true
        case (nil, _?): return false
        default: return a.task.title < b.task.title
        }
    }

    func item(for task: MaintenanceTask, car: CarSpec, history: [ServiceEvent], notable: [AreaCount], perMonth: Double) -> PlanItem {
        let flags = notable.filter { task.relatedAreas.contains($0.area) }
        let tough = car.driving == .severe || !flags.isEmpty
        let interval = tough ? task.tough : task.normal
        let distance = interval.distance(in: car.unit)
        let last = history
            .filter { $0.taskKey == task.key }
            .max { ($0.date, $0.odometer) < ($1.date, $1.odometer) }

        var dueOdometer: Int?
        var dueDate: Date?

        if let last {
            dueOdometer = distance.map { last.odometer + $0 }
            dueDate = interval.months.flatMap { calendar.date(byAdding: .month, value: $0, to: last.date) }
        } else {
            let pastFirstInterval = (distance.map { car.odometer >= $0 } ?? false)
                || (interval.months.map { monthsInService(car) >= $0 } ?? false)
            switch task.whenUnknown {
            case .dueNow where task.isSelfCheck || pastFirstInterval:
                return PlanItem(
                    task: task, interval: interval, usesToughInterval: tough, modelFlags: flags, lastDone: nil,
                    dueOdometer: nil, dueDate: nil, projectedDate: now, status: .dueSoon, isDueNow: true
                )
            case .askAboutIt where pastFirstInterval:
                return PlanItem(
                    task: task, interval: interval, usesToughInterval: tough, modelFlags: flags, lastDone: nil,
                    dueOdometer: nil, dueDate: nil, projectedDate: nil, status: .noRecord
                )
            case .startFromToday:
                dueOdometer = distance.map { car.odometerWhenAdded + $0 }
                dueDate = interval.months.flatMap { calendar.date(byAdding: .month, value: $0, to: car.addedAt) }
            default:
                // Not past the first interval yet, so count from when the car was new.
                dueOdometer = distance
                dueDate = interval.months.flatMap { calendar.date(byAdding: .month, value: $0, to: inServiceDate(for: car)) }
            }
        }

        return PlanItem(
            task: task,
            interval: interval,
            usesToughInterval: tough,
            modelFlags: flags,
            lastDone: last,
            dueOdometer: dueOdometer,
            dueDate: dueDate,
            projectedDate: projectedDate(dueOdometer: dueOdometer, dueDate: dueDate, car: car, perMonth: perMonth),
            status: status(dueOdometer: dueOdometer, dueDate: dueDate, car: car)
        )
    }

    func status(dueOdometer: Int?, dueDate: Date?, car: CarSpec) -> MaintenanceStatus {
        let soonDistance = car.unit == .km ? 1_000 : 600
        let soonDate = calendar.date(byAdding: .day, value: 30, to: now) ?? now
        if let dueOdometer, car.odometer >= dueOdometer { return .overdue }
        if let dueDate, dueDate <= now { return .overdue }
        if let dueOdometer, dueOdometer - car.odometer <= soonDistance { return .dueSoon }
        if let dueDate, dueDate <= soonDate { return .dueSoon }
        return .upcoming
    }

    func projectedDate(dueOdometer: Int?, dueDate: Date?, car: CarSpec, perMonth: Double) -> Date? {
        var candidates: [Date] = []
        if let dueDate { candidates.append(dueDate) }
        if let dueOdometer, perMonth > 0 {
            let days = Double(dueOdometer - car.odometer) / perMonth * 30.44
            if let date = calendar.date(byAdding: .day, value: Int(days.rounded()), to: now) { candidates.append(date) }
        }
        return candidates.min()
    }

    /// Average distance per month in the car's own unit, clamped to a sane range.
    /// New cars (under 6 months) use a typical Canadian average of about 15,600 km a year.
    func monthlyDistance(for car: CarSpec) -> Double {
        let months = monthsInService(car)
        let typical: Double = car.unit == .km ? 1_300 : 800
        guard months >= 6, car.odometer > 0 else { return typical }
        let observed = Double(car.odometer) / Double(months)
        let range: ClosedRange<Double> = car.unit == .km ? 300...5_000 : 200...3_000
        return min(max(observed, range.lowerBound), range.upperBound)
    }

    /// Glovebox assumes a car went into service on January 1 of its model year.
    func inServiceDate(for car: CarSpec) -> Date {
        calendar.date(from: DateComponents(year: car.year, month: 1, day: 1)) ?? now
    }

    func monthsInService(_ car: CarSpec) -> Int {
        max(0, calendar.dateComponents([.month], from: inServiceDate(for: car), to: now).month ?? 0)
    }
}

extension PlanItem {
    /// One line for a list row: "Overdue by 1,500 km", "Due at 138,000 km or by Jun 2027".
    func dueText(for car: CarSpec, now: Date = .now) -> String {
        let unit = car.unit.symbol
        if isDueNow { return "Due now" }
        switch status {
        case .noRecord:
            return "No record yet"
        case .overdue:
            if let dueOdometer, car.odometer >= dueOdometer {
                let over = car.odometer - dueOdometer
                return over == 0 ? "Due now" : "Overdue by \(over.formatted()) \(unit)"
            }
            if let dueDate { return "Overdue since \(Self.shortDate(dueDate, now: now))" }
            return "Overdue"
        case .dueSoon, .upcoming:
            var parts: [String] = []
            if let dueOdometer { parts.append("at \(dueOdometer.formatted()) \(unit)") }
            if let dueDate { parts.append("by \(Self.shortDate(dueDate, now: now))") }
            guard !parts.isEmpty else { return status.label }
            var text = "Due " + parts.joined(separator: " or ")
            if dueDate == nil, let projectedDate { text += ", around \(Self.shortDate(projectedDate, now: now))" }
            return text
        }
    }

    /// "Jan 4" when it's close, "Jun 2027" when it's further out.
    static func shortDate(_ date: Date, now: Date = .now) -> String {
        let days = abs(Calendar.current.dateComponents([.day], from: now, to: date).day ?? 0)
        return days < 60
            ? date.formatted(.dateTime.month(.abbreviated).day())
            : date.formatted(.dateTime.month(.abbreviated).year())
    }
}
