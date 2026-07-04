///|
/// Errors that can occur during regex pattern parsing.
pub(all) suberror ParseError {
  UnexpectedEof(Int)
  UnexpectedChar(Int, Char)
  Expected(Int, Char, Char)
  InvalidQuantifierRange(Int, Int, Int)
  InvalidCharRange(Int, Char, Char)
  InvalidGroupName(Int, Char)
  EmptyGroupName(Int)
  UnmatchedParen(Int)
} derive(Debug, Eq)

///|
priv struct Parser {
  chars      : Array[Char]
  mut pos    : Int
  mut groups : Int
}

///|
fn Parser::new(pattern : String) -> Parser {
  let chars : Array[Char] = []
  for c in pattern {
    chars.push(c)
  }
  { chars, pos: 0, groups: 1 }
}

///|
fn Parser::peek_at(self : Parser, offset : Int) -> Char? {
  let i = self.pos + offset
  if i < self.chars.length() {
    Some(self.chars[i])
  } else {
    None
  }
}

///|
fn Parser::peek(self : Parser) -> Char? {
  self.peek_at(0)
}

///|
fn Parser::next_char(self : Parser) -> Char? {
  if self.pos < self.chars.length() {
    let c = self.chars[self.pos]
    self.pos += 1
    Some(c)
  } else {
    None
  }
}

///|
fn Parser::expect(self : Parser, expected : Char) -> Unit raise ParseError {
  match self.next_char() {
    None => raise ParseError::UnexpectedEof(self.pos)
    Some(c) =>
      if c != expected {
        raise ParseError::Expected(self.pos - 1, expected, c)
      }
  }
}

///|
/// Parse a complete pattern string into a `RegexNode`.
pub fn parse(pattern : String) -> RegexNode raise ParseError {
  let p = Parser::new(pattern)
  let node = p.parse_alt()
  if p.pos < p.chars.length() {
    let c = p.chars[p.pos]
    if c == ')' {
      raise ParseError::UnmatchedParen(p.pos)
    }
    raise ParseError::UnexpectedChar(p.pos, c)
  }
  node
}

// ── Grammar ────────────────────────────────────────────────────────────────────

///|
fn Parser::parse_alt(self : Parser) -> RegexNode raise ParseError {
  let mut left = self.parse_concat()
  while self.peek() is Some('|') {
    self.pos += 1
    let right = self.parse_concat()
    left = RegexNode::Alternation(left, right)
  }
  left
}

///|
fn Parser::parse_concat(self : Parser) -> RegexNode raise ParseError {
  let nodes : Array[RegexNode] = []
  while true {
    match self.peek() {
      None | Some(')') | Some('|') => break
      _ => nodes.push(self.parse_piece())
    }
  }
  match nodes.length() {
    0 => RegexNode::Empty
    1 => nodes[0]
    _ => RegexNode::Concat(nodes)
  }
}

///|
fn Parser::parse_piece(self : Parser) -> RegexNode raise ParseError {
  let atom = self.parse_atom()
  self.parse_quantifier(atom)
}

///|
fn Parser::parse_quantifier(
  self : Parser,
  atom : RegexNode,
) -> RegexNode raise ParseError {
  match self.peek() {
    Some('*') => {
      self.pos += 1
      let non_greedy = self.consume_lazy_marker()
      RegexNode::Repeat(inner=atom, kind=RepeatKind::ZeroOrMore, non_greedy~)
    }
    Some('+') => {
      self.pos += 1
      let non_greedy = self.consume_lazy_marker()
      RegexNode::Repeat(inner=atom, kind=RepeatKind::OneOrMore, non_greedy~)
    }
    Some('?') => {
      self.pos += 1
      let non_greedy = self.consume_lazy_marker()
      RegexNode::Repeat(inner=atom, kind=RepeatKind::ZeroOrOne, non_greedy~)
    }
    Some('{') => self.try_parse_bound(atom)
    _ => atom
  }
}

///|
/// Consume a trailing `?` after a quantifier symbol (making it lazy/non-greedy).
fn Parser::consume_lazy_marker(self : Parser) -> Bool {
  if self.peek() is Some('?') {
    self.pos += 1
    true
  } else {
    false
  }
}

