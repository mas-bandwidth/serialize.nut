# serialize.nut

A simple bitpacking serializer for Squirrel, wire compatible with the C++ [serialize](https://github.com/mas-bandwidth/serialize) library and [serialize.go](https://github.com/mas-bandwidth/serialize.go): the same values produce the same bytes. This port is serialize.nut v2.2.1 (`serialize.version`).

If you would rather not write serialize functions by hand, [Schema](https://github.com/mas-bandwidth/schema) generates them for Squirrel and many other languages from one definition of your data. The packet code it generates for Squirrel reads and writes through this library's streams.

The wire format is serialize's STANDARD.md, **format version 2.1** (vendored from serialize at commit `0ecb1471b012cd55120243ea31bb47b68393d73c`, library release v2.3.0): the wire carries only integers and bytes, and every value has exactly one encoding. Floats and doubles are finite only, strings are well-formed UTF-8 with no zero byte, and every refusal names its reason (`stream.error()` is one of `past_end`, `value_out_of_range`, `nonzero_padding`, `trailing_data`, `non_finite_float`, `invalid_utf8`, `embedded_nul`, `non_canonical`, `rejected`). A reader refuses a value whose bytes were well formed with `stream.reject()`, or by returning `false` from a nested object's `serialize`; both latch `rejected`, and the first reason wins. Those are a reader's reasons only: on a write or a measure stream every misuse (a value outside its range or width, a non-finite float, a bad declaration, text that is not well-formed UTF-8 or does not fit its buffer, an operation that does not fit the room left, `reject()`) traps by throwing a string that starts `serialize:`, at the call, before any bit moves, and latches nothing (IMPLEMENTING.md U9; DESIGN.md (g)); `fail()` and a nested object returning `false` there return `false` and record nothing. A packet reader reads its top-level object and then calls `serializeEnd()`, which refuses trailing bytes and set padding:

```squirrel
local serialize = dofile(dir + "/src/serialize.nut", true);
local rs = serialize.ReadStream(packet);
if (!rs.serializeObject(message) || !rs.serializeEnd()) print("refused: " + rs.error() + "\n");
```

Format 2.1 changed `serializeIntRelative` only: its five bounded tiers hold exactly 4, 16, 256, 4096 and 65536 values, one bit less each. v2.2.0 does not interoperate with format 2.0 (this port's v2.1.x and earlier) through it, so both ends of a protocol that uses it upgrade together. Every other operation keeps its bytes.

The pinned interpreter is Squirrel 3.2 built sq64 with SQUSEDOUBLE: `make dist-squirrel` builds it and `make test` runs the tests, the conformance corpus and its negative controls; `make fuzz` runs the differential against serialize.go v2.2.0 and `make fuzz-negative-control` proves it goes red; the nightly-fuzz workflow runs the same differential for an hour from a random, logged seed (`make fuzz FUZZ_ARGS='-seed 0x...'` replays a round). DESIGN.md is the design.

BSD 3-Clause license.
