import Foundation
import Network

struct Indicator: Equatable, Sendable {
    enum Mark: String, Sendable { case red, green, orange, gray }
    let text: String
    let mark: Mark

    static func unknown(_ language: Language) -> Self { Self(text: language("Unknown", "未知"), mark: .gray) }
    static func checking(_ language: Language) -> Self { Self(text: language("Checking…", "检测中…"), mark: .gray) }
}

struct IPClassification: Decodable, Equatable, Sendable {
    struct ISP: Decodable, Equatable, Sendable { let asn: String? }
    struct Risk: Decodable, Equatable, Sendable {
        let is_datacenter, is_vpn, is_proxy, is_tor, is_mobile: Bool?

        func proxyIndicator(in language: Language) -> Indicator {
            var matches: [String] = []
            if is_vpn == true { matches.append("VPN") }
            if is_proxy == true { matches.append(language("Proxy", "代理")) }
            if is_tor == true { matches.append("Tor") }
            if !matches.isEmpty { return Indicator(text: matches.joined(separator: " · "), mark: .red) }
            guard is_vpn == false && is_proxy == false && is_tor == false else { return .unknown(language) }
            return Indicator(text: language("Not detected", "未检出"), mark: .green)
        }
    }
    let ip: String
    let isp: ISP?
    let risk: Risk?
}

private func parseASN(_ text: String?) -> UInt32? {
    guard let value = text?.uppercased(), value.hasPrefix("AS"),
          let number = UInt32(value.dropFirst(2)), number > 0 else { return nil }
    return number
}

struct Reading: Equatable, Sendable {
    let language: Language
    let ip: String
    let city: String?
    let region: String?
    let country: String?
    let countryCode: String?
    let isp: String?
    let organization: String?
    let domain: String?
    let registry: String?
    let networkType: String?
    let asNumber: UInt32?
    let source: String
    private(set) var classification: IPClassification? = nil

    mutating func attach(_ info: IPClassification?) {
        // Split routing can send these two HTTPS requests through different exits.
        guard let info, let address = IPv4Address(ip)?.rawValue ?? IPv6Address(ip)?.rawValue,
              address == (IPv4Address(info.ip)?.rawValue ?? IPv6Address(info.ip)?.rawValue)
        else {
            classification = nil
            return
        }
        classification = info
    }

    var asn: String? {
        (asNumber ?? parseASN(classification?.isp?.asn)).map { "AS\($0)" }
    }

    var dataCenter: Indicator {
        if let match = classification?.risk?.is_datacenter {
            return match ? Indicator(text: language("Yes", "是"), mark: .red) : Indicator(text: language("Not detected", "未检出"), mark: .green)
        }
        return networkType == "hosting" ? Indicator(text: language("Likely (from ASN)", "疑似（按 ASN 推断）"), mark: .orange) : .unknown(language)
    }

    var ipType: Indicator {
        let risk = classification?.risk
        if risk?.is_datacenter == true { return Indicator(text: language("Data center", "数据中心"), mark: .red) }
        if risk?.is_mobile == true { return Indicator(text: language("Mobile", "移动网络"), mark: .green) }
        guard let networkLabel else { return .unknown(language) }
        let mark: Indicator.Mark = switch networkType {
        case "hosting": .orange
        case "isp": .green
        default: .gray
        }
        return Indicator(text: networkLabel + language(" (from ASN)", "（按 ASN 推断）"), mark: mark)
    }

    var networkLabel: String? {
        switch networkType {
        case "hosting": language("Hosting", "主机托管")
        case "business": language("Business", "企业")
        case "education": language("Education", "教育")
        case "government": language("Government", "政府")
        case "isp": language("ISP", "互联网服务商")
        case "inactive": language("Inactive", "未启用")
        default: nil
        }
    }

    var flag: String {
        guard let code = countryCode?.uppercased(), code.utf8.count == 2,
              code.utf8.allSatisfy({ (65...90).contains($0) }),
              Locale.Region(code).isISORegion else { return "🌐" }
        // Each letter maps to its Unicode regional indicator.
        return code.unicodeScalars.map { String(UnicodeScalar(0x1F1E6 + $0.value - 65)!) }.joined()
    }

    var title: String { "\(flag) \(ip) · \(city ?? language("Unknown city", "城市未知"))" }

