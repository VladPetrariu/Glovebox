import Foundation
import Testing
@testable import Glovebox

@Suite("NHTSA data")
struct PublicDataTests {
    @Test func mapsComplaintComponentsToAreas() {
        let cases: [(String, TroubleArea?)] = [
            ("SERVICE BRAKES", .brakes),
            ("SERVICE BRAKES, HYDRAULIC", .brakes),
            ("PARKING BRAKE", .brakes),
            ("ENGINE AND ENGINE COOLING:ENGINE", .engine),
            ("POWER TRAIN:AUTOMATIC TRANSMISSION", .transmission),
            ("ELECTRONIC STABILITY CONTROL (ESC)", .driverAssist),
            ("AIR BAGS:FRONTAL", .airbags),
            ("FUEL SYSTEM, GASOLINE", .fuel),
            (" structure ", .body),
            ("UNKNOWN OR OTHER", nil),
            ("HYDRAULIC", nil),  // a fragment left over from "SERVICE BRAKES, HYDRAULIC"
        ]
        for (raw, area) in cases {
            #expect(TroubleArea.from(nhtsaComponent: raw) == area, "\(raw)")
        }
    }

    @Test func countsEachAreaOncePerComplaint() {
        let summary = NHTSAClient.summarize(components: [
            "SERVICE BRAKES,SERVICE BRAKES, HYDRAULIC",
            "ENGINE",
            "ENGINE AND ENGINE COOLING,ELECTRICAL SYSTEM",
            "UNKNOWN OR OTHER",
        ])
        #expect(summary.count == 4)
        #expect(summary.areas.map(\.area) == [.engine, .brakes, .electrical])  // ties go alphabetically
        #expect(summary.areas.map(\.count) == [2, 1, 1])
        #expect(summary.areas.first?.share == 0.5)

        let empty = NHTSAClient.summarize(components: [])
        #expect(empty.count == 0 && empty.areas.isEmpty)
    }

    @Test func notableAreasNeedVolumeShareAndRank() {
        func notable(_ total: Int, _ counts: [(TroubleArea, Int)]) -> [TroubleArea] {
            let areas = counts.map { AreaCount(area: $0.0, count: $0.1, share: Double($0.1) / Double(total)) }
            return ModelInsights(recalls: [], complaintCount: total, areas: areas, fetchedAt: .now).notableAreas.map(\.area)
        }
        #expect(notable(100, [(.engine, 40), (.fuel, 20), (.brakes, 9)]) == [.engine, .fuel])  // 9 is too few
        #expect(notable(1_000, [(.engine, 400), (.fuel, 100), (.brakes, 70)]) == [.engine, .fuel])  // 7% is too small
        #expect(notable(100, [(.engine, 30), (.fuel, 25), (.brakes, 20), (.steering, 15)]) == [.engine, .fuel, .brakes])
    }

    @Test func recallTitlesAreReadable() {
        let cases: [(String, String)] = [
            ("ENGINE AND ENGINE COOLING:ENGINE", "Engine and engine cooling"),
            ("BACK OVER PREVENTION: SENSING SYSTEM: CAMERA", "Back over prevention"),
            ("ELECTRONIC STABILITY CONTROL (ESC):SOFTWARE", "Electronic stability control (ESC)"),
            ("EQUIPMENT:OTHER:LABELS", "Labels"),
            ("EQUIPMENT", "Equipment"),
            ("UNKNOWN OR OTHER", "Unknown or other"),
            ("", "Safety recall"),
        ]
        for (component, title) in cases {
            let recall = Recall(
                campaignNumber: "00V000000", component: component, summary: "", consequence: "", remedy: "",
                reportedOn: nil, parkIt: false, parkOutside: false
            )
            #expect(recall.componentTitle == title, "\(component)")
        }
    }

    @Test func sentenceCaseKeepsAbbreviations() {
        #expect("EXTERIOR LIGHTING".sentenceCasedKeepingAbbreviations == "Exterior lighting")
        #expect("LANE DEPARTURE (LDW) AND (FCW)".sentenceCasedKeepingAbbreviations == "Lane departure (LDW) and (FCW)")
    }

    @Test func parsesRecallDatesDayFirst() throws {
        let date = try #require(NHTSAClient.parseRecallDate("15/07/2020"))
        let parts = Calendar.current.dateComponents([.year, .month, .day], from: date)
        #expect(parts.year == 2020 && parts.month == 7 && parts.day == 15)
        #expect(NHTSAClient.parseRecallDate("2020-07-15") == nil)
    }

    @Test func readsVINDecoderFields() {
        #expect(NHTSAClient.fuel(primary: "Gasoline", electrification: nil) == .gas)
        #expect(NHTSAClient.fuel(primary: "Flexible Fuel Vehicle (FFV)", electrification: nil) == .gas)
        #expect(NHTSAClient.fuel(primary: "Gasoline", electrification: "HEV (Strong Hybrid)") == .hybrid)
        #expect(NHTSAClient.fuel(primary: "Gasoline", electrification: "PHEV (Plug-in Hybrid)") == .hybrid)
        #expect(NHTSAClient.fuel(primary: "Electric", electrification: "BEV (Battery Electric Vehicle)") == .electric)
        #expect(NHTSAClient.fuel(primary: "Diesel", electrification: nil) == .diesel)
        #expect(NHTSAClient.fuel(primary: nil, electrification: nil) == nil)

        #expect(NHTSAClient.transmission("Continuously Variable Transmission (CVT)") == .cvt)
        #expect(NHTSAClient.transmission("Dual-Clutch Transmission (DCT)") == .dualClutch)
        #expect(NHTSAClient.transmission("Manual/Standard") == .manual)
        #expect(NHTSAClient.transmission("Automatic") == .automatic)
        #expect(NHTSAClient.transmission(nil) == nil)

        #expect(NHTSAClient.drivetrain("FWD/Front-Wheel Drive") == .fwd)
        #expect(NHTSAClient.drivetrain("RWD/ Rear-Wheel Drive") == .rwd)
        #expect(NHTSAClient.drivetrain("4x2") == .rwd)
        #expect(NHTSAClient.drivetrain("AWD/All-Wheel Drive") == .awd)
        #expect(NHTSAClient.drivetrain("4WD/4-Wheel Drive/4x4") == .fourWD)
        #expect(NHTSAClient.drivetrain(nil) == nil)
    }
}
