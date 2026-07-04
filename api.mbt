// api.mbt — public matching, searching, and replacement methods on Regex.

// ── Internal helpers ───────────────────────────────────────────────────────────

///|
/// Extract a `Match` from a flat captures array for a given group index.
/// Returns `None` when the group did not participate in the match.
fn match_of(
  caps  : Array[Int],
  group : Int,
  chars : Array[Char],
) -> Match? {
  let s = caps[group * 2]
  let e = caps[group * 2 + 1]
  if s < 0 || e < 0 {
    return None
  }
  let sb = StringBuilder::new()
  for i in s..<e {
    sb.write_char(chars[i])
  }
  Some(Match::{ start: s, end_: e, value: sb.to_string() })
}

///|
/// Build a `Captures` struct from a raw captures array.
fn make_captures(
  caps       : Array[Int],
  chars      : Array[Char],
  num_groups : Int,
  names      : Map[String, Int],
) -> Captures {
  let full = match_of(caps, 0, chars).unwrap_or(
    Match::{ start: 0, end_: 0, value: "" },
  )
  let groups : Array[Match?] = []
  for g in 1..=(num_groups) {
    groups.push(match_of(caps, g, chars))
  }
  let named : Map[String, Match] = {}
  for name, idx in names {
    match match_of(caps, idx, chars) {
      Some(m) => named[name] = m
      None    => ()
    }
  }
  Captures::{ full, groups, named }
}

// ── Core query methods ─────────────────────────────────────────────────────────

///|
/// Return `true` if the pattern matches anywhere in `text`.
///
/// ```
/// let re = compile("[A-Z][a-z]+")
/// assert_true(re.is_match("Hello, World"))
/// assert_false(re.is_match("hello world"))
/// ```
pub fn Regex::is_match(self : Regex, text : String) -> Bool {
  let chars = @nfa.chars_of(text)
  @nfa.search(self.nfa, chars, 0) is Some(_)
}

///|
/// Return `true` if the pattern matches `text` anchored at position `start`.
///
/// ```
/// let re = compile("\\d+")
/// assert_true(re.is_match_at("abc123", start=3))
/// assert_false(re.is_match_at("abc123", start=0))
/// ```
pub fn Regex::is_match_at(
  self  : Regex,
  text  : String,
  start~ : Int = 0,
) -> Bool {
  let chars = @nfa.chars_of(text)
  @nfa.search(self.nfa, chars, start) is Some(_)
}

///|
/// Find the first match of the pattern in `text`.
///
/// Returns `None` when the pattern does not match anywhere.
///
/// ```
/// let re = compile("\\d+")
/// inspect(re.find("order 42 and 99"), content="Some(Match { start: 6, end_: 8, value: \"42\" })")
/// ```
pub fn Regex::find(self : Regex, text : String) -> Match? {
  self.find_at(text, start=0)
}

///|
/// Find the first match of the pattern in `text`, starting the search at
/// character position `start`.
pub fn Regex::find_at(
  self   : Regex,
  text   : String,
  start~ : Int = 0,
) -> Match? {
  let chars = @nfa.chars_of(text)
  match @nfa.search(self.nfa, chars, start) {
    None => None
    Some((caps, _)) => match_of(caps, 0, chars)
  }
}

///|
/// Return every non-overlapping match of the pattern in `text`, in order.
///
/// ```
/// let re = compile("\\d+")
/// let ms = re.find_all("3 cats and 12 dogs and 1 bird")
/// inspect(ms.length(), content="3")
/// inspect(ms[0].value, content="3")
/// inspect(ms[1].value, content="12")
/// inspect(ms[2].value, content="1")
/// ```
pub fn Regex::find_all(self : Regex, text : String) -> Array[Match] {
  let chars = @nfa.chars_of(text)
  let result : Array[Match] = []
  let mut pos = 0
  let text_len = chars.length()
  while pos <= text_len {
    match @nfa.search(self.nfa, chars, pos) {
      None => break
      Some((caps, match_start)) =>
        match match_of(caps, 0, chars) {
          None => break
          Some(m) => {
            result.push(m)
            // Advance past the end of this match; step by at least 1 to avoid
            // infinite loops on zero-length matches.
            pos = if m.end_ > match_start { m.end_ } else { match_start + 1 }
          }
        }
    }
  }
  result
}

///|
/// Return all capture groups for the first match of the pattern in `text`.
///
/// ```
/// let re = compile("(\\d{4})-(\\d{2})-(\\d{2})")
/// let caps = re.captures("Today is 2025-07-04").unwrap()
/// inspect(caps.full.value,        content="2025-07-04")
/// inspect(caps.groups[0].unwrap().value, content="2025")
/// inspect(caps.groups[1].unwrap().value, content="07")
/// inspect(caps.groups[2].unwrap().value, content="04")
/// ```
pub fn Regex::captures(self : Regex, text : String) -> Captures? {
  self.captures_at(text, start=0)
}

///|
/// Return all capture groups for the first match found at or after `start`.
pub fn Regex::captures_at(
  self   : Regex,
  text   : String,
  start~ : Int = 0,
) -> Captures? {
  let chars = @nfa.chars_of(text)
  match @nfa.search(self.nfa, chars, start) {
    None => None
    Some((caps, _)) =>
      Some(make_captures(caps, chars, self.num_groups, self.nfa.names))
  }
}

