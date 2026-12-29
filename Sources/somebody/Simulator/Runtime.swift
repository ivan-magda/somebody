import Foundation

/// An iOS runtime as listed by simctl.
struct Runtime: Decodable {
  struct DeviceType: Decodable {
    let productFamily: String?
    let identifier: String
  }

  let identifier: String
  let version: String
  var buildversion: String?
  let isAvailable: Bool
  let supportedDeviceTypes: [DeviceType]?
  let supportedArchitectures: [String]?

  /// Prefer the iPhone 17, otherwise take any iPhone.
  var iPhone: DeviceType? {
    let deviceTypes = supportedDeviceTypes ?? []
    return deviceTypes.first { $0.identifier.hasSuffix(".iPhone-17") }
      ?? deviceTypes.first { $0.productFamily == "iPhone" }
  }

  var isSupported: Bool {
    let isRecentVersion = version.compare("26.0", options: .numeric) != .orderedAscending
    // Older simctl versions do not list architectures.
    let runsOnAppleSilicon = supportedArchitectures?.contains("arm64") != false
    return identifier.hasPrefix("com.apple.CoreSimulator.SimRuntime.iOS-")
      && isAvailable
      && isRecentVersion
      && runsOnAppleSilicon
      && iPhone != nil
  }
}