///|
fn Parser::try_parse_bound(
  self : Parser,
  atom : RegexNode,
) -> RegexNode raise ParseError {
  let saved = self.pos
  self.pos += 1
  match self.parse_digits() {
    None => {
      self.pos = saved
      atom
    }
    Some(min) =>
      match self.peek() {
        Some('}') => {
          self.pos += 1
          let non_greedy = self.consume_lazy_marker()
          RegexNode::Repeat(
            inner=atom,
            kind=RepeatKind::Exactly(min),
            non_greedy~,
          )
        }
        Some(',') => {
          self.pos += 1
          match self.parse_digits() {
            None =>
              match self.peek() {
                Some('}') => {
                  self.pos += 1
                  let non_greedy = self.consume_lazy_marker()
                  RegexNode::Repeat(
                    inner=atom,
                    kind=RepeatKind::AtLeast(min),
                    non_greedy~,
                  )
                }
                _ => {
                  self.pos = saved
                  atom
                }
              }
            Some(max) => {
              if max < min {
                raise ParseError::InvalidQuantifierRange(self.pos, min, max)
              }
              match self.peek() {
                Some('}') => {
                  self.pos += 1
                  let non_greedy = self.consume_lazy_marker()
                  RegexNode::Repeat(
                    inner=atom,
                    kind=RepeatKind::Between(min, max),
                    non_greedy~,
                  )
                }
                _ => {
                  self.pos = saved
                  atom
                }
              }
            }
          }
        }
        _ => {
          self.pos = saved
          atom
        }
      }
  }
}

///|
fn Parser::parse_digits(self : Parser) -> Int? {
  let mut n = 0
  let mut found = false
  while true {
    match self.peek() {
      Some(c) if c >= '0' && c <= '9' => {
        n = n * 10 + (c.to_int() - '0'.to_int())
        self.pos += 1
        found = true
      }
      _ => break
    }
  }
  if found {
    Some(n)
  } else {
    None
  }
}

// ── Atoms ──────────────────────────────────────────────────────────────────────

///|
fn Parser::parse_atom(self : Parser) -> RegexNode raise ParseError {
  match self.peek() {
    None => raise ParseError::UnexpectedEof(self.pos)
    Some('.') => {
      self.pos += 1
      RegexNode::AnyChar
    }
    Some('^') => {
      self.pos += 1
      RegexNode::Anchor(AnchorKind::Start)
    }
    Some('$') => {
      self.pos += 1
      RegexNode::Anchor(AnchorKind::End)
    }
    Some('\\') => {
      self.pos += 1
      self.parse_escape_node()
    }
    Some('[') => {
      self.pos += 1
      self.parse_charclass()
    }
    Some('(') => {
      self.pos += 1
      self.parse_group()
    }
    Some(')') => raise ParseError::UnmatchedParen(self.pos)
    Some(c) => {
      self.pos += 1
      RegexNode::Literal(c)
    }
  }
}

///|
fn Parser::parse_escape_node(self : Parser) -> RegexNode raise ParseError {
  match self.next_char() {
    None => raise ParseError::UnexpectedEof(self.pos)
    Some('d') =>
      RegexNode::CharClass(
        elems=[ClassElem::Shorthand(CharShorthand::Digit)],
        negated=false,
      )
    Some('D') =>
      RegexNode::CharClass(
        elems=[ClassElem::Shorthand(CharShorthand::Digit)],
        negated=true,
      )
    Some('w') =>
      RegexNode::CharClass(
        elems=[ClassElem::Shorthand(CharShorthand::Word)],
        negated=false,
      )
    Some('W') =>
      RegexNode::CharClass(
        elems=[ClassElem::Shorthand(CharShorthand::Word)],
        negated=true,
      )
    Some('s') =>
      RegexNode::CharClass(
        elems=[ClassElem::Shorthand(CharShorthand::Space)],
        negated=false,
      )
    Some('S') =>
      RegexNode::CharClass(
        elems=[ClassElem::Shorthand(CharShorthand::Space)],
        negated=true,
      )
    Some('n') => RegexNode::Literal('\n')
    Some('t') => RegexNode::Literal('\t')
    Some('r') => RegexNode::Literal('\r')
    Some('f') => RegexNode::Literal('\u{0c}')
    Some('v') => RegexNode::Literal('\u{0b}')
    Some('0') => RegexNode::Literal('\u{00}')
    Some('a') => RegexNode::Literal('\u{07}')
    Some('b') => RegexNode::Literal('\u{08}')
    Some(c) => RegexNode::Literal(c)
  }
}

