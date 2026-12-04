import Foundation
import SwiftData

@Model
final class Car {
    var id: UUID
    var ownerEmail: String
    var year: Int
    var make: String
    var model: String
    var nickname: String
    var vin: String
    var odometer: Int
    /// The reading when the car was added. Routine services with no record are scheduled from here.
    var startOdometer: Int
    var odometerUnitRaw: String
    var fuelRaw: String
    var transmissionRaw: String
    var drivetrainRaw: String
    var drivingRaw: String
    var notes: String
    var createdAt: Date
    var odometerUpdatedAt: Date
    /// Plan items the owner said don't apply (for example a timing belt on an engine with a chain).
    var hiddenTaskKeys: [String]
    /// NHTSA campaign numbers the owner marked as fixed or not affecting their VIN.
    var fixedRecallIDs: [String]
    /// Cached `ModelInsights` (recalls and complaint areas) as JSON.
    var insightsData: Data?
    @Relationship(deleteRule: .cascade, inverse: \ServiceRecord.car)
    var records: [ServiceRecord] = []

    init(
        ownerEmail: String,
        year: Int,
        make: String,
        model: String,
        nickname: String = "",
        vin: String = "",
        odometer: Int,
        unit: OdometerUnit,
        fuel: FuelType,
        transmission: Transmission,
        drivetrain: Drivetrain,
        driving: DrivingStyle,
        notes: String = "",
        createdAt: Date = .now
    ) {
        self.id = UUID()
        self.ownerEmail = ownerEmail
        self.year = year
        self.make = make
        self.model = model
        self.nickname = nickname
        self.vin = vin
        self.odometer = odometer
        self.startOdometer = odometer
        self.odometerUnitRaw = unit.rawValue
        self.fuelRaw = fuel.rawValue
        self.transmissionRaw = transmission.rawValue
        self.drivetrainRaw = drivetrain.rawValue
        self.drivingRaw = driving.rawValue
        self.notes = notes
        self.createdAt = createdAt
        self.odometerUpdatedAt = createdAt
        self.hiddenTaskKeys = []
        self.fixedRecallIDs = []
    }
}

extension Car {
    var unit: OdometerUnit { OdometerUnit(rawValue: odometerUnitRaw) ?? .km }
    var fuel: FuelType { FuelType(rawValue: fuelRaw) ?? .gas }
    var transmission: Transmission { Transmission(rawValue: transmissionRaw) ?? .automatic }
    var drivetrain: Drivetrain { Drivetrain(rawValue: drivetrainRaw) ?? .fwd }
    var driving: DrivingStyle { DrivingStyle(rawValue: drivingRaw) ?? .normal }

    /// "2016 Honda Civic"
    var title: String { "\(year) \(make) \(model)" }
    /// The nickname if there is one, otherwise "Honda Civic".
    var displayName: String { nickname.isEmpty ? "\(make) \(model)" : nickname }

    var insights: ModelInsights? {
        get { insightsData.flatMap { try? JSONDecoder().decode(ModelInsights.self, from: $0) } }
        set { insightsData = newValue.flatMap { try? JSONEncoder().encode($0) } }
    }

    var spec: CarSpec {
        CarSpec(
            year: year, odometer: odometer, unit: unit, fuel: fuel, transmission: transmission,
            drivetrain: drivetrain, driving: driving, addedAt: createdAt, odometerWhenAdded: startOdometer
        )
    }

    var history: [ServiceEvent] {
        records.map { ServiceEvent(taskKey: $0.taskKey, date: $0.date, odometer: $0.odometer) }
    }

    func plan(insights: ModelInsights?, now: Date = .now) -> [PlanItem] {
        MaintenancePlanner(now: now)
            .plan(for: spec, history: history, insights: insights)
            .filter { !hiddenTaskKeys.contains($0.task.key) }
    }

    func openRecalls(in insights: ModelInsights?) -> [Recall] {
        (insights?.recalls ?? []).filter { !fixedRecallIDs.contains($0.id) }
    }
}

@Model
final class ServiceRecord {
    var id: UUID
    var taskKey: String
    var title: String
    var date: Date
    var odometer: Int
    var note: String
    var car: Car?

    init(taskKey: String, title: String, date: Date, odometer: Int, note: String = "") {
        self.id = UUID()
        self.taskKey = taskKey
        self.title = title
        self.date = date
        self.odometer = odometer
        self.note = note
    }
}
