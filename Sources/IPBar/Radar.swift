import Foundation

struct TrafficShare: Decodable, Sendable {
    let human: Double
    let bot: Double

    static func validated(_ data: Data) -> Self? {
        guard let share = try? JSONDecoder().decode(Self.self, from: data),
              (0...100).contains(share.human), (0...100).contains(share.bot),
              abs(share.human + share.bot - 100) < 0.01 else { return nil }
        return share
    }

    var title: String { String(format: "Human %.1f%%　·　Bot %.1f%%", human, bot) }
}

actor Radar {
    static let isConfigured = Bundle.main.object(forInfoDictionaryKey: "RadarNode") != nil
        && Bundle.main.object(forInfoDictionaryKey: "RadarWrangler") != nil

    private var cache: [String: (expires: Date, share: TrafficShare?)] = [:]

    func traffic(for asn: String) async -> TrafficShare? {
        if let entry = cache[asn], entry.expires > Date() { return entry.share }
        guard asn.hasPrefix("AS"), let number = UInt32(asn.dropFirst(2)), number > 0,
              let node = Bundle.main.object(forInfoDictionaryKey: "RadarNode") as? String,
              let wrangler = Bundle.main.object(forInfoDictionaryKey: "RadarWrangler") as? String,
              let script = Bundle.main.url(forResource: "Radar", withExtension: "mjs") else { return nil }

        let process = Process()
        let output = Pipe()
        process.executableURL = URL(fileURLWithPath: node)
        process.arguments = [script.path, wrangler, String(number)]
        process.currentDirectoryURL = URL(fileURLWithPath: "/")
        process.environment = [
            "PATH": URL(fileURLWithPath: node).deletingLastPathComponent().path + ":/usr/bin:/bin:/usr/sbin:/sbin",
            "HOME": NSHomeDirectory()
        ]
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        let share: TrafficShare? = await withCheckedContinuation { continuation in
            process.terminationHandler = { finished in
                guard finished.terminationStatus == 0,
                      let data = try? output.fileHandleForReading.readToEnd() else {
                    continuation.resume(returning: nil)
                    return
                }
                continuation.resume(returning: TrafficShare.validated(data))
            }
            do { try process.run() }
            catch { continuation.resume(returning: nil) }
        }
        cache = cache.filter { $0.value.expires > Date() }
        cache[asn] = (Date().addingTimeInterval(share == nil ? 60 : 3600), share)
        return share
    }
}