// ── Character classes ──────────────────────────────────────────────────────────

///|
fn Parser::parse_charclass(self : Parser) -> RegexNode raise ParseError {
  let negated = if self.peek() is Some('^') {
    self.pos += 1
    true
  } else {
    false
  }
  let elems : Array[ClassElem] = []
  if self.peek() is Some(']') {
    elems.push(ClassElem::Single(']'))
    self.pos += 1
  }
  while true {
    match self.peek() {
      None => raise ParseError::UnexpectedEof(self.pos)
      Some(']') => break
      Some('\\') => {
        self.pos += 1
        elems.push(self.parse_class_escape())
      }
      Some(c) => {
        self.pos += 1
        let is_range = self.peek() is Some('-') &&
          self.peek_at(1) is Some(c2) &&
          c2 != ']'
        if is_range {
          self.pos += 1
          match self.next_char() {
            None => raise ParseError::UnexpectedEof(self.pos)
            Some(c2) => {
              if c2 < c {
                raise ParseError::InvalidCharRange(self.pos, c, c2)
              }
              elems.push(ClassElem::Range({ from: c, to: c2 }))
            }
          }
        } else {
          elems.push(ClassElem::Single(c))
        }
      }
    }
  }
  self.pos += 1
  RegexNode::CharClass(elems~, negated~)
}

///|
fn Parser::parse_class_escape(self : Parser) -> ClassElem raise ParseError {
  match self.next_char() {
    None => raise ParseError::UnexpectedEof(self.pos)
    Some('d') => ClassElem::Shorthand(CharShorthand::Digit)
    Some('D') => ClassElem::Shorthand(CharShorthand::NonDigit)
    Some('w') => ClassElem::Shorthand(CharShorthand::Word)
    Some('W') => ClassElem::Shorthand(CharShorthand::NonWord)
    Some('s') => ClassElem::Shorthand(CharShorthand::Space)
    Some('S') => ClassElem::Shorthand(CharShorthand::NonSpace)
    Some('n') => ClassElem::Single('\n')
    Some('t') => ClassElem::Single('\t')
    Some('r') => ClassElem::Single('\r')
    Some('f') => ClassElem::Single('\u{0c}')
    Some('v') => ClassElem::Single('\u{0b}')
    Some('0') => ClassElem::Single('\u{00}')
    Some(c) => ClassElem::Single(c)
  }
}

// ── Groups ─────────────────────────────────────────────────────────────────────

///|
fn Parser::parse_group(self : Parser) -> RegexNode raise ParseError {
  match (self.peek(), self.peek_at(1)) {
    (Some('?'), Some(':')) => {
      self.pos += 2
      let inner = self.parse_alt()
      self.expect(')')
      RegexNode::NonCapturing(inner)
    }
    (Some('?'), Some('P')) if self.peek_at(2) is Some('<') => {
      self.pos += 3
      let name = self.parse_group_name()
      self.expect('>')
      let idx = self.groups
      self.groups += 1
      let inner = self.parse_alt()
      self.expect(')')
      RegexNode::NamedGroup(inner~, index=idx, name~)
    }
    _ => {
      let idx = self.groups
      self.groups += 1
      let inner = self.parse_alt()
      self.expect(')')
      RegexNode::Group(inner~, index=idx)
    }
  }
}

///|
fn Parser::parse_group_name(self : Parser) -> String raise ParseError {
  let sb = StringBuilder::new()
  while true {
    match self.peek() {
      None => raise ParseError::UnexpectedEof(self.pos)
      Some('>') => break
      Some(c) => {
        let valid = (c >= 'a' && c <= 'z') ||
          (c >= 'A' && c <= 'Z') ||
          (c >= '0' && c <= '9') ||
          c == '_'
        if valid {
          sb.write_char(c)
          self.pos += 1
        } else {
          raise ParseError::InvalidGroupName(self.pos, c)
        }
      }
    }
  }
  let name = sb.to_string()
  if name == "" {
    raise ParseError::EmptyGroupName(self.pos)
  }
  name
}
