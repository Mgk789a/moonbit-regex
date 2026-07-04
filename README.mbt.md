# moonbit-regex

A pure MoonBit regular-expression engine based on **Thompson NFA construction**.
Supports a rich subset of standard regex syntax with a clean, composable API.

## Features

- **Core syntax** — literals, `.`, `|`, `*`, `+`, `?`, `{m,n}`, `^`, `$`
- **Character classes** — `[a-z]`, `[^abc]`, `\d`, `\w`, `\s` (and negations)
- **Capturing groups** — numbered `(...)` and named `(?P<name>...)`
- **Non-capturing groups** — `(?:...)`
- **Lazy quantifiers** — `*?`, `+?`, `??`
- **Replacement** — `replace` / `replace_all` with `$1`, `${n}` back-references
- **Splitting** — `split` on any pattern

## Quick Start

```moonbit
let re = compile("(\\w+)@([\\w.]+)")
```

### Test membership

```moonbit
assert_true(re.is_match("user@example.com"))
assert_false(re.is_match("not-an-email"))
```

### Find the first match

```moonbit
match re.find("Contact: alice@moonbit.dev today") {
  None    => println("no match")
  Some(m) => println("found: \{m.value} at [\{m.start}, \{m.end_})")
}
// found: alice@moonbit.dev at [9, 26)
```

### Find all matches

```moonbit
let re = compile("\\d+")
let nums = re.find_all("order 3 items at $42 each, total $126")
for m in nums {
  println(m.value)
}
// 3
// 42
// 126
```

### Capture groups

```moonbit
let re = compile("(\\d{4})-(\\d{2})-(\\d{2})")
match re.captures("Release date: 2025-07-04") {
  None => println("no match")
  Some(caps) => {
    println("year:  \{caps.groups[0].unwrap().value}")
    println("month: \{caps.groups[1].unwrap().value}")
    println("day:   \{caps.groups[2].unwrap().value}")
  }
}
// year:  2025
// month: 07
// day:   04
```

### Named capture groups

```moonbit
let re = compile("(?P<user>\\w+)@(?P<host>[\\w.]+)")
match re.captures("hello@moonbitlang.com") {
  None => ()
  Some(caps) => {
    println(caps.named["user"].value)  // hello
    println(caps.named["host"].value)  // moonbitlang.com
  }
}
```

### Replace

```moonbit
let re = compile("(\\w+)@(\\w+)\\.com")
// Swap user and domain
let result = re.replace("user@example.com", "$2/$1")
println(result)  // example/user
```

### Replace all

```moonbit
let re = compile("\\b\\d+\\b")
println(re.replace_all("I have 3 cats and 12 dogs", "N"))
// I have N cats and N dogs
```

### Split

```moonbit
let re = compile(",\\s*")
let fields = re.split("alice, bob,   carol, dave")
for f in fields {
  println(f)
}
// alice
// bob
// carol
// dave
```

## Supported Syntax Reference

| Syntax | Description |
|---|---|
| `abc` | Literal characters |
| `.` | Any character except `\n` |
| `\d` | Digit `[0-9]` |
| `\D` | Non-digit `[^0-9]` |
| `\w` | Word character `[a-zA-Z0-9_]` |
| `\W` | Non-word character |
| `\s` | Whitespace `[ \t\n\r\f\v]` |
| `\S` | Non-whitespace |
| `\n \t \r` | Escape sequences |
| `[abc]` | Character class |
| `[^abc]` | Negated character class |
| `[a-z]` | Character range |
| `^` | Start-of-string anchor |
| `$` | End-of-string anchor |
| `a\|b` | Alternation |
| `a*` | Zero or more (greedy) |
| `a+` | One or more (greedy) |
| `a?` | Zero or one (greedy) |
| `a*?` | Zero or more (lazy) |
| `a+?` | One or more (lazy) |
| `a??` | Zero or one (lazy) |
| `a{n}` | Exactly n |
| `a{m,n}` | Between m and n |
| `a{n,}` | At least n |
| `(abc)` | Capturing group |
| `(?:abc)` | Non-capturing group |
| `(?P<name>abc)` | Named capturing group |

## API Reference

```moonbit
/// Compile a pattern. Raises RegexError on syntax errors.
pub fn compile(pattern : String) -> Regex raise RegexError

/// Test whether the pattern matches anywhere in text.
pub fn Regex::is_match(self : Regex, text : String) -> Bool

/// Find the first match.
pub fn Regex::find(self : Regex, text : String) -> Match?

/// Find the first match starting at a given character offset.
pub fn Regex::find_at(self : Regex, text : String, start~ : Int) -> Match?

/// Find all non-overlapping matches.
pub fn Regex::find_all(self : Regex, text : String) -> Array[Match]

/// Return captures for the first match.
pub fn Regex::captures(self : Regex, text : String) -> Captures?

/// Return all captures for all matches.
pub fn Regex::captures_all(self : Regex, text : String) -> Array[Captures]

/// Replace the first match. Supports $0–$9 back-references in replacement.
pub fn Regex::replace(self : Regex, text : String, replacement : String) -> String

/// Replace all non-overlapping matches.
pub fn Regex::replace_all(self : Regex, text : String, replacement : String) -> String

/// Split text by every match of the pattern.
pub fn Regex::split(self : Regex, text : String) -> Array[String]
```

## Architecture

```
username/moonbit_regex
├── moonbit_regex.mbt   ← Public types (Regex, Match, Captures, RegexError)
├── compile.mbt         ← compile() entry point
├── api.mbt             ← Matching / replacement methods
└── internal/
    ├── ast/
    │   ├── ast.mbt     ← RegexNode AST types
    │   └── parser.mbt  ← Recursive-descent parser
    └── nfa/
        ├── state.mbt   ← NfaState, Fragment, Nfa types
        ├── build.mbt   ← Thompson NFA construction
        └── simulate.mbt ← NFA simulation with capture tracking
```

The engine uses **Thompson NFA simulation** — the same algorithm described by
Russ Cox in [Regular Expression Matching Can Be Simple And Fast](https://swtch.com/~rsc/regexp/regexp1.html).
This guarantees **linear time** matching in the length of the input: there is no
exponential backtracking.

## License

Apache-2.0