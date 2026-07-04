// Comprehensive black-box tests for moonbit_regex public API.

// ── compile ───────────────────────────────────────────────────────────────────

///|
test "compile: valid patterns succeed" {
  let patterns = [
    "a", "abc", "a|b", "a*", "a+", "a?", "a{3}", "a{2,5}", "a{2,}",
    ".", "^a", "b$", "[abc]", "[a-z]", "[^0-9]",
    "(abc)", "(?:abc)", "(?P<name>\\w+)",
    "\\d+", "\\w{3,}", "\\s*", "(a|b)*c",
  ]
  for p in patterns {
    try compile(p) catch {
      e => fail("pattern /\{p}/ failed to compile: \{e}")
    } noraise {
      _ => ()
    }
  }
}

///|
test "compile: invalid patterns return ParseError" {
  try compile("(?P<>abc)") catch {
    RegexError::ParseError(_) => ()
    e => fail("unexpected error: \{e}")
  } noraise {
    _ => fail("should have raised ParseError")
  }
}

///|
test "compile: unmatched paren raises ParseError" {
  try compile("a)b") catch {
    RegexError::ParseError(_) => ()
    e => fail("unexpected error: \{e}")
  } noraise {
    _ => fail("should have raised ParseError")
  }
}

// ── is_match ──────────────────────────────────────────────────────────────────

///|
test "is_match: literals" {
  let re = try! compile("hello")
  assert_true(re.is_match("hello world"))
  assert_true(re.is_match("say hello"))
  assert_false(re.is_match("hell"))
  assert_false(re.is_match("HELLO"))
}

///|
test "is_match: anchor start" {
  let re = try! compile("^hello")
  assert_true(re.is_match("hello world"))
  assert_false(re.is_match("say hello"))
}

///|
test "is_match: anchor end" {
  let re = try! compile("world$")
  assert_true(re.is_match("hello world"))
  assert_false(re.is_match("world tour"))
}

///|
test "is_match: anchor both" {
  let re = try! compile("^hello$")
  assert_true(re.is_match("hello"))
  assert_false(re.is_match("hello world"))
  assert_false(re.is_match("say hello"))
}

///|
test "is_match: dot any char" {
  let re = try! compile("a.b")
  assert_true(re.is_match("axb"))
  assert_true(re.is_match("a b"))
  assert_false(re.is_match("a\nb"))
  assert_false(re.is_match("ab"))
}

///|
test "is_match: star quantifier" {
  let re = try! compile("ab*c")
  assert_true(re.is_match("ac"))
  assert_true(re.is_match("abc"))
  assert_true(re.is_match("abbbbc"))
  assert_false(re.is_match("aXc"))
}

///|
test "is_match: plus quantifier" {
  let re = try! compile("ab+c")
  assert_false(re.is_match("ac"))
  assert_true(re.is_match("abc"))
  assert_true(re.is_match("abbbbc"))
}

///|
test "is_match: question quantifier" {
  let re = try! compile("colou?r")
  assert_true(re.is_match("color"))
  assert_true(re.is_match("colour"))
  assert_false(re.is_match("colouur"))
}

///|
test "is_match: alternation" {
  let re = try! compile("cat|dog|bird")
  assert_true(re.is_match("I have a cat"))
  assert_true(re.is_match("my dog is friendly"))
  assert_true(re.is_match("a small bird"))
  assert_false(re.is_match("a fish"))
}

///|
test "is_match: character classes" {
  let digit = try! compile("[0-9]")
  assert_true(digit.is_match("abc3"))
  assert_false(digit.is_match("abcdef"))

  let upper = try! compile("[A-Z]+")
  assert_true(upper.is_match("Hello World"))
  assert_false(upper.is_match("hello"))
}

///|
test "is_match: negated character class" {
  let re = try! compile("^[^aeiou]+$")
  assert_true(re.is_match("rhythm"))
  assert_false(re.is_match("hello"))
}

