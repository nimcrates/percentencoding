# percentencoding

> Compiler: Nimony 6.0.0 (commit `a02d1c5c4`, 2026-12-29). Usage and API: [README.md](README.md).

Port of the Rust `percent-encoding` crate (rust-url monorepo) to Nimony:
percent encoding/decoding with context-dependent character sets. The
crate's `AsciiSet` (4x32 bitmask) becomes Nim's `set[char]` — a 256-bit
set. API: `percentEncode(s, set)` / `utf8PercentEncode(s, set)` /
`percentDecode(s)` / `percentEncodeByte(b)` plus `add`/`remove`/
`complement` set algebra and the sets `Controls`, `NonAlphanumeric`,
`Fragment`, `Query`, `SpecialQuery`, `Path`, `Userinfo`, `PathSegment`,
`SpecialPathSegment` (the URL sets, ported from rust-url's parser.rs).
Tests port the crate's own lib.rs/ascii_set.rs vectors: the encode tables
(all 256 bytes), "foo bar?" → "foo%20bar%3F", the empty-set pass-through,
CONTROLS static assertions, set-algebra tests, and decode vectors
(including the crate's `%F0%9F%92%96` heart and invalid-sequence
pass-through).

Deviations from the Rust crate:
- `percent_encode` returns a Nim `string` directly instead of an iterator
  yielding `&str` chunks (and `Cow`); decode likewise returns raw bytes as
  a `string`.
- Note: both `percentEncode` and `utf8PercentEncode` encode non-ASCII
  bytes, exactly as the crate does (`should_percent_encode =
  !is_ascii || contains`).
- `decodeUtf8`/`decodeUtf8Lossy` are not ported (no UTF-8 validity
  machinery); decoding yields the raw bytes and the crate's invalid-UTF-8
  test is covered as a byte-equality check.
- The crate's const-fn set builders are ordinary value-returning funcs.
