import Testing

@testable import somebody

struct InstallProgressTests {
  @Test func mediaDoesNotReplaceBootOrResetElapsedTime() {
    // given
    var status = InstallProgress.Status(phase: "Starting iOS…")

    // when
    status.media = "12/20 media files prepared"

    // then
    #expect(status.line(elapsed: 36) == "36s · Starting iOS… · 12/20 media files prepared")
  }

  @Test func verifiedTotalsDoNotRepeatTheLastStoreMessage() {
    // given
    var snapshot = Snapshot(plan: singleContactPlan)
    snapshot.message = "contacts: 1/1 verified"
    snapshot.stores["contacts"]?.status = .verified
    snapshot.stores["contacts"]?.confirmed = 1
    var status = InstallProgress.Status()

    // when
    status.observe(snapshot)

    // then
    #expect(status.line(elapsed: 5) == "5s · Checking records · 1/1 verified")
  }

  @Test func permissionInstructionsWaitForTheAssistantAndExpireOnVerification() {
    // given
    let progress = InstallProgress()
    var snapshot = Snapshot(plan: singleContactPlan)
    snapshot.stores["contacts"]?.status = .permission
    snapshot.message = "Allow Contacts access"
    let prompt = snapshot.message

    // when
    progress.observe(snapshot)

    // then
    #expect(progress.updatePrompt(prompt, phase: "Waiting for your choice"))

    // when
    snapshot.stores["contacts"]?.status = .verifying
    snapshot.message = "Reading back contacts"
    progress.observe(snapshot)

    // then
    #expect(!progress.updatePrompt(prompt, phase: "Waiting for your choice"))
  }
}