///|
test "is_match: shorthand \\d" {
  let re = try! compile("\\d{3}-\\d{4}")
  assert_true(re.is_match("555-1234"))
  assert_false(re.is_match("555-123"))
}

///|
test "is_match: shorthand \\w" {
  let re = try! compile("^\\w+$")
  assert_true(re.is_match("hello_world"))
  assert_false(re.is_match("hello world"))
}

///|
test "is_match: shorthand \\s" {
  let re = try! compile("\\s+")
  assert_true(re.is_match("   "))
  assert_false(re.is_match("abc"))
}

///|
test "is_match: exact count {n}" {
  let re = try! compile("a{3}")
  assert_true(re.is_match("aaa"))
  assert_true(re.is_match("aaaa"))
  assert_false(re.is_match("aa"))
}

///|
test "is_match: bounded count {m,n}" {
  let re = try! compile("^a{2,4}$")
  assert_false(re.is_match("a"))
  assert_true(re.is_match("aa"))
  assert_true(re.is_match("aaa"))
  assert_true(re.is_match("aaaa"))
  assert_false(re.is_match("aaaaa"))
}

///|
test "is_match: non-capturing group" {
  let re = try! compile("(?:ab)+c")
  assert_true(re.is_match("abc"))
  assert_true(re.is_match("ababc"))
  assert_false(re.is_match("ac"))
}

// ── find ──────────────────────────────────────────────────────────────────────

///|
test "find: basic substring" {
  let re = try! compile("\\d+")
  match re.find("foo 42 bar") {
    None => fail("expected a match")
    Some(m) => {
      inspect(m.value, content="42")
      inspect(m.start, content="4")
      inspect(m.end_,  content="6")
    }
  }
}

///|
test "find: no match returns None" {
  let re = try! compile("\\d+")
  assert_true(re.find("no digits here") is None)
}

///|
test "find: anchored at start" {
  let re = try! compile("^\\w+")
  match re.find("hello world") {
    None => fail("expected a match")
    Some(m) => inspect(m.value, content="hello")
  }
}

///|
test "find: returns leftmost match" {
  let re = try! compile("[aeiou]")
  match re.find("hello") {
    None => fail("expected a match")
    Some(m) => inspect(m.value, content="e")
  }
}

// ── find_all ──────────────────────────────────────────────────────────────────

///|
test "find_all: multiple non-overlapping" {
  let re = try! compile("\\d+")
  let ms = re.find_all("3 cats, 12 dogs, and 1 bird")
  inspect(ms.length(), content="3")
  inspect(ms[0].value, content="3")
  inspect(ms[1].value, content="12")
  inspect(ms[2].value, content="1")
}

///|
test "find_all: no matches" {
  let re = try! compile("\\d+")
  let ms = re.find_all("no numbers")
  inspect(ms.length(), content="0")
}

// ── captures ──────────────────────────────────────────────────────────────────

///|
test "captures: date pattern" {
  let re = try! compile("(\\d{4})-(\\d{2})-(\\d{2})")
  match re.captures("Today is 2025-07-04!") {
    None => fail("expected a match")
    Some(caps) => {
      inspect(caps.full.value,               content="2025-07-04")
      inspect(caps.groups[0].unwrap().value, content="2025")
      inspect(caps.groups[1].unwrap().value, content="07")
      inspect(caps.groups[2].unwrap().value, content="04")
    }
  }
}

///|
test "captures: named groups" {
  let re = try! compile("(?P<user>\\w+)@(?P<host>[\\w.]+)")
  match re.captures("contact: alice@example.com please") {
    None => fail("expected a match")
    Some(caps) => {
      inspect(caps.named["user"].value, content="alice")
      inspect(caps.named["host"].value, content="example.com")
    }
  }
}

