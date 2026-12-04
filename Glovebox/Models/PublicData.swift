import Foundation

/// A safety recall from NHTSA for one year, make and model.
struct Recall: Codable, Hashable, Identifiable {
    var campaignNumber: String
    var component: String
    var summary: String
    var consequence: String
    var remedy: String
    var reportedOn: Date?
    var parkIt: Bool
    var parkOutside: Bool

    var id: String { campaignNumber }

    /// "ENGINE AND ENGINE COOLING:ENGINE" becomes "Engine and engine cooling". Generic groups use
    /// their most specific part instead, so "EQUIPMENT:OTHER:LABELS" becomes "Labels".
    var componentTitle: String {
        let parts = component.split(separator: ":").map { String($0).trimmed }.filter { !$0.isEmpty }
        guard var title = parts.first else { return "Safety recall" }
        if ["EQUIPMENT", "UNKNOWN OR OTHER"].contains(title.uppercased()),
           let specific = parts.dropFirst().last(where: { $0.uppercased() != "OTHER" }) {
            title = specific
        }
        return title.sentenceCasedKeepingAbbreviations
    }
}

/// How many owner complaints for a model mention one area of the car.
struct AreaCount: Codable, Hashable, Identifiable {
    var area: TroubleArea
    var count: Int
    /// Share of all complaints for the model that mention this area.
    var share: Double

    var id: TroubleArea { area }
}

/// Everything Glovebox learned from NHTSA about one year, make and model.
struct ModelInsights: Codable, Hashable {
    var recalls: [Recall]
    var complaintCount: Int
    /// Most-reported areas first.
    var areas: [AreaCount]
    var fetchedAt: Date

    /// Areas owners complain about often enough that Glovebox tightens the related services:
    /// among the top three, at least 10 complaints and at least 8% of all complaints.
    var notableAreas: [AreaCount] {
        areas.prefix(3).filter { $0.count >= 10 && $0.share >= 0.08 }
    }
}

/// NHTSA's complaint components, grouped into areas an owner understands.
enum TroubleArea: String, Codable, CaseIterable {
    case engine, transmission, steering, suspension, electrical, brakes, airbags, fuel, hybrid
    case tires, visibility, lights, body, speedControl, driverAssist, seats, locks

    /// Maps one NHTSA component ("SERVICE BRAKES", "ENGINE AND ENGINE COOLING:ENGINE") to an area.
    /// Returns nil for "UNKNOWN OR OTHER", "EQUIPMENT", and leftover fragments such as "HYDRAULIC"
    /// that appear because some component names contain commas.
    static func from(nhtsaComponent raw: String) -> TroubleArea? {
        let base = (raw.split(separator: ":").first.map(String.init) ?? raw).trimmed.uppercased()
        if base.hasPrefix("ENGINE") { return .engine }
        if base == "POWER TRAIN" { return .transmission }
        if base == "STEERING" { return .steering }
        if base == "SUSPENSION" { return .suspension }
        if base == "ELECTRICAL SYSTEM" { return .electrical }
        if base.hasPrefix("SERVICE BRAKES") || base == "PARKING BRAKE" { return .brakes }
        if base == "AIR BAGS" { return .airbags }
        if base.hasPrefix("FUEL") { return .fuel }
        if base.hasPrefix("HYBRID") { return .hybrid }
        if base == "TIRES" || base == "WHEELS" { return .tires }
        if base.hasPrefix("VISIBILITY") { return .visibility }
        if base == "EXTERIOR LIGHTING" || base == "INTERIOR LIGHTING" { return .lights }
        if base == "STRUCTURE" { return .body }
        if base.hasPrefix("VEHICLE SPEED CONTROL") || base.hasPrefix("ADAPTIVE CRUISE") { return .speedControl }
        if base.hasPrefix("ELECTRONIC STABILITY")
            || ["FORWARD COLLISION AVOIDANCE", "LANE DEPARTURE", "BACK OVER PREVENTION", "TRACTION CONTROL SYSTEM"].contains(base) {
            return .driverAssist
        }
        if base.hasPrefix("SEAT") || base == "CHILD SEAT" { return .seats }
        if base.hasPrefix("LATCHES") { return .locks }
        return nil
    }

