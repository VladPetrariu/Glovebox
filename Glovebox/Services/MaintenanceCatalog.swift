import Foundation

/// How often a service is due. Distances come in matched km/mile pairs so neither unit gets odd numbers.
struct Interval: Hashable {
    var km: Int?
    var miles: Int?
    var months: Int?

    static func every(km: Int? = nil, miles: Int? = nil, months: Int? = nil) -> Interval {
        Interval(km: km, miles: miles, months: months)
    }

    func distance(in unit: OdometerUnit) -> Int? { unit == .km ? km : miles }

    /// "Every 8,000 km or 6 months", "Every year"
    func describe(in unit: OdometerUnit) -> String {
        var parts: [String] = []
        if let distance = distance(in: unit) { parts.append("\(distance.formatted()) \(unit.symbol)") }
        if let months {
            switch months {
            case 1: parts.append("month")
            case 12: parts.append("year")
            case let m where m % 12 == 0: parts.append("\(m / 12) years")
            default: parts.append("\(months) months")
            }
        }
        return parts.isEmpty ? "" : "Every " + parts.joined(separator: " or ")
    }
}

/// What Glovebox assumes about a service that has never been logged.
enum UnknownHistory: Hashable {
    /// Quick checks and oil changes: once the car is past the first interval, it's due now.
    case dueNow
    /// Routine work: start counting from the day the car was added.
    case startFromToday
    /// Big services where a missed one is expensive: past the first interval, flag "No record yet".
    case askAboutIt
}

struct MaintenanceTask: Hashable, Identifiable {
    let key: String
    let title: String
    let symbol: String
    let why: String
    let howTo: String
    let normal: Interval
    /// The manufacturer-style "severe service" interval for tough conditions.
    let tough: Interval
    var whenUnknown: UnknownHistory = .startFromToday
    var isSelfCheck = false
    var canHide = false
    /// Complaint areas that, when common for the model, make Glovebox use the tough interval.
    var relatedAreas: [TroubleArea] = []

    var id: String { key }
}

/// Standard service intervals, based on typical published manufacturer schedules.
/// They're general guidance: the owner's manual for a specific car comes first.
enum MaintenanceCatalog {
    static func tasks(for car: CarSpec) -> [MaintenanceTask] {
        var tasks = [monthlyCheck(fuel: car.fuel)]
        if car.fuel.hasEngine {
            tasks.append(oil(diesel: car.fuel == .diesel))
            tasks.append(engineAirFilter)
            tasks.append(coolant)
            tasks.append(timingBelt)
            tasks.append(transmissionFluid(car.transmission))
            if car.fuel != .diesel { tasks.append(sparkPlugs(modelYear: car.year)) }
            if car.drivetrain != .fwd { tasks.append(differential(car.drivetrain)) }
        }
        switch car.fuel {
        case .diesel: tasks.append(fuelFilter)
        case .hybrid: tasks.append(hybridBattery)
        case .electric: tasks.append(evBattery)
        case .gas: break
        }
        tasks += [tireRotation, brakeInspection, brakeFluid, cabinFilter, batteryTest, chassisCheck, wipers]
        return tasks
    }

    static func monthlyCheck(fuel: FuelType) -> MaintenanceTask {
        let steps = fuel.hasEngine
            ? """
              With the car parked and cold:
              • Set the tire pressures to the numbers on the driver's door sticker.
              • Pull the oil dipstick: the level should sit between the two marks.
              • Check the coolant tank is between MIN and MAX.
              • Top up the washer fluid.
              • Turn on the lights and walk around the car.
              """
            : """
              With the car parked:
              • Set the tire pressures to the numbers on the driver's door sticker.
              • Look for nails, bulges or uneven wear on the tires.
              • Check the coolant and washer fluid levels under the hood.
              • Turn on the lights and walk around the car.
              """
        return MaintenanceTask(
            key: "monthly-check",
            title: "Monthly walk-around",
            symbol: "checklist",
            why: "Five minutes a month catches low tires, leaks and burnt-out bulbs before they turn into bigger repairs.",
            howTo: steps,
            normal: .every(months: 1),
            tough: .every(months: 1),
            whenUnknown: .dueNow,
            isSelfCheck: true
        )
    }

