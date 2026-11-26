# Rust for a PL/SQL developer (cheat sheet)

## 1. Data types

| Rust | PL/SQL / Oracle | Notes |
|---|---|---|
| `i32` | `PLS_INTEGER` | Same range (±2.1 billion) |
| `i64` | `NUMBER(19)` | Big whole numbers |
| `i8`, `i16` | `NUMBER(3)`, `NUMBER(5)` | Smaller integers |
| `u8`, `u16`, `u32`, `u64` | `NATURAL` / `NUMBER` + `CHECK (x >= 0)` | **u** = unsigned, never negative. `year: u16` |
| `f64` | `BINARY_DOUBLE` | Floating point. Fine for feet and pounds |
| `f32` | `BINARY_FLOAT` | Rarely used |
| `rust_decimal::Decimal` (crate) | `NUMBER(p,s)` | Exact decimal. Use it for **money** |
| `bool` | `BOOLEAN` | `true` / `false` only, **never NULL** |
| `char` | `CHAR(1)` | One Unicode character |
| `String` | `VARCHAR2` / `CLOB` | Text you own; can grow; no length limit |
| `&str` | `VARCHAR2` **IN** parameter | Read-only view of someone else's text |
| `Vec<u8>` | `RAW` / `BLOB` | Bytes (our saved pages) |
| `serde_json::Value` | `JSON` (21c+) | Any JSON document |
| `time::Date` (crate) | `DATE` (date part) | |
| `time::OffsetDateTime` (crate) | `TIMESTAMP WITH TIME ZONE` | |
| `std::time::Duration` | `INTERVAL DAY TO SECOND` | |
| `uuid::Uuid` (crate) | `RAW(16)` | |
| `()` (unit) | a **procedure** (returns nothing) | `fn save() -> ()` |

### Composite types

| Rust | PL/SQL | Notes |
|---|---|---|
| `struct Listing { … }` | `TYPE … IS RECORD` / `%ROWTYPE` | Named fields, mixed types |
| `Option<T>` | nullable column | `Some(36.25)` or `None` (= NULL) |
| plain `T` (no Option) | `NOT NULL` | The compiler enforces it |
| `Vec<T>` | nested table / collection | Grows; index from **0** (PL/SQL from 1) |
| `[T; 5]` | `VARRAY(5)` | Fixed size |
| `HashMap<String, T>` | associative array `INDEX BY VARCHAR2` | Key → value |
| `(String, f64)` (tuple) | anonymous record | Fields by position: `t.0`, `t.1` |
| `enum Kind { Sail, Motorsailer }` | `CHECK (kind IN ('sail','motorsailer'))` | Rust enums can also carry data; PL/SQL has no match |
| `Result<T, E>` | function that returns T **or raises** | `Ok(value)` / `Err(error)` |

## 2. Comparison operators

| PL/SQL | Rust | Gotcha |
|---|---|---|
| `a = b` | `a == b` | **In Rust a single `=` is assignment** |
| `a <> b`, `a != b` | `a != b` | |
| `<  >  <=  >=` | `<  >  <=  >=` | Same |
| `x IS NULL` | `x.is_none()` | |
| `x IS NOT NULL` | `x.is_some()` | |
| `NULL = NULL` → unknown | `None == None` → **true** | Rust has no three-valued logic |
| `x BETWEEN 1 AND 10` | `(1..=10).contains(&x)` | `..=` includes 10 |
| `x IN ('a','b')` | `["a", "b"].contains(&x)` | |
| `s LIKE 'abc%'` | `s.starts_with("abc")` | |
| `s LIKE '%abc'` | `s.ends_with("abc")` | |
| `s LIKE '%abc%'` | `s.contains("abc")` | |
| `REGEXP_LIKE(s, p)` | `regex::Regex::new(p)?.is_match(s)` | `regex` crate |
| `NVL(x, d)` | `x.unwrap_or(d)` | |
| `COALESCE(a, b)` | `a.or(b)` | |

## 3. Boolean and other operators

| PL/SQL | Rust | Gotcha |
|---|---|---|
| `AND` | `&&` | Both short-circuit |
| `OR` | `\|\|` | **In PL/SQL `\|\|` is concatenation!** |
| `NOT` | `!` | `!x.is_empty()` |
| `BITAND(a, b)` | `a & b` | Integers only |
| `:=` | `=` | `let x = 5;` (`let mut x` if it will change) |
| `'a' \|\| 'b'` | `format!("{a}{b}")` | Or `s + "b"` on a `String` |
| `MOD(a, b)` | `a % b` | |

## 4. Control flow

| PL/SQL | Rust | Gotcha |
|---|---|---|
| `IF … ELSIF … ELSE … END IF;` | `if … { } else if … { } else { }` | No parentheses needed |
| `CASE x WHEN … THEN …` | `match x { … => … }` | The compiler checks every case is covered |
| `LOOP … EXIT WHEN …; END LOOP;` | `loop { if … { break; } }` | |
| `WHILE c LOOP` | `while c { }` | |
| `FOR i IN 1..10 LOOP` | `for i in 1..=10 { }` | **`1..10` stops at 9** |
| `FOR r IN (SELECT …) LOOP` | `for r in rows { }` | |
| `CONTINUE` / `EXIT` | `continue` / `break` | |
| `RAISE_APPLICATION_ERROR` | `return Err(…)` / `anyhow::bail!("…")` | |
| `EXCEPTION WHEN … THEN` | `match result { Ok(v) => …, Err(e) => … }` | |
| (re-raise to the caller) | `?` after a call | `let page = fetch.get(url).await?;` |
| `DBMS_OUTPUT.PUT_LINE` | `println!("{x}")` | `eprintln!` for messages to stderr |

## 5. Semicolons and commas

### Semicolons
| Rule | Example | PL/SQL note |
|---|---|---|
| 1. `;` ends a statement | `let x = 5;` | Same as `x := 5;` |
| 2. **No `;`** after the `}` of `struct`, `fn`, `if`, `for`, `match` | `pub struct Listing { … }` | PL/SQL always wants `END;` |
| 3. A line that starts with `let` **always** ends with `;`, even after `}` | `let Some(s) = … else { return Ok(None); };` | |
| 4. The last line of a block **without `;`** is its return value | `Ok(Some(listing))` | Like `RETURN …;`. Adding `;` gives "expected `Result`, found `()`" |

### Commas
| Rule | Example | PL/SQL note |
|---|---|---|
| 5. Commas separate list items: fields, arguments, values, `match` arms | `"sail" => true,` | |
| 6. A trailing comma is optional and normal (rustfmt adds it) | `pub make: Option<String>,` before `}` | PL/SQL errors on a trailing comma |
| 7. Exception: `..Default::default()` goes last, with no comma after it | `Listing { source_url: u, ..Default::default() }` | |

### Quick test
- Starts with `struct`, `fn`, `if`, `for` or `match` and ends with `}`? **No `;`.**
- Starts with `let`? **End with `;`.**
- Last line of a function, and it's the value you return? **No `;`.**
- A list? **Commas; a trailing one is fine.**
