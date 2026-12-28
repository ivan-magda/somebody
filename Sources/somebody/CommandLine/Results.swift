import Foundation

/// The JSON printed by a successful validate command.
struct Validation: Encodable {
  let status = "valid"
  let version = CLI.version
  let profilePath: String
  let summary: Summary
  let plan: Plan
}

/// The JSON printed when a command cannot produce its normal result.
struct Failure: Encodable {
  let status = "failed"
  let version = CLI.version
  let profilePath: String?
  let errors: [String]
  let nextStep: String
}
