// compile.mbt — pattern compilation entry point.

///|
/// Compile a regular-expression `pattern` into a [`Regex`] value.
///
/// Returns [`RegexError::ParseError`] when the pattern contains a syntax error.
///
/// ```
/// let re = compile("\\d{3}-\\d{4}")
/// assert_true(re.is_match("555-1234"))
/// ```
pub fn compile(pattern : String) -> Regex raise RegexError {
  let node = @ast.parse(pattern) catch {
    e => raise RegexError::ParseError(fmt_parse_error(e, pattern))
  }
  let num_groups = count_groups(node)
  let compiled = @nfa.build(node, num_groups)
  Regex::{ pattern, nfa: compiled, num_groups }
}

// ── Helpers ────────────────────────────────────────────────────────────────────

///|
fn fmt_parse_error(e : @ast.ParseError, pattern : String) -> String {
  match e {
    @ast.ParseError::UnexpectedEof(pos) =>
      "unexpected end of pattern at position \{pos} in /\{pattern}/"
    @ast.ParseError::UnexpectedChar(pos, c) =>
      "unexpected character '\{c}' at position \{pos} in /\{pattern}/"
    @ast.ParseError::Expected(pos, exp, got) =>
      "expected '\{exp}' but found '\{got}' at position \{pos} in /\{pattern}/"
    @ast.ParseError::InvalidQuantifierRange(pos, m, n) =>
      "invalid quantifier range {\{m},\{n}} at position \{pos}: min > max"
    @ast.ParseError::InvalidCharRange(pos, from, to) =>
      "invalid character range '\{from}'-'\{to}' at position \{pos}"
    @ast.ParseError::InvalidGroupName(pos, c) =>
      "invalid character '\{c}' in group name at position \{pos}"
    @ast.ParseError::EmptyGroupName(pos) =>
      "empty group name at position \{pos}"
    @ast.ParseError::UnmatchedParen(pos) =>
      "unmatched ')' at position \{pos}"
  }
}

///|
/// Count the total number of capturing groups in a node.
fn count_groups(node : @ast.RegexNode) -> Int {
  match node {
    @ast.RegexNode::Group(inner~, ..) => 1 + count_groups(inner)
    @ast.RegexNode::NamedGroup(inner~, ..) => 1 + count_groups(inner)
    @ast.RegexNode::NonCapturing(inner) => count_groups(inner)
    @ast.RegexNode::Concat(nodes) => {
      let mut total = 0
      for n in nodes {
        total += count_groups(n)
      }
      total
    }
    @ast.RegexNode::Alternation(l, r) => count_groups(l) + count_groups(r)
    @ast.RegexNode::Repeat(inner~, ..) => count_groups(inner)
    _ => 0
  }
}
