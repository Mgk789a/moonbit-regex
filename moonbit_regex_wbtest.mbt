// White-box tests for internal AST and NFA packages.

///|
test "internal: parse alternation" {
  let node = try! @ast.parse("a|b")
  assert_true(node is @ast.RegexNode::Alternation(_, _))
}

///|
test "internal: parse concat produces Concat node" {
  let node = try! @ast.parse("abc")
  assert_true(node is @ast.RegexNode::Concat(_))
}

///|
test "internal: parse anchor start" {
  let node = try! @ast.parse("^hello")
  assert_true(node is @ast.RegexNode::Concat(_))
}

///|
test "internal: parse repeat star" {
  let node = try! @ast.parse("a*")
  assert_true(
    node is @ast.RegexNode::Repeat(kind=@ast.RepeatKind::ZeroOrMore, ..),
  )
}

///|
test "internal: parse repeat plus" {
  let node = try! @ast.parse("a+")
  assert_true(
    node is @ast.RegexNode::Repeat(kind=@ast.RepeatKind::OneOrMore, ..),
  )
}

///|
test "internal: parse repeat question" {
  let node = try! @ast.parse("a?")
  assert_true(
    node is @ast.RegexNode::Repeat(kind=@ast.RepeatKind::ZeroOrOne, ..),
  )
}

///|
test "internal: parse non-greedy star" {
  let node = try! @ast.parse("a*?")
  assert_true(node is @ast.RegexNode::Repeat(non_greedy=true, ..))
}

///|
test "internal: parse exact count" {
  let node = try! @ast.parse("a{3}")
  assert_true(
    node is @ast.RegexNode::Repeat(kind=@ast.RepeatKind::Exactly(3), ..),
  )
}

///|
test "internal: parse bounded count" {
  let node = try! @ast.parse("a{2,5}")
  assert_true(
    node is @ast.RegexNode::Repeat(kind=@ast.RepeatKind::Between(2, 5), ..),
  )
}

///|
test "internal: parse charclass" {
  let node = try! @ast.parse("[a-z]")
  assert_true(node is @ast.RegexNode::CharClass(negated=false, ..))
}

///|
test "internal: parse negated charclass" {
  let node = try! @ast.parse("[^0-9]")
  assert_true(node is @ast.RegexNode::CharClass(negated=true, ..))
}

///|
test "internal: parse named group" {
  let node = try! @ast.parse("(?P<word>\\w+)")
  assert_true(node is @ast.RegexNode::NamedGroup(name="word", ..))
}

///|
test "internal: parse non-capturing group" {
  let node = try! @ast.parse("(?:abc)")
  assert_true(node is @ast.RegexNode::NonCapturing(_))
}

///|
test "internal: NFA build produces valid state count" {
  let node = try! @ast.parse("ab")
  let nfa = @nfa.build(node, 0)
  assert_true(nfa.states.length() >= 4)
}

///|
test "internal: parse error on unmatched paren" {
  try @ast.parse(")") catch {
    @ast.ParseError::UnmatchedParen(_) => ()
    _ => fail("expected UnmatchedParen error")
  } noraise {
    _ => fail("parse should have raised an error")
  }
}

///|
test "internal: parse error on bad quantifier range" {
  try @ast.parse("a{5,2}") catch {
    @ast.ParseError::InvalidQuantifierRange(_, _, _) => ()
    _ => fail("expected InvalidQuantifierRange error")
  } noraise {
    _ => fail("parse should have raised an error")
  }
}

///|
test "internal: parse error on empty group name" {
  try @ast.parse("(?P<>abc)") catch {
    @ast.ParseError::EmptyGroupName(_) => ()
    _ => fail("expected EmptyGroupName error")
  } noraise {
    _ => fail("parse should have raised an error")
  }
}
