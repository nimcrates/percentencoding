## Tests for percentencoding: the crate's own lib.rs and ascii_set.rs tests
## (encode vectors, byte table, set algebra) plus decode semantics.
import std/[syncio, assertions]
import percentencoding

proc hexDigitValLocal(c: char): int =
  ## Independent hex parser for cross-checking the encode table.
  if c >= '0' and c <= '9':
    result = int(c) - int('0')
  elif c >= 'a' and c <= 'f':
    result = int(c) - int('a') + 10
  elif c >= 'A' and c <= 'F':
    result = int(c) - int('A') + 10
  else:
    result = -1

proc main =
  # -- percentEncodeByte: all 256 values (crate's percent_encode_byte) -----
  block:
    for i in 0 .. 255:
      let enc = percentEncodeByte(uint8(i))
      assert len(enc) == 3
      assert enc[0] == '%'
      # independently parse the two hex digits back
      let h = hexDigitValLocal(enc[1])
      let l = hexDigitValLocal(enc[2])
      assert h >= 0 and l >= 0
      assert h * 16 + l == i
    assert percentEncodeByte(0x66'u8) == "%66"
    assert percentEncodeByte(0x6F'u8) == "%6F"
    assert percentEncodeByte(0x20'u8) == "%20"
    assert percentEncodeByte(0xFF'u8) == "%FF"
    assert percentEncodeByte(0x00'u8) == "%00"

  # -- percentEncode (crate's percent_encode_collect) ----------------------
  block:
    assert percentEncode("foo bar?", NonAlphanumeric) == "foo%20bar%3F"
    assert percentEncode("\x00\x01\x02\x03", Controls) == "%00%01%02%03"
    # empty set passes everything ASCII through (crate's EMPTY test)
    assert percentEncode("foo bar?", EmptyAsciiSet) == "foo bar?"

  # -- non-ASCII bytes are always encoded ---------------------------------
  block:
    # "e-acute" is UTF-8 0xC3 0xA9
    assert percentEncode("\xc3\xa9", EmptyAsciiSet) == "%C3%A9"
    assert utf8PercentEncode("\xc3\xa9", EmptyAsciiSet) == "%C3%A9"
    assert percentEncode("\xc3\xa9", NonAlphanumeric) == "%C3%A9"

  # -- utf8PercentEncode == percentEncode (crate's utf8_percent_encode) ------
  block:
    assert utf8PercentEncode("foo bar?", NonAlphanumeric) ==
        percentEncode("foo bar?", NonAlphanumeric)
    assert utf8PercentEncode("foo bar?", NonAlphanumeric) == "foo%20bar%3F"

  # -- set definitions ------------------------------------------------------
  block:
    # crate's CONTROLS static assertions
    assert chr(0x00) in Controls
    assert chr(0x1F) in Controls
    assert ' ' notin Controls
    assert '~' notin Controls
    assert chr(0x7F) in Controls
    # NON_ALPHANUMERIC: all non-alphanumeric ASCII, no letters/digits
    for c in "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz":
      assert c notin NonAlphanumeric
    assert ' ' in NonAlphanumeric
    assert '?' in NonAlphanumeric
    assert chr(0x00) in NonAlphanumeric
    assert chr(0x7F) in NonAlphanumeric
    # URL sets (as defined in rust-url's parser.rs)
    assert ' ' in Fragment and '"' in Fragment and '<' in Fragment and
        '>' in Fragment and '`' in Fragment
    assert '#' in Query and '#' notin Fragment
    assert '\'' in SpecialQuery and '\'' notin Query
    assert '?' in Path and '{' in Path and '}' in Path and '^' in Path
    assert '/' in Userinfo and ':' in Userinfo and '@' in Userinfo and
        '\\' in Userinfo and '|' in Userinfo
    assert '%' in PathSegment and '/' in PathSegment
    assert '\\' in SpecialPathSegment
    # alphanumerics are in no URL set
    for c in "abzABZ019":
      assert c notin Fragment and c notin Query and c notin Path and
          c notin Userinfo and c notin PathSegment

  # -- set algebra (crate's ascii_set tests) -------------------------------
  block:
    # add_op
    let left = add(EmptyAsciiSet, uint8(ord('A')))
    let right = add(EmptyAsciiSet, uint8(ord('B')))
    let expected = add(add(EmptyAsciiSet, uint8(ord('A'))), uint8(ord('B')))
    assert left + right == expected
    # not_op / complement
    let set = add(add(EmptyAsciiSet, uint8(ord('A'))), uint8(ord('B')))
    let notSet = complement(set)
    assert 'A' notin notSet
    assert 'B' notin notSet
    assert 'C' in notSet
    # add/remove are no-ops for non-ASCII bytes
    for i in 128 .. 255:
      assert add(EmptyAsciiSet, uint8(i)) == EmptyAsciiSet
      assert remove(Controls, uint8(i)) == Controls
    # add/remove still change the set for ASCII bytes
    for i in 0 .. 127:
      assert chr(i) in add(EmptyAsciiSet, uint8(i))
      assert chr(i) notin remove(complement(EmptyAsciiSet), uint8(i))
    # union
    let a = add(EmptyAsciiSet, uint8(ord('A')))
    let b = add(EmptyAsciiSet, uint8(ord('B')))
    assert a + b == add(add(EmptyAsciiSet, uint8(ord('A'))), uint8(ord('B')))

  # -- percentDecode (crate's percent_decode / percent_decode_str) ---------
  block:
    assert percentDecode("foo%20bar%3f") == "foo bar?"
    assert percentDecode("foo%20bar%3F") == "foo bar?"
    # no percent sequences: unchanged
    assert percentDecode("foo bar?") == "foo bar?"
    assert percentDecode("") == ""
    # the crate's 💖 vector: decoding yields its UTF-8 bytes
    assert percentDecode("%F0%9F%92%96") == "\xf0\x9f\x92\x96"
    # invalid % sequences pass through raw
    assert percentDecode("%G1") == "%G1"
    assert percentDecode("%zz") == "%zz"
    assert percentDecode("100%") == "100%"
    assert percentDecode("100% ") == "100% "
    assert percentDecode("%A") == "%A"
    assert percentDecode("%") == "%"
    # '%' followed by hex digits decodes everywhere
    assert percentDecode("a%2fb") == "a/b"
    assert percentDecode("%2f") == "/"
    assert percentDecode("%2F") == "/"

  # -- roundtrips ------------------------------------------------------------
  block:
    assert percentDecode(percentEncode("foo bar?", NonAlphanumeric)) ==
        "foo bar?"
    for s in ["", "a", "hello world", "foo bar?", "100%",
        "\x00\x01\x02\x03", "a/b?c#d"]:
      assert percentDecode(percentEncode(s, NonAlphanumeric)) == s
      assert percentDecode(percentEncode(s, Controls)) == s
      assert percentDecode(percentEncode(s, EmptyAsciiSet)) == s

  echo "percentencoding: all tests passed"

main()
