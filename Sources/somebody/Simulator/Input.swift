import Foundation

/// A validated profile file together with everything derived from it.
struct Input {
  let url: URL
  let digest: String
  let plan: Plan
  let summary: Summary

  init(_ url: URL) throws {
    let (profile, data) = try Profile.read(from: url)
    self.url = url
    digest = Resources.digest(data)
    plan = try Planner.expand(profile)
    summary = try Summary(plan, profile: profile)
  }
}