///|
test "captures: optional group not participating" {
  let re = try! compile("(a)(b)?c")
  match re.captures("ac") {
    None => fail("expected a match")
    Some(caps) => {
      inspect(caps.groups[0].unwrap().value, content="a")
      assert_true(caps.groups[1] is None)
    }
  }
}

// ── replace ───────────────────────────────────────────────────────────────────

///|
test "replace: simple literal" {
  let re = try! compile("world")
  inspect(re.replace("hello world", "MoonBit"), content="hello MoonBit")
}

///|
test "replace: capture group back-reference" {
  let re = try! compile("(\\w+)@(\\w+)\\.com")
  inspect(
    re.replace("email: user@example.com", "$1 at $2"),
    content="email: user at example",
  )
}

///|
test "replace: no match leaves text unchanged" {
  let re = try! compile("\\d+")
  inspect(re.replace("no numbers here", "X"), content="no numbers here")
}

// ── replace_all ───────────────────────────────────────────────────────────────

///|
test "replace_all: replaces every match" {
  let re = try! compile("\\d+")
  inspect(re.replace_all("a1 b22 c333", "N"), content="aN bN cN")
}

///|
test "replace_all: redact emails" {
  let re = try! compile("[\\w.]+@[\\w.]+")
  inspect(
    re.replace_all("contact a@x.com or b@y.org", "[REDACTED]"),
    content="contact [REDACTED] or [REDACTED]",
  )
}

// ── split ─────────────────────────────────────────────────────────────────────

///|
test "split: comma separator" {
  let re = try! compile(",\\s*")
  let parts = re.split("one,two, three")
  inspect(parts[0], content="one")
  inspect(parts[1], content="two")
  inspect(parts[2], content="three")
}

///|
test "split: no separator found" {
  let re = try! compile(",")
  let parts = re.split("hello")
  inspect(parts.length(), content="1")
  inspect(parts[0], content="hello")
}

///|
test "split: whitespace separator" {
  let re = try! compile("\\s+")
  let parts = re.split("foo bar baz")
  assert_true(parts.iter().any(fn(p) { p == "foo" }))
  assert_true(parts.iter().any(fn(p) { p == "bar" }))
  assert_true(parts.iter().any(fn(p) { p == "baz" }))
}

// ── Edge cases ────────────────────────────────────────────────────────────────

///|
test "edge: empty string input" {
  let re = try! compile("a*")
  assert_true(re.is_match(""))
  let re2 = try! compile("a+")
  assert_false(re2.is_match(""))
}

///|
test "edge: empty pattern matches anywhere" {
  let re = try! compile("")
  assert_true(re.is_match("hello"))
  assert_true(re.is_match(""))
}

///|
test "edge: nested groups" {
  let re = try! compile("((\\d{2}):(\\d{2}))")
  match re.captures("time 09:30 now") {
    None => fail("expected a match")
    Some(caps) => {
      inspect(caps.full.value,               content="09:30")
      inspect(caps.groups[0].unwrap().value, content="09:30")
      inspect(caps.groups[1].unwrap().value, content="09")
      inspect(caps.groups[2].unwrap().value, content="30")
    }
  }
}

///|
test "edge: unicode characters" {
  let re = try! compile("世界")
  assert_true(re.is_match("你好世界"))
  assert_false(re.is_match("hello world"))
}

///|
test "edge: lazy star vs greedy star" {
  let greedy = try! compile("<.*>")
  let ng = try! compile("<.*?>")
  match (greedy.find("<a> and <b>"), ng.find("<a> and <b>")) {
    (Some(g), Some(l)) => {
      inspect(g.value, content="<a> and <b>")
      inspect(l.value, content="<a>")
    }
    _ => fail("expected matches")
  }
}

///|
test "edge: at_least quantifier" {
  let re = try! compile("a{2,}")
  assert_false(re.is_match("a"))
  assert_true(re.is_match("aa"))
  assert_true(re.is_match("aaaaaaa"))
}
