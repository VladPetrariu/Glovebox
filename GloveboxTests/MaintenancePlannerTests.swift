import Foundation
import Testing
@testable import Glovebox

/// The planner runs on a fixed date and a UTC calendar so every expected date is exact.
@Suite("Maintenance planner")
struct MaintenancePlannerTests {
    let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    var now: Date { date(2026, 12, 3) }
    var planner: MaintenancePlanner { MaintenancePlanner(now: now, calendar: calendar) }

    // MARK: - Oil

    @Test func oilIsOverdueOncePastItsDistance() throws {
        let car = spec()
        let oil = try #require(plan(car, history: [event("oil", date(2026, 10, 3), 123_400)])["oil"])

        #expect(oil.status == .overdue)
        #expect(oil.dueOdometer == 131_400)  // 123,400 + 8,000 km
        #expect(oil.dueDate == date(2027, 4, 3))  // or 6 months
        #expect(!oil.usesToughInterval)
        #expect(oil.dueText(for: car, now: now) == "Overdue by \(1_000.formatted()) km")
    }

    @Test func toughDrivingUsesTheSevereServiceInterval() throws {
        let car = spec(driving: .severe)
        let oil = try #require(plan(car, history: [event("oil", date(2026, 10, 3), 123_400)])["oil"])

        #expect(oil.usesToughInterval)
        #expect(oil.interval == MaintenanceCatalog.oil(diesel: false).tough)
        #expect(oil.dueOdometer == 128_400)  // 123,400 + 5,000 km
        #expect(oil.dueDate == date(2027, 2, 3))  // or 4 months
    }

    @Test func statusFollowsDistanceAndDate() throws {
        let car = spec()
        let cases: [(ServiceEvent, MaintenanceStatus)] = [
            (event("oil", date(2026, 11, 3), 130_000), .upcoming),  // due at 138,000 km, May 2027
            (event("oil", date(2026, 11, 3), 124_900), .dueSoon),   // 500 km left
            (event("oil", date(2026, 6, 20), 132_000), .dueSoon),   // due Dec 20, 17 days away
            (event("oil", date(2026, 5, 1), 131_000), .overdue),    // was due Nov 1
        ]
        for (record, expected) in cases {
            let oil = try #require(plan(car, history: [record])["oil"])
            #expect(oil.status == expected, "Oil logged at \(record.odometer) km on \(record.date)")
        }
    }

    @Test func theLatestRecordCounts() throws {
        let history = [event("oil", date(2026, 3, 3), 110_000), event("oil", date(2026, 11, 3), 130_000)]
        let oil = try #require(plan(spec(), history: history)["oil"])
        #expect(oil.lastDone?.odometer == 130_000)
        #expect(oil.dueOdometer == 138_000)
    }

    // MARK: - Which tasks a car gets

    @Test func electricCarsSkipEngineServices() {
        let keys = Set(plan(spec(fuel: .electric)).keys)
        #expect(!keys.contains("oil"))
        #expect(!keys.contains("spark-plugs"))
        #expect(!keys.contains("transmission-fluid"))
        #expect(keys.contains("ev-battery"))
        #expect(keys.contains("tire-rotation"))
    }

    @Test func tasksDependOnFuelAndDrivetrain() {
        #expect(plan(spec(drivetrain: .awd)).keys.contains("differential"))
        #expect(!plan(spec(drivetrain: .fwd)).keys.contains("differential"))
        #expect(plan(spec(fuel: .diesel)).keys.contains("fuel-filter"))
        #expect(!plan(spec(fuel: .diesel)).keys.contains("spark-plugs"))
        #expect(plan(spec(fuel: .hybrid)).keys.contains("hybrid-battery"))
    }

