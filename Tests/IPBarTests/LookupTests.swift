import Foundation
import Testing
@testable import IPBar

@Test func chineseLocation() throws {
    let json = #"{"success":true,"ip":"192.0.2.1","country":"中国","country_code":"CN","region":"上海","city":"上海","connection":{"isp":"Test ISP"}}"#
    let result = try Provider.ipWho.decode(Data(json.utf8), language: .chinese)
    #expect(result.title == "🇨🇳 192.0.2.1 · 上海")
    #expect(result.location == "中国 · 上海")
    #expect(result.isp == "Test ISP")
}

@Test func rejectsBadResponses() {
    for json in [#"{"ip":"192.0.2.1","success":false}"#, #"{"success":true,"ip":"oops"}"#, "<html>"] {
        #expect(throws: (any Error).self) { try Provider.ipWho.decode(Data(json.utf8), language: .chinese) }
    }
}

@Test func fallbackSupportsIPv6() async throws {
    let lookup = Lookup(language: .chinese) { url in
        guard url == Provider.ipInfo.url(for: .chinese) else { throw URLError(.timedOut) }
        return Data(#"{"ip":"2001:db8::12","city":"Tokyo","country":"JP"}"#.utf8)
    }
    let result = try await lookup.run()
    #expect(result.title == "🇯🇵 2001:db8::12 · Tokyo")
    #expect(result.country == "日本")
}

@Test func noMismatchedCity() async throws {
    let lookup = Lookup(language: .chinese) { url in
        if url == Provider.ipWho.url(for: .chinese) {
            return Data(#"{"success":true,"ip":"192.0.2.1","city":" "}"#.utf8)
        }
        return Data(#"{"ip":"192.0.2.2","city":"Paris"}"#.utf8)
    }
    #expect(try await lookup.run().title == "🌐 192.0.2.1 · 城市未知")
}

@Test func onlyIPAvailable() async throws {
    let lookup = Lookup(language: .chinese) { url in
        guard url == Provider.ipify.url(for: .chinese) else { throw URLError(.timedOut) }
        return Data(#"{"ip":"192.0.2.10"}"#.utf8)
    }
    #expect(try await lookup.run().title == "🌐 192.0.2.10 · 城市未知")
}

@Test func offline() async {
    let lookup = Lookup(language: .chinese) { _ in throw URLError(.notConnectedToInternet) }
    await #expect(throws: URLError.self) { try await lookup.run() }
}

@Test func flagFollowsCountryCode() throws {
    let json = #"{"success":true,"ip":"192.0.2.1","country_code":"us","city":"洛杉矶"}"#
    #expect(try Provider.ipWho.decode(Data(json.utf8), language: .chinese).title == "🇺🇸 192.0.2.1 · 洛杉矶")
    let invalid = #"{"success":true,"ip":"192.0.2.1","country_code":"??"}"#
    #expect(try Provider.ipWho.decode(Data(invalid.utf8), language: .chinese).flag == "🌐")
}

@Test func dataCenterAndNetwork() async throws {
    let json = #"{"success":true,"ip":"192.0.2.1","connection":{"asn":64496,"isp":"Example","org":"Example Cloud","domain":"example.org","type":"hosting","rir":"arin"}}"#
    var result = try Provider.ipWho.decode(Data(json.utf8), language: .chinese)
    #expect(result.asn == "AS64496")
    #expect(result.organization == "Example Cloud")
    #expect(result.networkLabel == "主机托管")
    #expect(result.domain == "example.org")
    #expect(result.registry == "ARIN")
    #expect(result.dataCenter.text == "疑似（按 ASN 推断）")
    let lookup = Lookup(language: .chinese) { url in
        #expect(url.host == "api.ipquery.io")
        return Data(#"{"ip":"192.0.2.1","risk":{"is_datacenter":true,"is_vpn":false,"is_proxy":false,"is_tor":false}}"#.utf8)
    }
    result.attach(await lookup.classification())
    #expect(result.dataCenter.text == "是")
    #expect(result.classification?.risk?.proxyIndicator(in: .chinese).text == "未检出")
}

@Test func classificationForDifferentExitIsDiscarded() async throws {
    var result = try Provider.ipify.decode(Data(#"{"ip":"192.0.2.1"}"#.utf8), language: .chinese)
    let lookup = Lookup(language: .chinese) { _ in
        Data(#"{"ip":"192.0.2.2","isp":{"asn":"AS999"},"risk":{"is_datacenter":true,"is_proxy":true}}"#.utf8)
    }
    result.attach(await lookup.classification())
    #expect(result.classification == nil)
    #expect(result.asn == nil)
    #expect(result.dataCenter.text == "未知")
}

@Test func classificationTimeoutDoesNotImplyResidential() async throws {
    var result = try Provider.ipInfo.decode(Data(#"{"ip":"192.0.2.1","org":"AS64496 Example Network"}"#.utf8), language: .chinese)
    let lookup = Lookup(language: .chinese) { _ in throw URLError(.timedOut) }
    result.attach(await lookup.classification())
    #expect(result.asn == "AS64496")
    #expect(result.isp == "Example Network")
    #expect(result.dataCenter.text == "未知")
}

@Test func equivalentIPv6AndNegativeClassification() async throws {
    var result = try Provider.ipify.decode(Data(#"{"ip":"2001:db8::1"}"#.utf8), language: .chinese)
    let lookup = Lookup(language: .chinese) { _ in
        Data(#"{"ip":"2001:0DB8:0:0:0:0:0:1","isp":{"asn":"AS64496"},"risk":{"is_datacenter":false,"is_vpn":true}}"#.utf8)
    }
    result.attach(await lookup.classification())
    #expect(result.asn == "AS64496")
    #expect(result.dataCenter.text == "未检出")
    #expect(result.classification?.risk?.proxyIndicator(in: .chinese).text == "VPN")
}

@Test func indicatorsPreserveUncertainty() throws {
    var reading = try Provider.ipWho.decode(Data(#"{"success":true,"ip":"192.0.2.1","connection":{"type":"hosting"}}"#.utf8), language: .chinese)
    #expect(reading.dataCenter.mark == .orange)
    #expect(reading.ipType.mark == .orange)
    let decoder = JSONDecoder()
    reading.attach(try decoder.decode(IPClassification.self, from: Data(#"{"ip":"192.0.2.1","risk":{"is_datacenter":true,"is_vpn":false,"is_proxy":false,"is_tor":false}}"#.utf8)))
    #expect(reading.ipType == Indicator(text: "数据中心", mark: .red))
    #expect(reading.dataCenter.mark == .red)
    #expect(reading.classification?.risk?.proxyIndicator(in: .chinese).mark == .green)
    reading.attach(try decoder.decode(IPClassification.self, from: Data(#"{"ip":"192.0.2.1","risk":{"is_datacenter":false,"is_mobile":true,"is_proxy":true}}"#.utf8)))
    #expect(reading.ipType.mark == .green)
    #expect(reading.dataCenter.mark == .green)
    #expect(reading.classification?.risk?.proxyIndicator(in: .chinese).mark == .red)
    let incomplete = try decoder.decode(IPClassification.Risk.self, from: Data(#"{"is_proxy":false}"#.utf8))
    #expect(incomplete.proxyIndicator(in: .chinese).mark == .gray)
}

@Test func trafficPercentageValidation() {
    let result = TrafficShare.validated(Data(#"{"human":32.82,"bot":67.18}"#.utf8))
    #expect(result?.title == "Human 32.8%　·　Bot 67.2%")
    for json in [#"{"human":-2,"bot":102}"#, #"{"human":15}"#, #"{"human":0,"bot":0}"#, "null"] {
        #expect(TrafficShare.validated(Data(json.utf8)) == nil)
    }
}
