import Foundation

extension Profile {
  static let maxBytes = 2 * 1024 * 1024

  static func read(from url: URL) throws -> (Profile, Data) {
    let attributes = try url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
    guard attributes.isRegularFile == true else {
      throw Problem("profile", "expected a regular JSON file")
    }
    guard let size = attributes.fileSize, size <= maxBytes else {
      throw Problem("profile", "maximum size is 2 MiB")
    }

    let data = try Data(contentsOf: url)
    return (try decode(data), data)
  }

  static func decode(_ data: Data) throws -> Profile {
    guard data.count <= maxBytes else {
      throw Problem("profile", "maximum size is 2 MiB")
    }
    // Foundation also auto-detects UTF-16/32. Even ASCII encoded that way
    // can form valid UTF-8 bytes, but contains literal NULs, illegal in JSON.
    let bytes = data.span
    let hasNUL = bytes.indices.contains { bytes[$0] == 0 }
    guard !hasNUL, (try? UTF8Span(validating: bytes)) != nil else {
      throw Problem("profile", "expected UTF-8 JSON")
    }

    do {
      let profile = try JSON.decode(Profile.self, from: data)
      try checkProperties(of: profile, in: data)
      return profile
    } catch DecodingError.keyNotFound(let key, let context) {
      throw Problem(path(to: context.codingPath + [key]), "required field missing")
    } catch DecodingError.typeMismatch(_, let context),
      DecodingError.valueNotFound(_, let context),
      DecodingError.dataCorrupted(let context)
    {
      throw Problem(path(to: context.codingPath), context.debugDescription)
    }
  }

  private static func path(to codingPath: [any CodingKey]) -> String {
    codingPath.reduce("profile") { path, key in
      if let index = key.intValue {
        path + "[\(index)]"
      } else {
        path + ".\(key.stringValue)"
      }
    }
  }
}

// MARK: - Strict JSON

extension Profile {
  /// Codable ignores misspelled optional properties. Compare the keys
  /// with the decoded shape before allowing such omissions to reach iOS.
  private static func checkProperties(of profile: Profile, in data: Data) throws {
    let input = try JSONSerialization.jsonObject(with: data)
    let encoded = try JSON.encode(profile)

    // Synthesized Codable only emits keys it read. Unknown, null and duplicate
    // keys all increase the input count. Keep the full walk for diagnostics,
    // including when a trailing comma accompanies a misspelled field.
    if let written = try? data.withUnsafeBytes(countWrittenProperties),
      let known = try? encoded.withUnsafeBytes(countWrittenProperties),
      written == known
    {
      return
    }

    let decoded = try JSONSerialization.jsonObject(with: encoded)
    let knownCount = try countKnownProperties(in: input, decoded: decoded, path: "profile")

    let writtenCount = try data.withUnsafeBytes(countWrittenProperties)
    guard writtenCount == knownCount else {
      throw Problem("profile", "duplicate JSON property, use each key only once")
    }
  }

  private static func countKnownProperties(
    in input: Any,
    decoded: Any,
    path: String
  ) throws -> Int {
    var count = 0
    if let inputObject = input as? [String: Any], let decodedObject = decoded as? [String: Any] {
      for (key, value) in inputObject.sorted(by: { $0.key < $1.key }) {
        let keyPath = "\(path).\(key)"
        guard let decodedValue = decodedObject[key] else {
          throw Problem(keyPath, "unknown or null field, omit unused properties")
        }
        count += 1
        count += try countKnownProperties(in: value, decoded: decodedValue, path: keyPath)
      }
    } else if let inputArray = input as? [Any], let decodedArray = decoded as? [Any] {
      for (index, (value, decodedValue)) in zip(inputArray, decodedArray).enumerated() {
        count += try countKnownProperties(
          in: value,
          decoded: decodedValue,
          path: "\(path)[\(index)]"
        )
      }
    }
    return count
  }

  /// Foundation collapses duplicate keys and accepts trailing commas. Scan
  /// structural bytes only after decoding, when strings and escapes are valid.
  private static func countWrittenProperties(in data: UnsafeRawBufferPointer) throws -> Int {
    var count = 0
    var isInString = false
    var isEscaped = false
    var isAfterComma = false

    for byte in data {
      if isEscaped {
        isEscaped = false
        continue
      }

      switch byte {
      case UInt8(ascii: "\\") where isInString:
        isEscaped = true
      case UInt8(ascii: "\""):
        isInString.toggle()
      case UInt8(ascii: ":") where !isInString:
        count += 1
      case UInt8(ascii: " "), UInt8(ascii: "\t"), UInt8(ascii: "\n"), UInt8(ascii: "\r"):
        continue
      case UInt8(ascii: "]"), UInt8(ascii: "}"):
        if isAfterComma {
          throw Problem("profile", "remove the trailing comma")
        }
      default:
        break
      }
      isAfterComma = !isInString && byte == UInt8(ascii: ",")
    }
    return count
  }
}
