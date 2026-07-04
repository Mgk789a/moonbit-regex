///|
/// One active simulation thread.
priv struct Thread {
  state    : Int
  captures : Array[Int]
}

///|
fn Thread::copy(self : Thread) -> Thread {
  let n = self.captures.length()
  let caps = Array::make(n, -1)
  for i in 0..<n {
    caps[i] = self.captures[i]
  }
  { state: self.state, captures: caps }
}

///|
fn Thread::save_start(self : Thread, g : Int, pos : Int) -> Thread {
  let t = self.copy()
  t.captures[g * 2] = pos
  t
}

///|
fn Thread::save_end(self : Thread, g : Int, pos : Int) -> Thread {
  let t = self.copy()
  t.captures[g * 2 + 1] = pos
  t
}

// ── Character-class helper ─────────────────────────────────────────────────────

///|
fn elem_matches(elem : @ast.ClassElem, c : Char) -> Bool {
  match elem {
    @ast.ClassElem::Single(ch) => c == ch
    @ast.ClassElem::Range(r) => c >= r.from && c <= r.to
    @ast.ClassElem::Shorthand(@ast.CharShorthand::Digit) =>
      c >= '0' && c <= '9'
    @ast.ClassElem::Shorthand(@ast.CharShorthand::NonDigit) =>
      !(c >= '0' && c <= '9')
    @ast.ClassElem::Shorthand(@ast.CharShorthand::Word) =>
      (c >= 'a' && c <= 'z') ||
      (c >= 'A' && c <= 'Z') ||
      (c >= '0' && c <= '9') ||
      c == '_'
    @ast.ClassElem::Shorthand(@ast.CharShorthand::NonWord) =>
      !((c >= 'a' && c <= 'z') ||
        (c >= 'A' && c <= 'Z') ||
        (c >= '0' && c <= '9') ||
        c == '_')
    @ast.ClassElem::Shorthand(@ast.CharShorthand::Space) =>
      c == ' ' || c == '\t' || c == '\n' || c == '\r' ||
      c == '\u{0c}' || c == '\u{0b}'
    @ast.ClassElem::Shorthand(@ast.CharShorthand::NonSpace) =>
      !(c == ' ' || c == '\t' || c == '\n' || c == '\r' ||
        c == '\u{0c}' || c == '\u{0b}')
  }
}

///|
fn class_matches(
  elems   : Array[@ast.ClassElem],
  negated : Bool,
  c       : Char,
) -> Bool {
  let mut matched = false
  for elem in elems {
    if elem_matches(elem, c) {
      matched = true
      break
    }
  }
  if negated { !matched } else { matched }
}

// ── ε-closure ─────────────────────────────────────────────────────────────────

///|
/// Compute the ε-closure of `seed` threads.
///
/// Returns threads in PRIORITY ORDER (first = highest priority).
/// The priority order encodes greedy vs. lazy semantics: for a greedy Split,
/// the loop branch is pushed before the exit branch, so consuming threads
/// appear before the eventual Accept thread in the result.  For a lazy Split
/// the order is reversed.
fn eps_closure(
  states   : Array[NfaState],
  seed     : Array[Thread],
  pos      : Int,
  text_len : Int,
) -> Array[Thread] {
  let result : Array[Thread] = []
  let visited = Array::make(states.length(), false)
  let work : Array[Thread] = []
  for t in seed {
    work.push(t)
  }
  for i = 0; i < work.length(); {
    let t = work[i]
    let sid = t.state
    if visited[sid] {
      continue i + 1
    }
    visited[sid] = true
    let s = states[sid]
    match s.trans {
      NfaTrans::Accept |
      NfaTrans::Literal(_) |
      NfaTrans::AnyChar |
      NfaTrans::CharClass(..) => result.push(t)
      NfaTrans::Eps => {
        if s.out1 >= 0 {
          work.push({ state: s.out1, captures: t.captures })
        }
      }
      NfaTrans::Split => {
        // out1 first → higher priority (greedy loop comes first for greedy
        // quantifiers; exit comes first for lazy quantifiers)
        if s.out1 >= 0 {
          work.push({ state: s.out1, captures: t.captures })
        }
        if s.out2 >= 0 {
          let t2 = t.copy()
          work.push({ state: s.out2, captures: t2.captures })
        }
      }
      NfaTrans::AssertStart => {
        if pos == 0 && s.out1 >= 0 {
          work.push({ state: s.out1, captures: t.captures })
        }
      }
      NfaTrans::AssertEnd => {
        if pos == text_len && s.out1 >= 0 {
          work.push({ state: s.out1, captures: t.captures })
        }
      }
      NfaTrans::SaveStart => {
        let new_t = t.save_start(s.group_idx, pos)
        if s.out1 >= 0 {
          work.push({ state: s.out1, captures: new_t.captures })
        }
      }
      NfaTrans::SaveEnd => {
        let new_t = t.save_end(s.group_idx, pos)
        if s.out1 >= 0 {
          work.push({ state: s.out1, captures: new_t.captures })
        }
      }
    }
    continue i + 1
  }
  result
}

