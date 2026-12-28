import AVFoundation
import Foundation
import ImageIO
import Testing
@testable import somebody

struct MediaTests {
    private let plan = Plan(
        id: "test", name: "Media", kind: .dataset, anchor: "2026-09-19", timeZone: "Asia/Kathmandu",
        locale: "ru_RU", seed: 28, contacts: [], events: [], reminders: [], media: []
    )

    // The local date is September 19, while the UTC date is September 18.
    private func sample(_ template: Template) throws -> Media {
        let date = try Date("2026-09-18T18:30:00Z", strategy: .iso8601)
        return Media(
            id: "sample", template: template, capturedAt: date, favorite: false,
            place: Place(name: "Мастерская", latitude: 1.25, longitude: -3.5),
            title: "Замена колеса",
            value: template == .receipt ? "1 750 ₽" : (template == .timetable ? "20:10" : nil)
        )
    }

    private func directory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        return directory
    }

    @Test(arguments: [Template.receipt, .poster, .timetable, .date])
    func jpegCapturesProfileTimeAndOptionalGPS(_ template: Template) async throws {
        let folder = try directory()
        defer { try? FileManager.default.removeItem(at: folder) }
        var item = try sample(template)
        if template == .date { item.place = nil }
        let url = folder.appending(path: item.filename)
        try await MediaRenderer.render(item, in: plan, to: url)

        let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
        let properties = try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
        if template == .timetable {
            // Keep every departure digit in the Photos grid's square crop.
            #expect(properties[kCGImagePropertyPixelWidth] as? Int == properties[kCGImagePropertyPixelHeight] as? Int)
        }
        let exif = try #require(properties[kCGImagePropertyExifDictionary] as? [CFString: Any])
        #expect(exif[kCGImagePropertyExifDateTimeOriginal] as? String == "2026:09:19 00:15:00")
        #expect(exif[kCGImagePropertyExifOffsetTimeOriginal] as? String == "+05:45")
        if item.place == nil {
            #expect(properties[kCGImagePropertyGPSDictionary] == nil)
        } else {
            let gps = try #require(properties[kCGImagePropertyGPSDictionary] as? [CFString: Any])
            #expect(gps[kCGImagePropertyGPSLongitudeRef] as? String == "W")
            #expect(gps[kCGImagePropertyGPSLongitude] as? Double == 3.5)
        }
    }

    @Test
    func datesUseMonthlyColorsAndReplayExactly() async throws {
        let folder = try directory()
        defer { try? FileManager.default.removeItem(at: folder) }
        func sky(_ date: String) async throws -> Data {
            let item = Media(
                id: "local", template: .date, capturedAt: try Date(date, strategy: .iso8601), favorite: false
            )
            let url = folder.appending(path: item.filename)
            try await MediaRenderer.render(item, in: plan, to: url)
            let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
            let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
            return try #require(image.dataProvider?.data as Data?).prefix(4)
        }

        let december = try await sky("2025-12-01T00:00:00Z")
        let localDecemberEnd = try await sky("2025-12-31T18:14:59Z")
        let localNewYear = try await sky("2025-12-31T18:15:00Z")
        #expect(december == localDecemberEnd)
        #expect(december != localNewYear)
        let before = try Data(contentsOf: folder.appending(path: "local.jpg"))
        _ = try await sky("2025-12-31T18:15:00Z")
        let after = try Data(contentsOf: folder.appending(path: "local.jpg"))
        #expect(before == after)
    }

    @Test(arguments: [false, true])
    func videoHasMotionAndNativeMetadata(withGPS: Bool) async throws {
        let folder = try directory()
        defer { try? FileManager.default.removeItem(at: folder) }
        var item = try sample(.clip)
        if !withGPS { item.place = nil }
        let url = folder.appending(path: item.filename)
        try await MediaRenderer.render(item, in: plan, to: url)
        let asset = AVURLAsset(url: url)
        let duration = try await asset.load(.duration)
        #expect(duration.seconds == 3)
        let fields = try await asset.loadMetadata(for: .quickTimeMetadata)
        let date = try #require(fields.first { $0.identifier == .quickTimeMetadataCreationDate })
        #expect(try await date.load(.stringValue) == "2026-09-19T00:15:00+0545")
        let gps = fields.first { $0.identifier == .quickTimeMetadataLocationISO6709 }
        if withGPS {
            #expect(try await gps?.load(.stringValue) == "+01.250000-003.500000/")
        } else {
            #expect(gps == nil)
        }

        let frames = AVAssetImageGenerator(asset: asset)
        frames.requestedTimeToleranceBefore = .zero
        frames.requestedTimeToleranceAfter = .zero
        frames.maximumSize = CGSize(width: 128, height: 72)
        let first = try await frames.image(at: .zero).image
        let second = try await frames.image(at: CMTime(value: 1, timescale: 1)).image
        let firstPixels = try #require(first.dataProvider?.data as Data?)
        let secondPixels = try #require(second.dataProvider?.data as Data?)
        // Ignore small codec differences. A moving illustration changes a large region.
        let changed = zip(firstPixels, secondPixels).count { abs(Int($0.0) - Int($0.1)) > 20 }
        #expect(changed > firstPixels.count / 20)
    }
}

extension MediaTests {
    @Test func repeatedOriginalsHaveIndependentStagingFiles() async throws {
        let folder = try directory()
        defer { try? FileManager.default.removeItem(at: folder) }
        let input = Profile(
            kind: .dataset, id: "copies", locale: "en", timeZone: "UTC", anchor: "2026-01-01", seed: 1,
            media: [
                MediaSpec(id: "first", template: .bundled, capturedAt: "2026-01-01T10:00", asset: "bay.jpg"),
                MediaSpec(id: "second", template: .bundled, capturedAt: "2026-01-02T10:00", asset: "bay.jpg")
            ]
        )
        let original = try Resources.asset(named: "bay.jpg", field: "asset")
        let expected = try Data(contentsOf: original)
        let bytes = try await MediaRenderer.stage(Planner.expand(input), in: folder)
        #expect(bytes == 2 * expected.count)
        let first = folder.appendingPathComponent("first.jpg")
        let second = folder.appendingPathComponent("second.jpg")
        #expect(try Data(contentsOf: first) == expected)
        try FileManager.default.removeItem(at: first)
        #expect(try Data(contentsOf: second) == expected)
        #expect(try Data(contentsOf: original) == expected)
    }
}
