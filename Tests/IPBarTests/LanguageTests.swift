import Foundation
import Testing
@testable import IPBar

@Test func choosesPreferredLanguageAndHonorsOverride() {
    #expect(Language.resolve(saved: nil, preferred: ["en-CN", "zh-Hans"]) == .english)
    #expect(Language.resolve(saved: nil, preferred: ["zh-Hant-TW", "en"]) == .chinese)
    #expect(Language.resolve(saved: "en", preferred: ["zh-CN"]) == .english)
    #expect(Language.resolve(saved: "zh-Hans", preferred: ["en-US"]) == .chinese)
    #expect(Language.resolve(saved: "bad", preferred: ["fr-FR"]) == .english)
}

@Test func localizedQueryAndEnglishNetworkDetails() async throws {
    let lookup = Lookup(language: .english) { url in
        #expect(url.query?.contains("lang=en&") == true)
        return Data(#"{"success":true,"ip":"192.0.2.12","country":"Japan","city":"Tokyo","country_code":"JP","connection":{"type":"hosting"}}"#.utf8)
    }
    var reading = try await lookup.run()
    #expect(Provider.ipWho.url(for: .chinese).query?.contains("lang=zh-CN&") == true)
    #expect(reading.title == "🇯🇵 192.0.2.12 · Tokyo")
    #expect(reading.location == "Tokyo · Japan")
    #expect(reading.networkLabel == "Hosting")
    #expect(reading.dataCenter.text == "Likely (from ASN)")
    let data = Data(#"{"ip":"192.0.2.12","risk":{"is_datacenter":true,"is_proxy":true}}"#.utf8)
    reading.attach(try JSONDecoder().decode(IPClassification.self, from: data))
    #expect(reading.dataCenter == Indicator(text: "Yes", mark: .red))
    #expect(reading.ipType.text == "Data center")
    #expect(reading.classification?.risk?.proxyIndicator(in: .english).text == "Proxy")
}

@Test func englishFallback() throws {
    let result = try Provider.ipInfo.decode(Data(#"{"ip":"192.0.2.1","country":"JP"}"#.utf8))
    #expect(result.title.hasSuffix("Unknown city"))
    #expect(result.country == "Japan")
    #expect(result.ipType.text == "Unknown")
}
