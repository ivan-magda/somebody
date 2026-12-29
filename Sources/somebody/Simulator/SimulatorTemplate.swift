import Foundation

/// A template is reserved before creation, identified by UDID before first boot,
/// and only eligible for cloning after a verified shutdown.
struct SimulatorTemplate: Codable {
  struct Key: Codable, Equatable {
    let runtime: String
    let build: String
    let deviceType: String

    init(runtime: Runtime) throws {
      guard let model = runtime.iPhone, let build = runtime.buildversion, !build.isEmpty else {
        throw Problem("Cannot identify the Simulator model and runtime build for --clone.")
      }

      self.runtime = runtime.identifier
      self.build = build
      deviceType = model.identifier
    }
  }

  let key: Key
  let token: UUID
  var udid: UUID?
  var ready = false
  var lastUsedAt: String?

  var name: String { "Somebody Template · \(token.uuidString)" }

  func checkedDevice(
    in listing: Simulator.DeviceListing,
    state: String
  ) throws -> Simulator.ListedDevice {
    guard let udid,
      let device = listing.devices[key.runtime]?.first(where: { $0.udid == udid }),
      device.name == name,
      device.deviceTypeIdentifier == key.deviceType,
      device.isAvailable
    else {
      throw Problem("Template \(name) is missing, unavailable or changed. Check Device Hub.")
    }

    guard device.state == state else {
      let action: String
      if state == "Shutdown" {
        action = "Shut it down in Device Hub before retrying."
      } else {
        action = "Check Device Hub before retrying."
      }
      throw Problem("Expected template \(udid) to be \(state). \(action)")
    }

    if ready && device.lastUsedAt != lastUsedAt {
      throw Problem("Template \(name) has been used since setup. Use --new for a fresh iPhone.")
    }

    return device
  }
}