    static func oil(diesel: Bool) -> MaintenanceTask {
        MaintenanceTask(
            key: "oil",
            title: "Oil and filter change",
            symbol: "oilcan.fill",
            why: "Oil keeps the engine's moving parts from grinding together. Old oil breaks down and leaves sludge, the most common cause of early engine wear. Many oil-life monitors stretch changes to 12,000 km or more; changing sooner is cheap insurance if you plan to keep the car.",
            howTo: "Use the oil grade printed on the oil filler cap or in your owner's manual (for example 0W-20). Keep every receipt: a full oil-change history is the best proof of care when you sell.",
            normal: diesel ? .every(km: 10_000, miles: 6_000, months: 6) : .every(km: 8_000, miles: 5_000, months: 6),
            tough: diesel ? .every(km: 6_000, miles: 4_000, months: 4) : .every(km: 5_000, miles: 3_000, months: 4),
            whenUnknown: .dueNow,
            relatedAreas: [.engine]
        )
    }

    static let tireRotation = MaintenanceTask(
        key: "tire-rotation",
        title: "Tire rotation",
        symbol: "arrow.triangle.2.circlepath",
        why: "Front and rear tires wear differently. Rotating them evens out the wear, so the set lasts longer and the car grips evenly.",
        howTo: "An easy time to do it is the seasonal swap between winter and summer tires. Check the tread too: grip in rain and snow drops quickly below about 4/32\" (3 mm), and the legal minimum is 2/32\" (1.6 mm).",
        normal: .every(km: 10_000, miles: 6_000, months: 6),
        tough: .every(km: 8_000, miles: 5_000, months: 6),
        relatedAreas: [.tires]
    )

    static let brakeInspection = MaintenanceTask(
        key: "brake-inspection",
        title: "Brake inspection",
        symbol: "exclamationmark.brakesignal",
        why: "Pads and rotors wear with every stop, and calipers can seize where roads are salted in winter.",
        howTo: "Listen for squealing or grinding, and notice if the pedal feels soft or the car pulls to one side when you brake. Ask the shop to measure the pads and to clean and lubricate the calipers.",
        normal: .every(km: 20_000, miles: 12_000, months: 12),
        tough: .every(km: 15_000, miles: 10_000, months: 12),
        relatedAreas: [.brakes]
    )

    static let brakeFluid = MaintenanceTask(
        key: "brake-fluid",
        title: "Brake fluid flush",
        symbol: "drop.triangle",
        why: "Brake fluid soaks up water from the air. Over time that lowers its boiling point and corrodes the brake lines from the inside.",
        howTo: "Look at the brake fluid reservoir under the hood: fresh fluid is clear to light amber, old fluid is dark brown.",
        normal: .every(months: 36),
        tough: .every(months: 24),
        whenUnknown: .askAboutIt,
        relatedAreas: [.brakes]
    )

    static let engineAirFilter = MaintenanceTask(
        key: "engine-air-filter",
        title: "Engine air filter",
        symbol: "wind",
        why: "A clogged filter starves the engine of air and lets dust reach the cylinders.",
        howTo: "Usually a five-minute job: unclip the airbox lid and hold the filter up to a light. If you can't see light through it, replace it.",
        normal: .every(km: 24_000, miles: 15_000, months: 24),
        tough: .every(km: 15_000, miles: 10_000, months: 12)
    )

    static let cabinFilter = MaintenanceTask(
        key: "cabin-filter",
        title: "Cabin air filter",
        symbol: "air.purifier",
        why: "It cleans the air you breathe inside the car and keeps the heater, A/C and defroster blowing strongly.",
        howTo: "In most cars it sits right behind the glovebox. Weak airflow, windows that fog up, or a musty smell mean it's due.",
        normal: .every(km: 24_000, miles: 15_000, months: 12),
        tough: .every(km: 15_000, miles: 10_000, months: 12),
        relatedAreas: [.visibility]
    )