    var location: String {
        var parts: [String] = []
        let components = language == .english ? [city, region, country] : [country, region, city]
        for part in components.compactMap({ $0 }) where !parts.contains(part) {
            parts.append(part)
        }
        return parts.isEmpty ? language("Location unavailable", "暂无位置信息") : parts.joined(separator: " · ")
    }
}

enum Provider: String, CaseIterable, Sendable {
    case ipWho = "ipwho.is"
    case ipInfo = "ipinfo.io"
    case ipify = "ipify.org"

    func url(for language: Language) -> URL {
        switch self {
        case .ipWho:
            URL(string: "https://ipwho.is/?lang=\(language.lookupCode)&fields=success,ip,city,region,country,country_code,connection")!
        case .ipInfo: URL(string: "https://ipinfo.io/json")!
        case .ipify: URL(string: "https://api64.ipify.org?format=json")!
        }
    }

    private struct Response: Decodable {
        struct Connection: Decodable {
            let isp, org, domain, type, rir: String?
            let asn: UInt32?
        }
        let ip: String
        let success: Bool?
        let city, region, country, country_code, org: String?
        let connection: Connection?
    }

    func decode(_ data: Data, language: Language = .english) throws -> Reading {
        let payload = try JSONDecoder().decode(Response.self, from: data)
        let ip = payload.ip.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (self != .ipWho || payload.success == true), payload.success != false,
              !ip.contains("%"), IPv4Address(ip) != nil || IPv6Address(ip) != nil else {
            throw URLError(.cannotParseResponse)
        }
        func clean(_ text: String?) -> String? {
            guard let value = text?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !value.isEmpty, value.count <= 100,
                  value.rangeOfCharacter(from: .controlCharacters) == nil else { return nil }
            return value
        }
        var country = clean(payload.country)
        let countryCode = self == .ipInfo ? country : clean(payload.country_code)
        if self == .ipInfo, let code = country {
            country = language.locale.localizedString(forRegionCode: code) ?? code
        }
        let connection = payload.connection
        var asNumber = connection?.asn.flatMap { $0 > 0 ? $0 : nil }
        var operatorName = clean(connection?.isp)
        if self == .ipInfo, let org = clean(payload.org) {
            let parts = org.split(separator: " ", maxSplits: 1)
            asNumber = parseASN(parts.first.map(String.init))
            operatorName = asNumber == nil ? org : clean(parts.dropFirst().first.map(String.init))
        }
        return Reading(language: language, ip: ip, city: clean(payload.city), region: clean(payload.region),
                       country: country, countryCode: countryCode,
                       isp: operatorName, organization: clean(connection?.org),
                       domain: clean(connection?.domain), registry: clean(connection?.rir)?.uppercased(),
                       networkType: clean(connection?.type)?.lowercased(), asNumber: asNumber,
                       source: rawValue)
    }
}

struct Lookup: Sendable {
    let language: Language
    let fetch: @Sendable (URL) async throws -> Data

    init(language: Language = .english, fetch: @escaping @Sendable (URL) async throws -> Data = Lookup.request) {
        self.language = language
        self.fetch = fetch
    }

    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.urlCache = nil
        config.httpShouldSetCookies = false
        config.timeoutIntervalForRequest = 5
        config.timeoutIntervalForResource = 8
        return URLSession(configuration: config)
    }()

    private static func request(_ url: URL) async throws -> Data {
        let (data, response) = try await session.data(from: url)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw URLError(.badServerResponse)
        }
        return data
    }

    func classification() async -> IPClassification? {
        guard let data = try? await fetch(URL(string: "https://api.ipquery.io/?format=json")!) else { return nil }
        return try? JSONDecoder().decode(IPClassification.self, from: data)
    }

    func run() async throws -> Reading {
        var partial: Reading?
        for provider in Provider.allCases {
            try Task.checkCancellation()
            if provider == .ipify, let partial { return partial }
            do {
                let result = try provider.decode(await fetch(provider.url(for: language)), language: language)
                // Different services can use different routes. Never combine unrelated IPs and cities.
                if let partial, partial.ip != result.ip { return partial }
                if result.city != nil { return result }
                if partial == nil { partial = result }
            } catch {
                try Task.checkCancellation()
            }
        }
        guard let partial else { throw URLError(.cannotLoadFromNetwork) }
        return partial
    }
}
