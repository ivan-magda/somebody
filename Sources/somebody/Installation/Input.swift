import Foundation

/// Bind the digest to the exact bytes that supplied the profile.
struct ProfileFile {
  let url: URL
  let digest: String
  let profile: Profile

  init(_ url: URL) throws {
    let (profile, data) = try Profile.read(from: url)
    self.url = url
    self.profile = profile
    digest = Resources.digest(data)
  }
}

/// Only validation and installation need to expand the profile.
struct Input {
  let url: URL
  let digest: String
  let plan: Plan
  let summary: Summary

  init(_ url: URL) throws {
    try self.init(ProfileFile(url))
  }

  init(_ file: ProfileFile) throws {
    url = file.url
    digest = file.digest
    plan = try Planner.expand(file.profile)
    summary = try Summary(plan, profile: file.profile)
  }
}
