# MoonRex &mdash; 纯 MoonBit 正则表达式引擎

[![MoonBit](https://img.shields.io/badge/language-MoonBit-blueviolet)](https://www.moonbitlang.com)
[![License](https://img.shields.io/badge/license-Apache--2.0-blue)](LICENSE)
[![Tests](https://img.shields.io/badge/tests-60%20passing-brightgreen)](#)

**MoonRex** (`moonbit-regex`) 是一个完全用 MoonBit 编写的正则表达式引擎，基于经典的 **Thompson NFA 构造算法**实现。

- **线性时间匹配**：状态机模拟，无回溯，不存在指数级爆炸
- **丰富语法**：支持字符类、量词（贪婪 & 懒惰）、分组、具名捕获、断言
- **完整 API**：`compile` / `is_match` / `find` / `find_all` / `captures` / `replace` / `replace_all` / `split`
- **零依赖**：仅依赖 MoonBit 标准库

---

## 快速开始

```moonbit
let re = try! compile("(\\w+)@([\\w.]+)")
```

### 判断是否匹配

```moonbit
assert_true(re.is_match("user@example.com"))
assert_false(re.is_match("not-an-email"))
```

### 查找第一个匹配

```moonbit
match re.find("Contact: alice@moonbit.dev today") {
  None    => println("no match")
  Some(m) => println("found: \{m.value}  [\{m.start}, \{m.end_})")
}
// found: alice@moonbit.dev  [9, 26)
```

### 查找所有匹配

```moonbit
let re = try! compile("\\d+")
let nums = re.find_all("order 3 items at $42 each, total $126")
for m in nums {
  println(m.value)
}
// 3
// 42
// 126
```

### 捕获组

```moonbit
let re = try! compile("(\\d{4})-(\\d{2})-(\\d{2})")
match re.captures("Release date: 2025-07-04") {
  None => ()
  Some(caps) => {
    println(caps.groups[0].unwrap().value)  // 2025
    println(caps.groups[1].unwrap().value)  // 07
    println(caps.groups[2].unwrap().value)  // 04
  }
}
```

### 具名捕获组

```moonbit
let re = try! compile("(?P<user>\\w+)@(?P<host>[\\w.]+)")
match re.captures("hello@moonbitlang.com") {
  None => ()
  Some(caps) => {
    println(caps.named["user"].value)  // hello
    println(caps.named["host"].value)  // moonbitlang.com
  }
}
```

### 替换

```moonbit
let re = try! compile("(\\w+)@(\\w+)\\.com")
println(re.replace("user@example.com", "$2/$1"))
// example/user
```

### 全局替换

```moonbit
let re = try! compile("\\d+")
println(re.replace_all("I have 3 cats and 12 dogs", "N"))
// I have N cats and N dogs
```

### 分割

```moonbit
let re = try! compile(",\\s*")
let fields = re.split("alice, bob,   carol, dave")
for f in fields {
  println(f)
}
// alice
// bob
// carol
// dave
```

---

## 支持的语法

| 语法 | 含义 |
|---|---|
| `abc` | 字面字符 |
| `.` | 匹配除 `\n` 外的任意字符 |
| `\d` / `\D` | 数字 / 非数字 |
| `\w` / `\W` | 单词字符 / 非单词字符 |
| `\s` / `\S` | 空白字符 / 非空白字符 |
| `\n` `\t` `\r` | 转义字符 |
| `[abc]` | 字符类 |
| `[^abc]` | 否定字符类 |
| `[a-z]` | 字符范围 |
| `^` | 字符串开头断言 |
| `$` | 字符串结尾断言 |
| `a\|b` | 分支（或） |
| `a*` / `a*?` | 零或多（贪婪 / 懒惰） |
| `a+` / `a+?` | 一或多（贪婪 / 懒惰） |
| `a?` / `a??` | 零或一（贪婪 / 懒惰） |
| `a{n}` | 精确 n 次 |
| `a{m,n}` / `a{m,n}?` | m 到 n 次（贪婪 / 懒惰） |
| `a{n,}` | 至少 n 次 |
| `(abc)` | 捕获组 |
| `(?:abc)` | 非捕获组 |
| `(?P<name>abc)` | 具名捕获组 |

---

## 公开 API

```moonbit
/// 编译模式串，语法错误时抛出 RegexError::ParseError
pub fn compile(pattern : String) -> Regex raise RegexError

/// 测试 text 中是否含有匹配
pub fn Regex::is_match(self : Regex, text : String) -> Bool

/// 从 start 位置开始查找第一个匹配
pub fn Regex::find(self : Regex, text : String) -> Match?
pub fn Regex::find_at(self : Regex, text : String, start~ : Int) -> Match?

/// 返回所有不重叠匹配
pub fn Regex::find_all(self : Regex, text : String) -> Array[Match]

/// 返回第一个匹配的所有捕获组
pub fn Regex::captures(self : Regex, text : String) -> Captures?
pub fn Regex::captures_at(self : Regex, text : String, start~ : Int) -> Captures?

/// 返回所有匹配的捕获组
pub fn Regex::captures_all(self : Regex, text : String) -> Array[Captures]

/// 替换第一个匹配（支持 $0–$9 反向引用）
pub fn Regex::replace(self : Regex, text : String, replacement : String) -> String

/// 替换所有不重叠匹配
pub fn Regex::replace_all(self : Regex, text : String, replacement : String) -> String

/// 按每次匹配分割字符串
pub fn Regex::split(self : Regex, text : String) -> Array[String]
```

**替换字符串占位符**：

| 占位符 | 含义 |
|---|---|
| `$0` 或 `${0}` | 整体匹配 |
| `$1` … `$9` | 第 n 个捕获组 |
| `$$` | 字面量 `$` |

---

## 项目结构

```
Mgk789a/moonbit_regex
├── moonbit_regex.mbt      公开类型（Regex, Match, Captures, RegexError）
├── compile.mbt            compile() 入口
├── api.mbt                匹配、替换、分割方法
├── moonbit_regex_test.mbt 黑盒测试（60 个用例）
├── moonbit_regex_wbtest.mbt 白盒测试（内部 AST / NFA）
└── internal/
    ├── ast/
    │   ├── ast.mbt        RegexNode AST 类型
    │   └── parser.mbt     递归下降解析器
    └── nfa/
        ├── state.mbt      NFA 状态类型
        ├── build.mbt      Thompson NFA 构造
        └── simulate.mbt   NFA 模拟（带捕获跟踪）
```

---

## 算法说明

本引擎采用 **Thompson NFA 模拟**，即 Russ Cox 在
[*Regular Expression Matching Can Be Simple And Fast*](https://swtch.com/~rsc/regexp/regexp1.html)
中描述的算法。

关键特性：

- **线性时间**：对任意输入字符串，匹配时间为 O(n × m)，其中 n 为输入长度，m 为 NFA 状态数
- **贪婪 / 懒惰语义**：通过线程优先级编码——贪婪分支的循环线程优先级高于退出线程；懒惰分支反之
- **捕获组**：每个线程携带独立的捕获数组，`SaveStart` / `SaveEnd` 状态记录位置

---

## 开发

```bash
# 编译检查
moon check

# 运行所有测试
moon test

# 构建文档
moon doc
```

---

## 许可证

[Apache-2.0](LICENSE)