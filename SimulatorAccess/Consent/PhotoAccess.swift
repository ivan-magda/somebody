import XCTest

/// Only invoked on a new, dedicated iPhone if simctl's Photos grant had no effect.
final class PhotoAccess: XCTestCase {
  @MainActor func testFirstLaunch() {
    let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    let alert = springboard.alerts.firstMatch
    let title = "“Somebody” would like full access to your Photo Library."
    let purpose = "Add and check the photos and videos in your profile on this Simulator."
    let allowButton = alert.buttons["Allow Full Access"]

    // Never accept another app's alert, a different permission, or an
    // unfamiliar localization. The CLI can show the phone for manual setup.
    guard alert.waitForExistence(timeout: 360),
      alert.label == title,
      alert.staticTexts[purpose].exists,
      allowButton.exists
    else {
      return
    }
    allowButton.tap()
  }
}