    static let batteryTest = MaintenanceTask(
        key: "battery-test",
        title: "12-volt battery test",
        symbol: "minus.plus.batteryblock",
        why: "Cold mornings are hard on batteries. A load test before winter shows if yours is about to fail, before it leaves you stranded.",
        howTo: "Many parts stores test batteries for free. Most last 4 to 6 years. White or green crust on the terminals means they need cleaning.",
        normal: .every(months: 12),
        tough: .every(months: 12),
        relatedAreas: [.electrical]
    )

    static let coolant = MaintenanceTask(
        key: "coolant",
        title: "Coolant change",
        symbol: "thermometer.snowflake",
        why: "Coolant keeps the engine from overheating in summer and freezing in winter, and protects the cooling system from corrosion.",
        howTo: "With the engine cold, the level in the overflow tank should sit between MIN and MAX. Never open the radiator cap on a hot engine.",
        normal: .every(km: 100_000, miles: 60_000, months: 60),
        tough: .every(km: 80_000, miles: 50_000, months: 48),
        whenUnknown: .askAboutIt,
        relatedAreas: [.engine]
    )

    static func transmissionFluid(_ transmission: Transmission) -> MaintenanceTask {
        let title: String
        let normal: Interval
        let tough: Interval
        switch transmission {
        case .automatic:
            title = "Automatic transmission fluid"
            normal = .every(km: 60_000, miles: 40_000, months: 60)
            tough = .every(km: 45_000, miles: 30_000, months: 48)
        case .cvt:
            title = "CVT fluid"
            normal = .every(km: 50_000, miles: 30_000, months: 48)
            tough = .every(km: 40_000, miles: 25_000, months: 36)
        case .dualClutch:
            title = "Dual-clutch transmission fluid"
            normal = .every(km: 60_000, miles: 40_000, months: 48)
            tough = .every(km: 50_000, miles: 30_000, months: 36)
        case .manual:
            title = "Manual gearbox oil"
            normal = .every(km: 80_000, miles: 50_000, months: 60)
            tough = .every(km: 60_000, miles: 40_000, months: 48)
        }
        let howTo = transmission == .manual
            ? "Warning signs are grinding or notchy shifts and a clutch that slips. Ask for a gear oil change with the oil named in your owner's manual."
            : "Warning signs are slipping, late or harsh shifts, a shudder when pulling away, or a burnt smell. Ask for a drain and fill with the exact fluid named in your owner's manual."
        return MaintenanceTask(
            key: "transmission-fluid",
            title: title,
            symbol: "gearshape.2.fill",
            why: "Transmission fluid cools and lubricates the gears and clutches. Many manuals call it \"lifetime\" fluid, but fresh fluid costs far less than a rebuilt transmission if you plan to keep the car.",
            howTo: howTo,
            normal: normal,
            tough: tough,
            whenUnknown: .askAboutIt,
            relatedAreas: [.transmission]
        )
    }

    static func sparkPlugs(modelYear: Int) -> MaintenanceTask {
        let modern = modelYear >= 2005
        return MaintenanceTask(
            key: "spark-plugs",
            title: "Spark plugs",
            symbol: "bolt.fill",
            why: "Worn plugs cause misfires, rough idling and worse fuel economy.",
            howTo: modern
                ? "Most engines from the last 20 years use iridium or platinum plugs rated for about 100,000 km (60,000 mi). A rough idle or a flashing check-engine light can mean a misfire."
                : "Older engines often use copper plugs that wear out sooner, around 50,000 km (30,000 mi). A rough idle or a flashing check-engine light can mean a misfire.",
            normal: modern ? .every(km: 100_000, miles: 60_000) : .every(km: 50_000, miles: 30_000),
            tough: modern ? .every(km: 100_000, miles: 60_000) : .every(km: 50_000, miles: 30_000),
            whenUnknown: .askAboutIt
        )
    }