///|
/// Return all non-overlapping `Captures` in `text`, in order.
pub fn Regex::captures_all(self : Regex, text : String) -> Array[Captures] {
  let chars = @nfa.chars_of(text)
  let result : Array[Captures] = []
  let mut pos = 0
  let text_len = chars.length()
  while pos <= text_len {
    match @nfa.search(self.nfa, chars, pos) {
      None => break
      Some((caps, match_start)) => {
        let c = make_captures(caps, chars, self.num_groups, self.nfa.names)
        result.push(c)
        pos = if c.full.end_ > match_start {
          c.full.end_
        } else {
          match_start + 1
        }
      }
    }
  }
  result
}

// ── Replacement ────────────────────────────────────────────────────────────────

///|
/// Replace the first match of the pattern in `text` with `replacement`.
///
/// Inside `replacement`, the following placeholders are expanded:
/// - `$0` or `${0}` — the entire match
/// - `$1` … `$9` — the nth capture group
/// - `$$` — a literal `$`
///
/// ```
/// let re = compile("(\\w+)@(\\w+)\\.com")
/// inspect(
///   re.replace("mail: user@example.com", "$1 at $2"),
///   content="mail: user at example",
/// )
/// ```
pub fn Regex::replace(
  self        : Regex,
  text        : String,
  replacement : String,
) -> String {
  let chars = @nfa.chars_of(text)
  match @nfa.search(self.nfa, chars, 0) {
    None => text
    Some((caps, _)) => {
      let m = match_of(caps, 0, chars).unwrap_or(Match::{ start: 0, end_: 0, value: "" })
      let prefix  = chars_slice(chars, 0, m.start)
      let repl    = expand_replacement(replacement, caps, chars)
      let suffix  = chars_slice(chars, m.end_, chars.length())
      "\{prefix}\{repl}\{suffix}"
    }
  }
}

///|
/// Replace every non-overlapping match of the pattern in `text` with
/// `replacement`.
///
/// ```
/// let re = compile("\\d+")
/// inspect(re.replace_all("1 cat and 2 dogs", "N"), content="N cat and N dogs")
/// ```
pub fn Regex::replace_all(
  self        : Regex,
  text        : String,
  replacement : String,
) -> String {
  let chars = @nfa.chars_of(text)
  let sb    = StringBuilder::new()
  let mut pos = 0
  let text_len = chars.length()
  while pos <= text_len {
    match @nfa.search(self.nfa, chars, pos) {
      None => {
        sb.write_string(chars_slice(chars, pos, text_len))
        break
      }
      Some((caps, match_start)) => {
        let m = match_of(caps, 0, chars).unwrap_or(
          Match::{ start: match_start, end_: match_start, value: "" },
        )
        // Append text between the previous match and this one.
        sb.write_string(chars_slice(chars, pos, m.start))
        // Append the expanded replacement.
        sb.write_string(expand_replacement(replacement, caps, chars))
        pos = if m.end_ > match_start { m.end_ } else { match_start + 1 }
      }
    }
  }
  sb.to_string()
}

///|
/// Split `text` by every match of the pattern.
///
/// ```
/// let re = compile("\\s+")
/// let parts = re.split("  foo   bar  baz  ")
/// inspect(parts, content=
///   #|["", "foo", "bar", "baz", ""]
/// )
/// ```
pub fn Regex::split(self : Regex, text : String) -> Array[String] {
  let chars = @nfa.chars_of(text)
  let parts : Array[String] = []
  let mut pos = 0
  let text_len = chars.length()
  while pos <= text_len {
    match @nfa.search(self.nfa, chars, pos) {
      None => {
        parts.push(chars_slice(chars, pos, text_len))
        break
      }
      Some((caps, match_start)) => {
        let m = match_of(caps, 0, chars).unwrap_or(
          Match::{ start: match_start, end_: match_start, value: "" },
        )
        parts.push(chars_slice(chars, pos, m.start))
        pos = if m.end_ > match_start { m.end_ } else { match_start + 1 }
      }
    }
  }
  parts
}

// ── Utility ────────────────────────────────────────────────────────────────────

///|
/// Collect a slice of `chars[from..to]` into a `String`.
fn chars_slice(chars : Array[Char], from : Int, to : Int) -> String {
  let sb = StringBuilder::new()
  for i in from..<to {
    sb.write_char(chars[i])
  }
  sb.to_string()
}

///|
/// Expand replacement placeholders `$0`–`$9`, `${n}`, `$$`.
fn expand_replacement(
  template : String,
  caps     : Array[Int],
  chars    : Array[Char],
) -> String {
  let sb   = StringBuilder::new()
  let tpl  = @nfa.chars_of(template)
  let tlen = tpl.length()
  let mut i = 0
  while i < tlen {
    let c = tpl[i]
    if c == '$' && i + 1 < tlen {
      let next = tpl[i + 1]
      if next == '$' {
        sb.write_char('$')
        i += 2
      } else if next >= '0' && next <= '9' {
        let g = next.to_int() - '0'.to_int()
        match match_of(caps, g, chars) {
          Some(m) => sb.write_string(m.value)
          None    => ()
        }
        i += 2
      } else if next == '{' {
        // ${n} or ${nn}
        let mut j = i + 2
        let mut n = 0
        let mut found = false
        while j < tlen && tpl[j] >= '0' && tpl[j] <= '9' {
          n = n * 10 + (tpl[j].to_int() - '0'.to_int())
          j += 1
          found = true
        }
        if found && j < tlen && tpl[j] == '}' {
          match match_of(caps, n, chars) {
            Some(m) => sb.write_string(m.value)
            None    => ()
          }
          i = j + 1
        } else {
          sb.write_char(c)
          i += 1
        }
      } else {
        sb.write_char(c)
        i += 1
      }
    } else {
      sb.write_char(c)
      i += 1
    }
  }
  sb.to_string()
}
