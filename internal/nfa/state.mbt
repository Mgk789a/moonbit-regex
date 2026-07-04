///|
/// The kind of an NFA state's primary transition.
pub(all) enum NfaTrans {
  /// Accepting / match state. No outgoing transitions.
  Accept
  /// Match a specific character, then go to `out1`.
  Literal(Char)
  /// Match any character except `\n`, then go to `out1`.
  AnyChar
  /// Match a character from a class expression, then go to `out1`.
  CharClass(elems~ : Array[@ast.ClassElem], negated~ : Bool)
  /// ε-split: branch to both `out1` and `out2`.
  Split
  /// ε-transition: go to `out1`.
  Eps
  /// Zero-width assertion: succeed only at the start of the string (pos == 0).
  AssertStart
  /// Zero-width assertion: succeed only at the end of the string.
  AssertEnd
  /// Mark the start of capture group `group_idx` at the current position.
  SaveStart
  /// Mark the end of capture group `group_idx` at the current position.
  SaveEnd
} derive(Debug)

///|
/// A single state in the Thompson NFA.
///
/// - `out1` is the primary successor state (used by all non-`Accept` kinds).
/// - `out2` is the secondary successor (used only by `Split`).
/// - `group_idx` carries the capture-group index for `SaveStart`/`SaveEnd`.
/// - Sentinel value `-1` means "dangling" (not yet connected).
pub struct NfaState {
  id        : Int
  trans     : NfaTrans
  mut out1  : Int
  mut out2  : Int
  group_idx : Int
} derive(Debug)

///|
/// A half-built NFA fragment produced during Thompson construction.
///
/// `start` is the entry state; `outs` lists all dangling output slots that
/// must be connected to the next fragment's start.  Each slot is a pair
/// `(state_id, port)` where `port == 0` means `out1` and `port == 1` means
/// `out2`.
pub(all) struct Fragment {
  start : Int
  outs  : Array[(Int, Int)]
} derive(Debug)

///|
/// The compiled NFA produced by the builder.
pub(all) struct Nfa {
  states     : Array[NfaState]
  start      : Int
  accept     : Int
  num_groups : Int
  /// Maps group name -> group index for named captures.
  names      : Map[String, Int]
} derive(Debug)
