import Foundation

/// Reads NHTSA's free public APIs. None of them need a key.
/// - vPIC (vpic.nhtsa.dot.gov): model lists per make and year, and VIN decoding
/// - Recalls and Complaints (api.nhtsa.gov): per year, make and model
struct NHTSAClient {
    var session: URLSession = .shared

    enum ClientError: LocalizedError {
        case badResponse, vinNotFound

        var errorDescription: String? {
            switch self {
            case .badResponse: "NHTSA didn't answer. Check your connection and try again."
            case .vinNotFound: "NHTSA couldn't decode that VIN. Check it for typos (VINs never use I, O or Q)."
            }
        }
    }

    struct VINResult: Hashable {
        var year: Int
        var make: String
        var model: String
        var fuel: FuelType?
        var transmission: Transmission?
        var drivetrain: Drivetrain?
    }

    // MARK: - Models for a make and year

    /// Passenger cars, SUVs/minivans and pickups only, so motorcycles and buses don't show up.
    func models(make: String, year: Int) async throws -> [String] {
        async let cars = modelNames(make: make, year: year, type: "car")
        async let suvs = modelNames(make: make, year: year, type: "mpv")
        async let trucks = modelNames(make: make, year: year, type: "truck")
        let lists: [[String]?] = [try? await cars, try? await suvs, try? await trucks]
        guard lists.contains(where: { $0 != nil }) else { throw ClientError.badResponse }

        var seen = Set<String>()
        var names: [String] = []
        for name in lists.compactMap({ $0 }).joined() {
            let clean = name.trimmed
            if !clean.isEmpty, seen.insert(clean.lowercased()).inserted { names.append(clean) }
        }
        return names.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    private func modelNames(make: String, year: Int, type: String) async throws -> [String] {
        struct Response: Decodable { let Results: [Item] }
        struct Item: Decodable { let Model_Name: String }
        let makePath = make.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? make
        let address = "https://vpic.nhtsa.dot.gov/api/vehicles/GetModelsForMakeYear/make/\(makePath)/modelyear/\(year)/vehicletype/\(type)?format=json"
        guard let url = URL(string: address) else { throw ClientError.badResponse }
        let response: Response = try await get(url)
        return response.Results.map(\.Model_Name)
    }

    // MARK: - Recalls and complaints

    /// Recalls and complaint areas for one year, make and model, fetched in parallel.
    func insights(make: String, model: String, year: Int) async throws -> ModelInsights {
        async let recallList = recalls(make: make, model: model, year: year)
        async let complaintSummary = complaints(make: make, model: model, year: year)
        let (recalls, complaints) = try await (recallList, complaintSummary)
        return ModelInsights(recalls: recalls, complaintCount: complaints.count, areas: complaints.areas, fetchedAt: .now)
    }

    func recalls(make: String, model: String, year: Int) async throws -> [Recall] {
        struct Response: Decodable { let results: [Raw]? }
        struct Raw: Decodable {
            let NHTSACampaignNumber: String?
            let Component: String?
            let Summary: String?
            let Consequence: String?
            let Remedy: String?
            let ReportReceivedDate: String?
            let parkIt: LenientBool?
            let parkOutSide: LenientBool?
        }
        let url = try apiURL("recalls/recallsByVehicle", make: make, model: model, year: year)
        let response: Response = try await get(url)
        return (response.results ?? [])
            .compactMap { raw -> Recall? in
                guard let number = raw.NHTSACampaignNumber, !number.isEmpty else { return nil }
                return Recall(
                    campaignNumber: number,
                    component: raw.Component ?? "",
                    summary: raw.Summary?.trimmed ?? "",
                    consequence: raw.Consequence?.trimmed ?? "",
                    remedy: raw.Remedy?.trimmed ?? "",
                    reportedOn: raw.ReportReceivedDate.flatMap(Self.parseRecallDate),
                    parkIt: raw.parkIt?.value ?? false,
                    parkOutside: raw.parkOutSide?.value ?? false
                )
            }
            .sorted { ($0.reportedOn ?? .distantPast) > ($1.reportedOn ?? .distantPast) }
    }

    func complaints(make: String, model: String, year: Int) async throws -> (count: Int, areas: [AreaCount]) {
        struct Response: Decodable { let results: [Item]? }
        struct Item: Decodable { let components: String? }
        let url = try apiURL("complaints/complaintsByVehicle", make: make, model: model, year: year)
        let response: Response = try await get(url)
        return Self.summarize(components: (response.results ?? []).map { $0.components ?? "" })
    }

    /// Counts how many complaints mention each area. A complaint that lists the same area twice
    /// ("SERVICE BRAKES" and "SERVICE BRAKES, HYDRAULIC") counts once.
    static func summarize(components: [String]) -> (count: Int, areas: [AreaCount]) {
        var counts: [TroubleArea: Int] = [:]
        for entry in components {
            let areas = Set(entry.split(separator: ",").compactMap { TroubleArea.from(nhtsaComponent: String($0)) })
            for area in areas { counts[area, default: 0] += 1 }
        }
        let total = components.count
        let areas = counts
            .map { AreaCount(area: $0.key, count: $0.value, share: total > 0 ? Double($0.value) / Double(total) : 0) }
            .sorted { $0.count != $1.count ? $0.count > $1.count : $0.area.rawValue < $1.area.rawValue }
        return (total, areas)
    }

    // MARK: - VIN

    func decodeVIN(_ vin: String) async throws -> VINResult {
        struct Response: Decodable { let Results: [Row] }
        struct Row: Decodable {
            let ModelYear: String?
            let Make: String?
            let Model: String?
            let FuelTypePrimary: String?
            let ElectrificationLevel: String?
            let TransmissionStyle: String?
            let DriveType: String?
        }
        guard let url = URL(string: "https://vpic.nhtsa.dot.gov/api/vehicles/DecodeVinValues/\(vin)?format=json") else {
            throw ClientError.vinNotFound
        }
        let response: Response = try await get(url)
        guard let row = response.Results.first,
              let year = Int(row.ModelYear ?? ""),
              let make = row.Make?.trimmed, !make.isEmpty,
              let model = row.Model?.trimmed, !model.isEmpty
        else { throw ClientError.vinNotFound }

        return VINResult(
            year: year,
            make: CarCatalog.displayName(forMake: make),
            model: model,
            fuel: Self.fuel(primary: row.FuelTypePrimary, electrification: row.ElectrificationLevel),
            transmission: Self.transmission(row.TransmissionStyle),
            drivetrain: Self.drivetrain(row.DriveType)
        )
    }

    static func fuel(primary: String?, electrification: String?) -> FuelType? {
        let level = (electrification ?? "").uppercased()
        if level.contains("BEV") { return .electric }
        if level.contains("HEV") { return .hybrid }
        let fuel = (primary ?? "").lowercased()
        if fuel.contains("electric") { return .electric }
        if fuel.contains("diesel") { return .diesel }
        if fuel.contains("gasoline") || fuel.contains("flexible") { return .gas }
        return nil
    }

    static func transmission(_ style: String?) -> Transmission? {
        let style = (style ?? "").lowercased()
        if style.contains("cvt") || style.contains("continuously") { return .cvt }
        if style.contains("dual") || style.contains("dct") { return .dualClutch }
        if style.contains("manual") { return .manual }
        if style.contains("automatic") { return .automatic }
        return nil
    }

    static func drivetrain(_ type: String?) -> Drivetrain? {
        let type = (type ?? "").uppercased()
        if type.hasPrefix("FWD") { return .fwd }
        if type.hasPrefix("RWD") || type.hasPrefix("4X2") { return .rwd }
        if type.hasPrefix("AWD") { return .awd }
        if type.hasPrefix("4WD") || type.contains("4X4") { return .fourWD }
        return nil
    }

    // MARK: - Plumbing

    private func apiURL(_ path: String, make: String, model: String, year: Int) throws -> URL {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "api.nhtsa.gov"
        components.path = "/" + path
        components.queryItems = [
            URLQueryItem(name: "make", value: make),
            URLQueryItem(name: "model", value: model),
            URLQueryItem(name: "modelYear", value: String(year)),
        ]
        guard let url = components.url else { throw ClientError.badResponse }
        return url
    }

    /// NHTSA answers HTTP 400 with a valid, empty body when it has no records for a model,
    /// so a 400 is decoded like a 200 instead of being treated as a failure.
    private func get<T: Decodable>(_ url: URL) async throws -> T {
        var request = URLRequest(url: url, timeoutInterval: 25)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode) || http.statusCode == 400
        else { throw ClientError.badResponse }
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw ClientError.badResponse
        }
    }

    private static let recallDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "dd/MM/yyyy"
        return formatter
    }()

    static func parseRecallDate(_ text: String) -> Date? {
        recallDateFormatter.date(from: text)
    }
}

/// Decodes `true`, `false`, `"True"` or `"False"`.
private struct LenientBool: Decodable {
    let value: Bool

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let bool = try? container.decode(Bool.self) {
            value = bool
        } else if let text = try? container.decode(String.self) {
            value = text.lowercased() == "true"
        } else {
            value = false
        }
    }
}
