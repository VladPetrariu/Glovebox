import Foundation

enum OdometerUnit: String, Codable, CaseIterable, Identifiable {
    case km, mi

    var id: String { rawValue }
    var symbol: String { self == .km ? "km" : "mi" }
    var name: String { self == .km ? "Kilometres" : "Miles" }
}

enum FuelType: String, Codable, CaseIterable, Identifiable {
    case gas, diesel, hybrid, electric

    var id: String { rawValue }
    var hasEngine: Bool { self != .electric }

    var label: String {
        switch self {
        case .gas: "Gas"
        case .diesel: "Diesel"
        case .hybrid: "Hybrid"
        case .electric: "Electric"
        }
    }

    var symbol: String {
        switch self {
        case .gas: "fuelpump.fill"
        case .diesel: "fuelpump"
        case .hybrid: "leaf.fill"
        case .electric: "bolt.car.fill"
        }
    }
}

enum Transmission: String, Codable, CaseIterable, Identifiable {
    case automatic, manual, cvt, dualClutch

    var id: String { rawValue }

    var label: String {
        switch self {
        case .automatic: "Automatic"
        case .manual: "Manual"
        case .cvt: "CVT"
        case .dualClutch: "Dual-clutch"
        }
    }

    var detail: String {
        switch self {
        case .automatic: "A regular automatic gearbox"
        case .manual: "You shift gears with a clutch pedal"
        case .cvt: "Continuously variable, with no distinct gears"
        case .dualClutch: "DSG, PDK, DCT and similar"
        }
    }
}

enum Drivetrain: String, Codable, CaseIterable, Identifiable {
    case fwd, rwd, awd, fourWD

    var id: String { rawValue }

    var short: String {
        switch self {
        case .fwd: "FWD"
        case .rwd: "RWD"
        case .awd: "AWD"
        case .fourWD: "4WD"
        }
    }

    var label: String {
        switch self {
        case .fwd: "Front-wheel drive"
        case .rwd: "Rear-wheel drive"
        case .awd: "All-wheel drive"
        case .fourWD: "Four-wheel drive (4x4)"
        }
    }
}

enum DrivingStyle: String, Codable, CaseIterable, Identifiable {
    case normal, severe

    var id: String { rawValue }

    var label: String {
        switch self {
        case .normal: "Mostly easy driving"
        case .severe: "Tough conditions"
        }
    }

    var detail: String {
        switch self {
        case .normal:
            "Regular commutes and highway trips in mild weather."
        case .severe:
            "Lots of short trips under 10 km, stop-and-go traffic, very cold winters or hot summers, towing, or gravel and dusty roads."
        }
    }

    var symbol: String {
        switch self {
        case .normal: "road.lanes"
        case .severe: "mountain.2.fill"
        }
    }
}
