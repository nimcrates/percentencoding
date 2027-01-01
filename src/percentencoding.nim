## Percentencoding — a port of the Rust `percent-encoding` crate (from the
## rust-url monorepo) to Nimony.
##
## Percent encoding replaces reserved characters with `%` followed by a byte
## value as two uppercase hexadecimal digits (an ASCII space becomes `%20`).
## The set of characters that should be left alone depends on the context,
## which callers configure with an `AsciiSet`.
##
## Port notes:
## - The crate's `AsciiSet` (a 4x32 bitmask) becomes Nim's `set[char]` — a
##   256-bit set, a perfect fit.
## - `percentEncode`/`utf8PercentEncode` are the same function, exactly as in
##   the crate (both operate on the string's bytes; both encode every
##   non-ASCII byte — `should_percent_encode = !is_ascii || contains`).
## - The URL-specific sets (FRAGMENT, QUERY, PATH, ...) are defined in the
##   `url` crate's parser.rs; they are ported here with their definitions so
##   the library is self-contained.

import std/assertions

type
  AsciiSet* = set[char]
    ## A set of characters or bytes in the ASCII range (crate's `AsciiSet`).

const
  EmptyAsciiSet*: AsciiSet = {}

  ## The set of 0x00 to 0x1F (C0 controls), and 0x7F (DEL). Includes the
  ## newline and tab characters, but not the space 0x20.
  Controls*: AsciiSet = {'\x00'..'\x1F', '\x7F'}

  ## Everything that is not an ASCII letter or digit.
  NonAlphanumeric*: AsciiSet = {'\x00'..'\x2F', '\x3A'..'\x40',
      '\x5B'..'\x60', '\x7B'..'\x7F'}

  ## The sets below are the WHATWG URL percent-encode sets as defined in the
  ## rust-url `url` crate (url/src/parser.rs).
  Fragment*: AsciiSet = Controls + {' ', '"', '<', '>', '`'}
  Query*: AsciiSet = Controls + {' ', '"', '#', '<', '>'}
  SpecialQuery*: AsciiSet = Query + {'\''}
  Path*: AsciiSet = Query + {'?', '^', '`', '{', '}'}
  Userinfo*: AsciiSet = Path + {'/', ':', ';', '=', '@', '[', '\\', ']', '|'}
  PathSegment*: AsciiSet = Path + {'/', '%'}
  SpecialPathSegment*: AsciiSet = PathSegment + {'\\'}

func add*(s: AsciiSet; b: uint8): AsciiSet =
  ## Return a copy of the set with `b` added. Non-ASCII bytes are always
  ## percent-encoded, so adding one leaves the set unchanged.
  if b < 128'u8:
    s + {chr(int(b))}
  else:
    s

func remove*(s: AsciiSet; b: uint8): AsciiSet =
  ## Return a copy of the set with `b` removed. Non-ASCII bytes are always
  ## percent-encoded, so removing one leaves the set unchanged.
  if b < 128'u8:
    s - {chr(int(b))}
  else:
    s

func complement*(s: AsciiSet): AsciiSet =
  ## The complement of the set within the ASCII range (crate's `Not`).
  result = {}
  for i in 0 .. 127:
    if chr(i) notin s:
      result = result + {chr(i)}

const
  ## `"0123456789ABCDEF"` as used by the crate's `%{:02X}` formatting.
  HexDigitsUpper = "0123456789ABCDEF"

func percentEncodeByte*(b: uint8): string =
  ## The percent-encoding of the given byte, unconditional (crate's
  ## `percent_encode_byte`): `%` plus two uppercase hex digits.
  result = "%"
  result.add HexDigitsUpper[int(b shr 4)]
  result.add HexDigitsUpper[int(b and 0xF'u8)]

func percentEncode*(s: string; asciiSet: AsciiSet): string =
  ## Percent-encode the given string's bytes with the given set: bytes in
  ## the set and non-ASCII bytes are encoded, everything else passes through
  ## (crate's `percent_encode`).
  result = ""
  for i in 0 ..< len(s):
    let b = cast[uint8](s[i])
    if b >= 128'u8 or chr(int(b)) in asciiSet:
      result.add percentEncodeByte(b)
    else:
      result.add chr(int(b))

func utf8PercentEncode*(s: string; asciiSet: AsciiSet): string =
  ## Percent-encode the UTF-8 encoding of the given string. Identical to
  ## `percentEncode` — as in the crate, both work on the string's bytes and
  ## both encode every non-ASCII byte.
  percentEncode(s, asciiSet)

func hexDigitVal(c: char): int =
  ## Value of a hex digit, or -1 if `c` is not a hex digit.
  if c >= '0' and c <= '9':
    result = int(c) - int('0')
  elif c >= 'a' and c <= 'f':
    result = int(c) - int('a') + 10
  elif c >= 'A' and c <= 'F':
    result = int(c) - int('A') + 10
  else:
    result = -1

func percentDecode*(s: string): string =
  ## Percent-decode the given string (crate's `percent_decode`): any `%`
  ## followed by two hexadecimal digits (either case) is decoded to the byte;
  ## every other input — including `%` sequences with invalid or truncated
  ## hex digits — passes through as raw bytes.
  result = ""
  var i = 0
  let n = len(s)
  while i < n:
    let c = s[i]
    if c == '%' and i + 2 < n:
      let h = hexDigitVal(s[i + 1])
      let l = hexDigitVal(s[i + 2])
      if h >= 0 and l >= 0:
        assert h <= 15 and l <= 15 # hex digits are < 16
        result.add chr(h * 16 + l)
        i += 3
      else:
        result.add '%'
        i += 1
    else:
      result.add c
      i += 1