    @Test func toughIntervalsAreNeverLongerThanNormalOnes() {
        for fuel in FuelType.allCases {
            for transmission in Transmission.allCases {
                for drivetrain in Drivetrain.allCases {
                    let tasks = MaintenanceCatalog.tasks(for: spec(fuel: fuel, transmission: transmission, drivetrain: drivetrain))
                    #expect(Set(tasks.map(\.key)).count == tasks.count, "Duplicate task keys")
                    for task in tasks {
                        for (tough, normal) in [(task.tough.km, task.normal.km), (task.tough.miles, task.normal.miles), (task.tough.months, task.normal.months)] {
                            if let tough, let normal { #expect(tough <= normal, "\(task.key)") }
                        }
                    }
                }
            }
        }
    }

    // MARK: - Owner complaints

    @Test func commonComplaintsTightenTheRelatedService() throws {
        let history = [event("transmission-fluid", date(2025, 12, 3), 100_000)]
        let common = insights([AreaCount(area: .transmission, count: 120, share: 0.30)])
        let rare = insights([AreaCount(area: .transmission, count: 20, share: 0.05)])

        let tightened = try #require(plan(spec(), history: history, insights: common)["transmission-fluid"])
        #expect(tightened.usesToughInterval)
        #expect(tightened.modelFlags.map(\.area) == [.transmission])
        #expect(tightened.dueOdometer == 140_000)  // CVT: 40,000 km instead of 50,000

        let normal = try #require(plan(spec(), history: history, insights: rare)["transmission-fluid"])
        #expect(!normal.usesToughInterval)
        #expect(normal.modelFlags.isEmpty)
        #expect(normal.dueOdometer == 150_000)
    }

    // MARK: - Services with no record

    @Test func bigServicesPastTheirFirstIntervalAskForARecord() throws {
        let items = plan(spec())  // a 2016 car at 132,400 km with nothing logged
        for key in ["brake-fluid", "transmission-fluid", "coolant"] {
            let item = try #require(items[key])
            #expect(item.status == .noRecord, "\(key)")
            #expect(item.dueOdometer == nil && item.dueDate == nil && item.projectedDate == nil, "\(key)")
        }
    }

    @Test func newCarsCountFromWhenTheyWereNew() throws {
        let items = plan(spec(year: 2026, odometer: 3_000))
        let brakeFluid = try #require(items["brake-fluid"])
        #expect(brakeFluid.status == .upcoming)
        #expect(brakeFluid.dueDate == date(2029, 1, 1))  // 36 months from Jan 1 of the model year

        let transmission = try #require(items["transmission-fluid"])
        #expect(transmission.dueOdometer == 50_000)
    }

    @Test func checksAndOilChangesWithNoRecordAreDueNow() throws {
        let items = plan(spec())
        let walkAround = try #require(items["monthly-check"])
        #expect(walkAround.isDueNow)
        #expect(walkAround.status == .dueSoon)
        #expect(walkAround.projectedDate == now)

        let oil = try #require(items["oil"])
        #expect(oil.isDueNow)
        #expect(oil.dueText(for: spec(), now: now) == "Due now")
    }

    @Test func routineServicesCountFromWhenTheCarWasAdded() throws {
        let car = spec(addedAt: date(2026, 10, 3), odometerWhenAdded: 130_000)
        let rotation = try #require(plan(car)["tire-rotation"])
        #expect(rotation.dueOdometer == 140_000)  // 130,000 + 10,000 km
        #expect(rotation.dueDate == date(2027, 4, 3))  // or 6 months
        #expect(rotation.status == .upcoming)
    }

    // MARK: - Miles

    @Test func milesUseMileIntervalsAndThresholds() throws {
        let car = spec(odometer: 82_000, unit: .mi)
        let oil = try #require(plan(car, history: [event("oil", date(2026, 10, 3), 77_800)])["oil"])
        #expect(oil.dueOdometer == 82_800)  // 5,000 miles
        #expect(oil.status == .upcoming)  // 800 mi left is outside the 600 mi "soon" window...

        let inKm = spec(odometer: 82_000, unit: .km)
        let kmOil = try #require(plan(inKm, history: [event("oil", date(2026, 10, 3), 74_800)])["oil"])
        #expect(kmOil.dueOdometer == 82_800)
        #expect(kmOil.status == .dueSoon)  // ...but 800 km is inside the 1,000 km one
    }

    // MARK: - Projected dates and order

    @Test func averageDistancePerMonthIsClamped() {
        #expect(planner.monthlyDistance(for: spec()) == 132_400.0 / 131.0)  // 131 months since Jan 2016
        #expect(planner.monthlyDistance(for: spec(odometer: 1_000_000)) == 5_000)
        #expect(planner.monthlyDistance(for: spec(year: 2027, odometer: 500)) == 1_300)  // too new to tell
        #expect(planner.monthlyDistance(for: spec(year: 2027, odometer: 500, unit: .mi)) == 800)
    }

    @Test func projectsTheDueDateFromDistanceDriven() throws {
        // 600 km left at about 1,011 km a month is 18 days, well before the 6-month date.
        let oil = try #require(plan(spec(), history: [event("oil", date(2026, 11, 3), 125_000)])["oil"])
        #expect(oil.projectedDate == date(2026, 12, 21))
    }

    @Test func ordersByUrgencyThenDateThenOdometer() throws {
        let tasks = Dictionary(uniqueKeysWithValues: MaintenanceCatalog.tasks(for: spec()).map { ($0.key, $0) })
        func item(_ key: String, _ status: MaintenanceStatus, projected: Date?, odometer: Int?) throws -> PlanItem {
            let task = try #require(tasks[key])
            return PlanItem(
                task: task, interval: task.normal, usesToughInterval: false, modelFlags: [], lastDone: nil,
                dueOdometer: odometer, dueDate: nil, projectedDate: projected, status: status
            )
        }
        let sameDay = date(2027, 12, 3)
        let items = [
            try item("cabin-filter", .upcoming, projected: sameDay, odometer: 168_000),
            try item("wipers", .upcoming, projected: sameDay, odometer: nil),
            try item("brake-inspection", .upcoming, projected: sameDay, odometer: 163_000),
            try item("tire-rotation", .upcoming, projected: date(2027, 6, 3), odometer: 170_000),
            try item("oil", .overdue, projected: now, odometer: 131_400),
        ]
        let order = items.sorted(by: MaintenancePlanner.order).map(\.task.key)
        #expect(order == ["oil", "tire-rotation", "brake-inspection", "cabin-filter", "wipers"])
    }

    // MARK: - Helpers

    func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day))!
    }

    func spec(
        year: Int = 2016, odometer: Int = 132_400, unit: OdometerUnit = .km, fuel: FuelType = .gas,
        transmission: Transmission = .cvt, drivetrain: Drivetrain = .fwd, driving: DrivingStyle = .normal,
        addedAt: Date? = nil, odometerWhenAdded: Int? = nil
    ) -> CarSpec {
        CarSpec(
            year: year, odometer: odometer, unit: unit, fuel: fuel, transmission: transmission,
            drivetrain: drivetrain, driving: driving, addedAt: addedAt ?? now,
            odometerWhenAdded: odometerWhenAdded ?? odometer
        )
    }

    func event(_ key: String, _ date: Date, _ odometer: Int) -> ServiceEvent {
        ServiceEvent(taskKey: key, date: date, odometer: odometer)
    }

    func insights(_ areas: [AreaCount]) -> ModelInsights {
        ModelInsights(recalls: [], complaintCount: 400, areas: areas, fetchedAt: now)
    }

    func plan(_ car: CarSpec, history: [ServiceEvent] = [], insights: ModelInsights? = nil) -> [String: PlanItem] {
        Dictionary(uniqueKeysWithValues: planner.plan(for: car, history: history, insights: insights).map { ($0.task.key, $0) })
    }
}
