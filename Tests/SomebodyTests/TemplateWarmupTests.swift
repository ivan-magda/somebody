import Testing

@testable import somebody

struct TemplateWarmupTests {
  @Test func deadlineCannotTurnAnUnobservedTemplateIntoAReadyOne() async {
    // given
    let folder = temporaryURL()

    // when
    let failure = await #expect(throws: Problem.self) {
      try await TemplateWarmup.wait(dataPath: folder.path, timeout: .zero)
    }

    // then
    #expect(failure?.message.contains("--clone") == true)
  }

  @Test func earlyPauseDoesNotEndWarmup() {
    // given
    var activity = TemplateWarmup.Activity()
    let quiet = "218000\tMobileAsset\n0\tDownloads"
    _ = activity.isReady(after: .zero, usage: quiet)

    // when
    let firstMinute = activity.isReady(after: .seconds(60), usage: quiet)
    let secondMinute = activity.isReady(after: .seconds(120), usage: quiet)

    // then
    #expect(!firstMinute)
    #expect(secondMinute)
  }

  @Test(arguments: ["218000\tMobileAsset\n512\tDownloads", "218000\tMobileAsset", nil])
  func downloadsOrMissingSamplesRestartTheQuietPeriod(_ busy: String?) {
    // given
    var activity = TemplateWarmup.Activity()
    let quiet = "218000\tMobileAsset\n0\tDownloads"
    _ = activity.isReady(after: .seconds(50), usage: quiet)

    // when
    let interrupted = activity.isReady(after: .seconds(120), usage: busy)
    let resumed = activity.isReady(after: .seconds(125), usage: quiet)
    let tooSoon = activity.isReady(after: .seconds(180), usage: quiet)
    let settled = activity.isReady(after: .seconds(185), usage: quiet)

    // then
    #expect(!interrupted)
    #expect(!resumed)
    #expect(!tooSoon)
    #expect(settled)
  }

  @Test func assetGrowthAccumulatesAcrossSamples() {
    // given
    var activity = TemplateWarmup.Activity()
    _ = activity.isReady(after: .seconds(60), usage: "218000\tMobileAsset\n0\tDownloads")
    _ = activity.isReady(after: .seconds(90), usage: "218800\tMobileAsset\n0\tDownloads")

    // when
    let growing = activity.isReady(after: .seconds(120), usage: "219600\tMobileAsset\n0\tDownloads")
    let settled = activity.isReady(after: .seconds(180), usage: "219704\tMobileAsset\n0\tDownloads")

    // then
    #expect(!growing)
    #expect(settled)
  }
}
