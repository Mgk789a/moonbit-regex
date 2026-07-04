///|
/// A contiguous range of characters used inside character-class expressions.
pub(all) struct CharRange {
  from : Char
  to   : Char
} derive(Debug, Eq)

///|
/// A POSIX-style character-class shorthand such as `\d` or `\w`.
pub(all) enum CharShorthand {
  /// `\d` — decimal digits `[0-9]`
  Digit
  /// `\D` — non-digits
  NonDigit
  /// `\w` — word characters `[a-zA-Z0-9_]`
  Word
  /// `\W` — non-word characters
  NonWord
  /// `\s` — whitespace
  Space
  /// `\S` — non-whitespace
  NonSpace
} derive(Debug, Eq)

///|
/// A single element inside a character-class expression `[...]`.
pub(all) enum ClassElem {
  Range(CharRange)
  Shorthand(CharShorthand)
  Single(Char)
} derive(Debug, Eq)

///|
/// The kind of repetition described by a quantifier.
pub(all) enum RepeatKind {
  ZeroOrMore
  OneOrMore
  ZeroOrOne
  Exactly(Int)
  AtLeast(Int)
  Between(Int, Int)
} derive(Debug, Eq)

///|
/// The kind of a zero-width anchor assertion.
pub(all) enum AnchorKind {
  Start
  End
} derive(Debug, Eq)

///|
/// An abstract syntax tree node for a compiled regular-expression fragment.
pub(all) enum RegexNode {
  Literal(Char)
  AnyChar
  CharClass(elems~ : Array[ClassElem], negated~ : Bool)
  Anchor(AnchorKind)
  Concat(Array[RegexNode])
  Alternation(RegexNode, RegexNode)
  /// `non_greedy~` is true for lazy quantifiers (`*?`, `+?`, `??`).
  Repeat(inner~ : RegexNode, kind~ : RepeatKind, non_greedy~ : Bool)
  Group(inner~ : RegexNode, index~ : Int)
  NonCapturing(RegexNode)
  NamedGroup(inner~ : RegexNode, index~ : Int, name~ : String)
  Empty
} derive(Debug)
