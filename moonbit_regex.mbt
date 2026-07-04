// Public types for the moonbit_regex library.
// All types that callers construct, inspect, or pattern-match live here.

///|
/// An error that can occur when compiling a regular-expression pattern.
pub suberror RegexError {
  /// The pattern could not be parsed (syntax error).
  ParseError(String)
} derive(Eq, Show)



///|
/// A single match within the subject string.
///
/// Both `start` and `end_` are character indices (Unicode codepoint offsets),
/// not byte offsets.
pub struct Match {
  start : Int
  end_  : Int
  value : String
} derive(Eq, Show, Debug)



///|
/// The collection of capture groups produced by a successful match.
///
/// - `full` — the overall match (equivalent to group 0).
/// - `groups` — indexed capture groups starting at 1; `None` means the group
///   did not participate in the match.
pub struct Captures {
  full   : Match
  groups : Array[Match?]
  named  : Map[String, Match]
}

///|
/// A compiled regular expression ready to match against strings.
///
/// Create one with [`compile`].
pub struct Regex {
  pattern    : String
  priv nfa   : @nfa.Nfa
  priv num_groups : Int
}