    var title: String {
        switch self {
        case .engine: "Engine and cooling"
        case .transmission: "Transmission and drivetrain"
        case .steering: "Steering"
        case .suspension: "Suspension"
        case .electrical: "Electrical system"
        case .brakes: "Brakes"
        case .airbags: "Airbags"
        case .fuel: "Fuel system"
        case .hybrid: "Hybrid system"
        case .tires: "Tires and wheels"
        case .visibility: "Wipers, defrost and visibility"
        case .lights: "Lights"
        case .body: "Body and structure"
        case .speedControl: "Cruise and speed control"
        case .driverAssist: "Driver-assist systems"
        case .seats: "Seats and seat belts"
        case .locks: "Doors, latches and locks"
        }
    }

    var symbol: String {
        switch self {
        case .engine: "engine.combustion.fill"
        case .transmission: "gearshape.2.fill"
        case .steering: "steeringwheel"
        case .suspension: "car.side.fill"
        case .electrical: "bolt.fill"
        case .brakes: "exclamationmark.brakesignal"
        case .airbags: "exclamationmark.shield.fill"
        case .fuel: "fuelpump.fill"
        case .hybrid: "leaf.fill"
        case .tires: "tirepressure"
        case .visibility: "windshield.front.and.wiper"
        case .lights: "lightbulb.fill"
        case .body: "car.fill"
        case .speedControl: "speedometer"
        case .driverAssist: "dot.radiowaves.left.and.right"
        case .seats: "figure.seated.seatbelt"
        case .locks: "lock.fill"
        }
    }

    /// What to do about it, in one or two sentences.
    var advice: String {
        switch self {
        case .engine: "Keep oil changes on time and watch the temperature gauge. Ask about leaks or oil burning at each service."
        case .transmission: "Don't skip transmission fluid changes, and get slipping or harsh shifts checked early."
        case .steering: "Have the steering checked if it feels stiff, clunks, or wanders on the highway."
        case .suspension: "Listen for clunks over bumps and watch for uneven tire wear."
        case .electrical: "Test the battery each fall and get flickering lights or warning lights scanned."
        case .brakes: "Have the brakes looked at with every tire swap, and never ignore a soft pedal or grinding."
        case .airbags: "An airbag light means they may not deploy. Get it scanned right away and check for open recalls."
        case .fuel: "Watch for fuel smells or hard starts, and get them checked promptly."
        case .hybrid: "Keep the hybrid battery's air vent clear and ask for a hybrid system check each year."
        case .tires: "Check pressures monthly and look for bulges, cracks or uneven wear."
        case .visibility: "Replace wiper blades yearly and make sure the defroster clears the glass quickly."
        case .lights: "Walk around the car with the lights on once a month."
        case .body: "Look underneath for rust each spring, especially after a salty winter."
        case .speedControl: "If the car surges or cruise control misbehaves, get it scanned."
        case .driverAssist: "Keep the cameras and sensors clean, and get any warning light scanned."
        case .seats: "Check that every belt latches and retracts smoothly."
        case .locks: "Make sure every door, the hood and the trunk latch firmly."
        }
    }
}

extension String {
    /// "exterior lighting" becomes "Exterior lighting".
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }

    /// NHTSA writes components in capitals. "ELECTRONIC STABILITY CONTROL (ESC)" becomes
    /// "Electronic stability control (ESC)": short abbreviations in brackets stay in capitals.
    var sentenceCasedKeepingAbbreviations: String {
        var result = lowercased().capitalizedFirst
        for match in matches(of: #/\([A-Z0-9]{2,6}\)/#) {
            let abbreviation = String(self[match.range])
            result = result.replacingOccurrences(of: abbreviation.lowercased(), with: abbreviation)
        }
        return result
    }
}