// ── Simulation ────────────────────────────────────────────────────────────────

///|
/// Check the priority-ordered `threads` list for an Accept state and the
/// first consuming state.  Returns `(accept_caps, accept_idx, first_consuming_idx)`.
fn scan_priority(
  threads  : Array[Thread],
  states   : Array[NfaState],
  accept   : Int,
) -> (Array[Int]?, Int, Int) {
  let len = threads.length()
  let mut accept_caps : Array[Int]? = None
  let mut accept_idx = len
  let mut consuming_idx = len
  for i in 0..<len {
    let sid = threads[i].state
    if sid == accept && accept_idx == len {
      accept_idx = i
      accept_caps = Some(threads[i].captures)
    }
    if consuming_idx == len {
      match states[sid].trans {
        NfaTrans::Literal(_) | NfaTrans::AnyChar | NfaTrans::CharClass(..) =>
          consuming_idx = i
        _ => ()
      }
    }
    // Early exit once both are located
    if accept_idx < len && consuming_idx < len {
      break
    }
  }
  (accept_caps, accept_idx, consuming_idx)
}

///|
/// Attempt to find a match starting exactly at character position `start_pos`.
///
/// **Greedy vs. lazy semantics** are encoded in thread priority:
/// - Greedy Split pushes the loop branch (consuming) before the exit branch.
///   Therefore consuming threads always have higher priority than the resulting
///   Accept thread.  We record each Accept we find but keep advancing until no
///   more characters can be consumed, returning the LAST (longest) Accept.
/// - Lazy Split pushes the exit branch (Accept path) before the loop branch.
///   Therefore the Accept thread has higher priority than any consuming thread.
///   We stop immediately when such an Accept is found.
fn simulate_at(
  nfa       : Nfa,
  chars     : Array[Char],
  start_pos : Int,
) -> Array[Int]? {
  let text_len = chars.length()
  let num_caps = (nfa.num_groups + 1) * 2
  let init_caps = Array::make(num_caps, -1)
  let init_thread = { state: nfa.start, captures: init_caps }
  let mut threads = eps_closure(nfa.states, [init_thread], start_pos, text_len)
  let mut best_caps : Array[Int]? = None
  for pos = start_pos; pos <= text_len; {
    // ── Priority scan ──────────────────────────────────────────────────
    let (accept_caps, accept_idx, consuming_idx) = scan_priority(
      threads,
      nfa.states,
      nfa.accept,
    )
    match accept_caps {
      Some(caps) => {
        // Always update best match (greedy logic: last seen = longest).
        best_caps = Some(caps)
        // If Accept has HIGHER priority than the first consuming thread,
        // this is lazy semantics: return immediately.
        if accept_idx < consuming_idx {
          return Some(caps)
        }
      }
      None => ()
    }
    if pos == text_len {
      break
    }
    // ── Advance on current character ───────────────────────────────────
    let c = chars[pos]
    let next_threads : Array[Thread] = []
    let visited2 = Array::make(nfa.states.length(), false)
    for t in threads {
      let s = nfa.states[t.state]
      let consumed = match s.trans {
        NfaTrans::Literal(ch) => ch == c
        NfaTrans::AnyChar => c != '\n'
        NfaTrans::CharClass(elems~, negated~) => class_matches(elems, negated, c)
        _ => false
      }
      if consumed && s.out1 >= 0 {
        let advanced = { state: s.out1, captures: t.captures }
        let closed = eps_closure(nfa.states, [advanced], pos + 1, text_len)
        for ct in closed {
          if !visited2[ct.state] {
            visited2[ct.state] = true
            next_threads.push(ct)
          }
        }
      }
    }
    if next_threads.length() == 0 {
      break
    }
    threads = next_threads
    continue pos + 1
  }
  best_caps
}

///|
/// Convert a string to a character array.
pub fn chars_of(text : String) -> Array[Char] {
  let arr : Array[Char] = []
  for c in text {
    arr.push(c)
  }
  arr
}

///|
/// Search for the first match at or after `start_pos`.
/// Returns `(captures, match_start_pos)` on success.
pub fn search(
  nfa       : Nfa,
  chars     : Array[Char],
  start_pos : Int,
) -> (Array[Int], Int)? {
  let text_len = chars.length()
  for pos = start_pos; pos <= text_len; {
    match simulate_at(nfa, chars, pos) {
      Some(caps) => return Some((caps, pos))
      None => ()
    }
    continue pos + 1
  }
  None
}
