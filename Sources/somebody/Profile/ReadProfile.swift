import Foundation

extension Profile {
    static let byteLimit = 2 * 1024 * 1024

    static func read(from url: URL) throws -> (Profile, Data) {
        let attributes = try url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
        guard attributes.isRegularFile == true else { throw Problem("profile", "expected a regular JSON file") }
        guard let size = attributes.fileSize, size <= byteLimit else {
            throw Problem("profile", "maximum size is 2 MiB")
        }
        let data = try Data(contentsOf: url)
        return (try decode(data), data)
    }

    static func decode(_ data: Data) throws -> Profile {
        guard data.count <= byteLimit else { throw Problem("profile", "maximum size is 2 MiB") }
        do {
            let profile = try JSON.decode(Profile.self, from: data)
            // Codable ignores misspelled optional properties. Compare the keys
            // with the decoded shape before allowing such omissions to reach iOS.
            let raw = try JSONSerialization.jsonObject(with: data)
            let shape = try JSONSerialization.jsonObject(with: JSON.encode(profile))
            let fields = try checkKeys(raw, shape, path: "profile")
            guard keyCount(in: data) == fields else {
                throw Problem("profile", "duplicate JSON property, use each key only once")
            }
            return profile
        } catch DecodingError.keyNotFound(let key, let context) {
            throw Problem(field(context.codingPath + [key]), "required field missing")
        } catch DecodingError.typeMismatch(_, let context),
                DecodingError.valueNotFound(_, let context),
                DecodingError.dataCorrupted(let context) {
            throw Problem(field(context.codingPath), context.debugDescription)
        }
    }

    private static func field(_ path: [any CodingKey]) -> String {
        "profile" + path.map { key in key.intValue.map { "[\($0)]" } ?? ".\(key.stringValue)" }.joined()
    }

    /// After JSON syntax validation, every unquoted colon denotes one key.
    /// Foundation collapses duplicates before Decodable can inspect them.
    private static func keyCount(in data: Data) -> Int {
        var count = 0
        var quoted = false
        var escaped = false
        for byte in data {
            if escaped { escaped = false; continue }
            switch byte {
            case 0x5c where quoted: escaped = true
            case 0x22: quoted.toggle()
            case 0x3a where !quoted: count += 1
            default: break
            }
        }
        return count
    }

    private static func checkKeys(_ raw: Any, _ shape: Any, path: String) throws -> Int {
        var count = 0
        if let values = raw as? [String: Any], let fields = shape as? [String: Any] {
            for key in values.keys.sorted() {
                let fullPath = "\(path).\(key)"
                guard let child = fields[key] else {
                    throw Problem(fullPath, "unknown or null field, omit unused properties")
                }
                count += 1 + (try checkKeys(values[key] as Any, child, path: fullPath))
            }
        } else if let values = raw as? [Any], let array = shape as? [Any] {
            for (index, pair) in zip(values, array).enumerated() {
                count += try checkKeys(pair.0, pair.1, path: "\(path)[\(index)]")
            }
        }
        return count
    }
}
