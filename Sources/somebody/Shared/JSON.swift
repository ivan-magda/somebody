import Foundation

enum JSON {
    static func encode<T: Encodable>(_ value: T, pretty: Bool = false) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        if pretty { encoder.outputFormatting.insert(.prettyPrinted) }
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(value)
    }

    static func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(type, from: data)
    }

    static func read<T: Decodable>(_ type: T.Type, at url: URL) throws -> T {
        try decode(type, from: Data(contentsOf: url))
    }

    static func write<T: Encodable>(_ value: T, to url: URL) throws {
        try encode(value).write(to: url, options: .atomic)
    }
}

struct Problem: LocalizedError, Equatable {
    let message: String

    init(_ message: String) {
        self.message = message
    }

    init(_ field: String, _ reason: String) {
        self.init("\(field): \(reason)")
    }

    var errorDescription: String? { message }
}