    static let timingBelt = MaintenanceTask(
        key: "timing-belt",
        title: "Timing belt (if your engine has one)",
        symbol: "arrow.2.circlepath.circle",
        why: "On engines with a timing belt, a snapped belt can wreck the engine in an instant. Many newer engines use a timing chain instead, which usually lasts the life of the car.",
        howTo: "Check your owner's manual, or ask a mechanic, whether your engine has a belt or a chain. If it's a chain, tap \"Doesn't apply to my car\" below.",
        normal: .every(km: 105_000, miles: 65_000, months: 84),
        tough: .every(km: 90_000, miles: 55_000, months: 72),
        whenUnknown: .askAboutIt,
        canHide: true
    )

    static let chassisCheck = MaintenanceTask(
        key: "chassis-check",
        title: "Belts, hoses and suspension check",
        symbol: "wrench.and.screwdriver.fill",
        why: "Rubber belts and hoses crack with age, and worn suspension parts make the car wander and chew through tires.",
        howTo: "Ask for it with an oil change. Between visits, listen for clunks over bumps, and notice if the car pulls to one side or the steering wheel sits off-centre.",
        normal: .every(km: 20_000, miles: 12_000, months: 12),
        tough: .every(km: 15_000, miles: 10_000, months: 12),
        relatedAreas: [.steering, .suspension]
    )

    static let wipers = MaintenanceTask(
        key: "wipers",
        title: "Wiper blades",
        symbol: "windshield.front.and.wiper",
        why: "Sun and ice harden the rubber. Seeing clearly in rain and slush is a safety item.",
        howTo: "Replace them if they streak, skip or chatter. Fall is a good time, before the first snow.",
        normal: .every(months: 12),
        tough: .every(months: 12),
        relatedAreas: [.visibility]
    )

    static func differential(_ drivetrain: Drivetrain) -> MaintenanceTask {
        MaintenanceTask(
            key: "differential",
            title: drivetrain == .rwd ? "Rear differential fluid" : "Differential and transfer case fluid",
            symbol: "gearshape.fill",
            why: "The gears that send power to the wheels sit in their own oil, which wears out, especially on all-wheel-drive cars and when towing.",
            howTo: "A whine or hum that rises with speed can point to a worn differential. Ask the shop to change the fluid with the type named in your owner's manual.",
            normal: .every(km: 80_000, miles: 50_000, months: 60),
            tough: .every(km: 50_000, miles: 30_000, months: 48),
            whenUnknown: .askAboutIt,
            relatedAreas: [.transmission]
        )
    }

    static let fuelFilter = MaintenanceTask(
        key: "fuel-filter",
        title: "Fuel filter",
        symbol: "fuelpump.fill",
        why: "Diesel injectors are precise and expensive. The fuel filter catches the water and dirt that would ruin them.",
        howTo: "If your engine has a water separator, drain it as your manual describes. Use winter-blend diesel when it's cold.",
        normal: .every(km: 30_000, miles: 20_000, months: 24),
        tough: .every(km: 20_000, miles: 12_000, months: 12),
        whenUnknown: .askAboutIt,
        relatedAreas: [.fuel]
    )

    static let hybridBattery = MaintenanceTask(
        key: "hybrid-battery",
        title: "Hybrid battery cooling check",
        symbol: "battery.100.bolt",
        why: "The hybrid battery has a cooling fan and filter that clog with dust and pet hair. A battery that runs hot wears out faster.",
        howTo: "Find the battery's air vent (often beside or under the rear seat) and keep it clear. Ask for a hybrid system health check with a scan tool.",
        normal: .every(km: 30_000, miles: 20_000, months: 24),
        tough: .every(km: 20_000, miles: 12_000, months: 12),
        relatedAreas: [.hybrid]
    )

    static let evBattery = MaintenanceTask(
        key: "ev-battery",
        title: "Battery and charging check",
        symbol: "bolt.car.fill",
        why: "The battery is the most expensive part of an EV. A yearly check catches cooling or charging problems early.",
        howTo: "Day to day, avoid leaving the car at 100% or below 10% for long. Note your full-charge range each season; a sudden drop is worth a visit.",
        normal: .every(months: 12),
        tough: .every(months: 12),
        relatedAreas: [.electrical]
    )
}
