/// Name the fields that no longer match the profile.
///
///     changedFields(["title": event.title == spec.title])
func changedFields(_ matches: KeyValuePairs<String, Bool>) -> [String] {
  matches.filter { !$0.value }.map(\.key)
}
