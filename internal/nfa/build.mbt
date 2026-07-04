///|
pub fn build(node : @ast.RegexNode, num_groups : Int) -> Nfa {
  let b = NfaBuilder::new()
  let outer = @ast.RegexNode::Group(inner=node, index=0)
  let frag = b.build_node(outer)
  let accept_id = b.new_state(NfaTrans::Accept, group_idx=0)
  b.patch(frag.outs, accept_id)
  Nfa::{
    states: b.states,
    start: frag.start,
    accept: accept_id,
    num_groups,
    names: b.names,
  }
}

// ── Builder ────────────────────────────────────────────────────────────────────

///|
priv struct NfaBuilder {
  states : Array[NfaState]
  names  : Map[String, Int]
}

///|
fn NfaBuilder::new() -> NfaBuilder {
  { states: [], names: {} }
}

///|
fn NfaBuilder::new_state(
  self      : NfaBuilder,
  trans     : NfaTrans,
  group_idx~ : Int = 0,
) -> Int {
  let id = self.states.length()
  self.states.push(NfaState::{ id, trans, out1: -1, out2: -1, group_idx })
  id
}

///|
fn NfaBuilder::patch(
  self   : NfaBuilder,
  outs   : Array[(Int, Int)],
  target : Int,
) -> Unit {
  for item in outs {
    let (sid, port) = item
    let s = self.states[sid]
    if port == 0 {
      s.out1 = target
    } else {
      s.out2 = target
    }
  }
}

///|
fn NfaBuilder::single(
  self      : NfaBuilder,
  trans     : NfaTrans,
  group_idx~ : Int = 0,
) -> Fragment {
  let id = self.new_state(trans, group_idx~)
  { start: id, outs: [(id, 0)] }
}

// ── Thompson construction ──────────────────────────────────────────────────────

///|
fn NfaBuilder::build_node(
  self : NfaBuilder,
  node : @ast.RegexNode,
) -> Fragment {
  match node {
    @ast.RegexNode::Empty => self.build_empty()
    @ast.RegexNode::Literal(c) => self.single(NfaTrans::Literal(c))
    @ast.RegexNode::AnyChar => self.single(NfaTrans::AnyChar)
    @ast.RegexNode::CharClass(elems~, negated~) =>
      self.single(NfaTrans::CharClass(elems~, negated~))
    @ast.RegexNode::Anchor(kind) => self.build_anchor(kind)
    @ast.RegexNode::Concat(nodes) => self.build_concat(nodes)
    @ast.RegexNode::Alternation(left, right) =>
      self.build_alternation(left, right)
    @ast.RegexNode::Repeat(inner~, kind~, non_greedy~) =>
      self.build_repeat(inner, kind, non_greedy)
    @ast.RegexNode::Group(inner~, index~) => self.build_group(inner, index)
    @ast.RegexNode::NonCapturing(inner) => self.build_node(inner)
    @ast.RegexNode::NamedGroup(inner~, index~, name~) => {
      self.names[name] = index
      self.build_group(inner, index)
    }
  }
}

///|
fn NfaBuilder::build_empty(self : NfaBuilder) -> Fragment {
  self.single(NfaTrans::Eps)
}

///|
fn NfaBuilder::build_anchor(
  self : NfaBuilder,
  kind : @ast.AnchorKind,
) -> Fragment {
  let trans = match kind {
    @ast.AnchorKind::Start => NfaTrans::AssertStart
    @ast.AnchorKind::End => NfaTrans::AssertEnd
  }
  self.single(trans)
}

///|
fn NfaBuilder::build_concat(
  self  : NfaBuilder,
  nodes : Array[@ast.RegexNode],
) -> Fragment {
  if nodes.length() == 0 {
    return self.build_empty()
  }
  let mut frag = self.build_node(nodes[0])
  for i in 1..<nodes.length() {
    let next_frag = self.build_node(nodes[i])
    self.patch(frag.outs, next_frag.start)
    frag = { start: frag.start, outs: next_frag.outs }
  }
  frag
}

///|
fn NfaBuilder::build_alternation(
  self  : NfaBuilder,
  left  : @ast.RegexNode,
  right : @ast.RegexNode,
) -> Fragment {
  let fl = self.build_node(left)
  let fr = self.build_node(right)
  let split_id = self.new_state(NfaTrans::Split)
  self.states[split_id].out1 = fl.start
  self.states[split_id].out2 = fr.start
  let outs : Array[(Int, Int)] = []
  for item in fl.outs {
    outs.push(item)
  }
  for item in fr.outs {
    outs.push(item)
  }
  { start: split_id, outs }
}

