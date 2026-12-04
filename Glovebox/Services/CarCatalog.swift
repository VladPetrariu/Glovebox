import Foundation
import SwiftData

enum CarCatalog {
    /// Makes shown in the picker. Anything else can be typed in.
    static let popularMakes = [
        "Acura", "Alfa Romeo", "Audi", "BMW", "Buick", "Cadillac", "Chevrolet", "Chrysler", "Dodge", "Fiat",
        "Ford", "Genesis", "GMC", "Honda", "Hyundai", "Infiniti", "Jaguar", "Jeep", "Kia", "Land Rover",
        "Lexus", "Lincoln", "Lucid", "Mazda", "Mercedes-Benz", "Mini", "Mitsubishi", "Nissan", "Polestar",
        "Pontiac", "Porsche", "Ram", "Rivian", "Saturn", "Scion", "Smart", "Subaru", "Tesla", "Toyota",
        "Volkswagen", "Volvo",
    ]

    /// "HONDA" becomes "Honda", "MERCEDES-BENZ" becomes "Mercedes-Benz".
    static func displayName(forMake raw: String) -> String {
        popularMakes.first { $0.caseInsensitiveCompare(raw) == .orderedSame } ?? raw.capitalized
    }

    /// 17-character VINs started in 1981.
    static var years: [Int] {
        let current = Calendar.current.component(.year, from: .now)
        return Array((1981...(current + 1)).reversed())
    }
}

enum SampleData {
    /// A 2016 Honda Civic with a few past services, so the app can be tried without entering a car.
    @MainActor
    @discardableResult
    static func addCivic(ownerEmail: String, to context: ModelContext, now: Date = .now) -> Car {
        let car = Car(
            ownerEmail: ownerEmail, year: 2016, make: "Honda", model: "Civic", nickname: "Daily driver",
            odometer: 132_400, unit: .km, fuel: .gas, transmission: .cvt, drivetrain: .fwd, driving: .severe,
            notes: "Winter tires go on in November. Slight vibration at highway speed.", createdAt: now
        )
        context.insert(car)

        let past: [(key: String, title: String, monthsAgo: Int, odometer: Int)] = [
            ("oil", "Oil and filter change", 5, 125_900),
            ("tire-rotation", "Tire rotation", 7, 122_300),
            ("brake-inspection", "Brake inspection", 9, 121_000),
            ("battery-test", "12-volt battery test", 10, 120_400),
            ("transmission-fluid", "CVT fluid", 30, 98_000),
            ("spark-plugs", "Spark plugs", 36, 95_500),
        ]
        for entry in past {
            let date = Calendar.current.date(byAdding: .month, value: -entry.monthsAgo, to: now) ?? now
            let record = ServiceRecord(taskKey: entry.key, title: entry.title, date: date, odometer: entry.odometer, note: "Sample record")
            context.insert(record)
            record.car = car
        }
        try? context.save()
        return car
    }
}
