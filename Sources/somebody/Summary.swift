import Foundation

struct Summary: Encodable {
    let kind: ProfileKind
    let name: String
    let anchor: String
    let timeZone: String
    let historyMonths: Int?
    let firstDay: String?
    let lastDay: String?
    let stores: [Store]
    let counts: [String: Int]
    let phoneNumbers: Int
    let mediaByMonth: [String: Int]
    let images: Int
    let videos: Int
    let favorites: Int
    let geotagged: Int
    let withoutLocation: Int
    let generatedImages: Int
    let testClips: Int
    let bundledRecords: Int
    let distinctOriginals: Int
    let estimatedMediaBytes: Int

    init(_ plan: Plan, profile: Profile) throws {
        let clock = try ProfileClock(plan.timeZone)
        kind = plan.kind
        name = plan.name
        anchor = plan.anchor
        timeZone = plan.timeZone
        historyMonths = kind == .persona ? profile.historyMonths ?? 12 : nil
        let dates = plan.media.map(\.capturedAt) + plan.events.flatMap { [$0.start, $0.end] }
            + plan.reminders.compactMap(\.due) + plan.reminders.compactMap(\.completedAt)
        firstDay = dates.min().map(clock.day)
        lastDay = dates.max().map(clock.day)
        stores = plan.stores
        counts = Dictionary(uniqueKeysWithValues: Store.allCases.map { ($0.rawValue, plan.ids(for: $0).count) })
        phoneNumbers = plan.contacts.reduce(0) { $0 + ($1.phones?.count ?? 0) }
        mediaByMonth = Dictionary(grouping: plan.media) { String(clock.day($0.capturedAt).prefix(7)) }.mapValues(\.count)
        videos = plan.media.count(where: \.isVideo)
        images = plan.media.count - videos
        favorites = plan.media.count(where: \.favorite)
        geotagged = plan.media.count { $0.place?.latitude != nil }
        withoutLocation = plan.media.count - geotagged
        let originals = plan.media.compactMap(\.asset)
        bundledRecords = originals.count
        distinctOriginals = Set(originals).count
        generatedImages = plan.media.count { $0.asset == nil && !$0.isVideo }
        testClips = plan.media.count { $0.template == .clip }
        estimatedMediaBytes = plan.estimatedMediaBytes
    }

    var mediaDescription: String? {
        var parts: [String] = []
        if generatedImages > 0 { parts.append("Generated images: \(generatedImages)") }
        if testClips > 0 { parts.append("Test clips: \(testClips)") }
        if bundledRecords > 0 {
            parts.append("Bundled media: \(bundledRecords) (\(distinctOriginals) unique)")
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    var overview: String {
        var lines = ["\(name) · \(kind.rawValue) · \(timeZone) · anchor \(anchor)"]
        if let firstDay, let lastDay { lines.append("\(firstDay) – \(lastDay)") }
        lines.append(stores.map { "\($0.rawValue) \(counts[$0.rawValue] ?? 0)" }.joined(separator: " · "))
        if images + videos > 0 {
            lines.append("\(images) images, \(videos) videos, \(favorites) favorites, \(geotagged) geotagged, \(withoutLocation) without GPS")
            lines.append("\(generatedImages) generated images, \(testClips) test clips, \(bundledRecords) from \(distinctOriginals) originals (~\(estimatedMediaBytes) bytes)")
        }
        return lines.joined(separator: "\n")
    }
}
