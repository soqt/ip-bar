import AppKit
import Testing
@testable import IPBar

@MainActor
@Test func menuDotsKeepTheirColor() throws {
    for mark in [Indicator.Mark.red, .orange, .green, .gray] {
        let image = mark.icon
        #expect(!image.isTemplate)
        let data = try #require(image.tiffRepresentation)
        let bitmap = try #require(NSBitmapImageRep(data: data))
        let pixel = try #require(bitmap.colorAt(x: bitmap.pixelsWide / 2, y: bitmap.pixelsHigh / 2)?.usingColorSpace(.sRGB))
        #expect(pixel.alphaComponent > 0.9)
        #expect(bitmap.colorAt(x: 0, y: 0)?.alphaComponent == 0)
        let r = pixel.redComponent, g = pixel.greenComponent, b = pixel.blueComponent
        switch mark {
        case .red: #expect(r > g + 0.4 && r > b + 0.4)
        case .green: #expect(g > r + 0.2 && g > b + 0.2)
        case .orange: #expect(r > g && g > b + 0.2)
        case .gray: #expect(abs(r - g) < 0.1 && abs(g - b) < 0.1)
        }
    }
}