///|
fn NfaBuilder::build_repeat(
  self       : NfaBuilder,
  inner      : @ast.RegexNode,
  kind       : @ast.RepeatKind,
  non_greedy : Bool,
) -> Fragment {
  match kind {
    @ast.RepeatKind::ZeroOrMore => self.build_star(inner, non_greedy)
    @ast.RepeatKind::OneOrMore => self.build_plus(inner, non_greedy)
    @ast.RepeatKind::ZeroOrOne => self.build_opt(inner, non_greedy)
    @ast.RepeatKind::Exactly(n) => self.build_exact(inner, n)
    @ast.RepeatKind::AtLeast(n) => self.build_at_least(inner, n, non_greedy)
    @ast.RepeatKind::Between(m, n) => self.build_between(inner, m, n, non_greedy)
  }
}

///|
fn NfaBuilder::build_star(
  self       : NfaBuilder,
  inner      : @ast.RegexNode,
  non_greedy : Bool,
) -> Fragment {
  let f = self.build_node(inner)
  let split_id = self.new_state(NfaTrans::Split)
  self.patch(f.outs, split_id)
  if non_greedy {
    self.states[split_id].out2 = f.start
    { start: split_id, outs: [(split_id, 0)] }
  } else {
    self.states[split_id].out1 = f.start
    { start: split_id, outs: [(split_id, 1)] }
  }
}

///|
fn NfaBuilder::build_plus(
  self       : NfaBuilder,
  inner      : @ast.RegexNode,
  non_greedy : Bool,
) -> Fragment {
  let f = self.build_node(inner)
  let split_id = self.new_state(NfaTrans::Split)
  self.patch(f.outs, split_id)
  if non_greedy {
    self.states[split_id].out2 = f.start
    { start: f.start, outs: [(split_id, 0)] }
  } else {
    self.states[split_id].out1 = f.start
    { start: f.start, outs: [(split_id, 1)] }
  }
}

///|
fn NfaBuilder::build_opt(
  self       : NfaBuilder,
  inner      : @ast.RegexNode,
  non_greedy : Bool,
) -> Fragment {
  let f = self.build_node(inner)
  let split_id = self.new_state(NfaTrans::Split)
  let outs : Array[(Int, Int)] = []
  if non_greedy {
    self.states[split_id].out2 = f.start
    outs.push((split_id, 0))
  } else {
    self.states[split_id].out1 = f.start
    outs.push((split_id, 1))
  }
  for item in f.outs {
    outs.push(item)
  }
  { start: split_id, outs }
}

///|
fn NfaBuilder::build_exact(
  self  : NfaBuilder,
  inner : @ast.RegexNode,
  n     : Int,
) -> Fragment {
  if n <= 0 {
    return self.build_empty()
  }
  let copies : Array[@ast.RegexNode] = []
  for _ in 0..<n {
    copies.push(inner)
  }
  self.build_concat(copies)
}

///|
fn NfaBuilder::build_at_least(
  self       : NfaBuilder,
  inner      : @ast.RegexNode,
  n          : Int,
  non_greedy : Bool,
) -> Fragment {
  if n == 0 {
    return self.build_star(inner, non_greedy)
  }
  let nodes : Array[@ast.RegexNode] = []
  for _ in 0..<n {
    nodes.push(inner)
  }
  nodes.push(
    @ast.RegexNode::Repeat(
      inner~,
      kind=@ast.RepeatKind::ZeroOrMore,
      non_greedy~,
    ),
  )
  self.build_concat(nodes)
}

///|
fn NfaBuilder::build_between(
  self       : NfaBuilder,
  inner      : @ast.RegexNode,
  m          : Int,
  n          : Int,
  non_greedy : Bool,
) -> Fragment {
  let nodes : Array[@ast.RegexNode] = []
  for _ in 0..<m {
    nodes.push(inner)
  }
  for _ in m..<n {
    nodes.push(
      @ast.RegexNode::Repeat(
        inner~,
        kind=@ast.RepeatKind::ZeroOrOne,
        non_greedy~,
      ),
    )
  }
  if nodes.length() == 0 {
    self.build_empty()
  } else {
    self.build_concat(nodes)
  }
}

///|
fn NfaBuilder::build_group(
  self  : NfaBuilder,
  inner : @ast.RegexNode,
  index : Int,
) -> Fragment {
  let save_start = self.new_state(NfaTrans::SaveStart, group_idx=index)
  let inner_frag = self.build_node(inner)
  self.states[save_start].out1 = inner_frag.start
  let save_end = self.new_state(NfaTrans::SaveEnd, group_idx=index)
  self.patch(inner_frag.outs, save_end)
  { start: save_start, outs: [(save_end, 0)] }
}
