; The serialize.nut roadmap: planned work, as data, never evaluated.
; Same shape as serialize.js's docs/roadmap.sexp. Created at the 2.1.0 wrap-up to keep the
; deferred 2.1 work on main in one place; the audit findings and most of the uniform rules landed after it, the same day, and
; the last two items (u6-u9-one-write-misuse-mechanism, u15-extras-ruling) landed in 2.1.1.
(roadmap "v2.2"
 :title "serialize.nut roadmap"
 :text "Planned work for serialize.nut. 2.1.0 shipped the `rejected` reason (IMPLEMENTING.md U2), the v2.1.0 corpus, the 2026-10-27 audit findings (the 64-bit lanes, the UBSan CI leg, the int128 degenerate copy) and U1, U3 to U5, U7, U8 and U10 to U16. 2.1.1 shipped the serialize v2.1.1 rulings: U9's one write-misuse mechanism (the trap; TestU9WriteMisuseTraps), U6's measure that makes every write check and latches nothing (TestU6MeasureTraps), copyString's back-off to a whole character (TestU15CopyStringBackOff) and U15's export ruling (TestU15Exports; DESIGN.md (a)). 2.1.3 vendors serialize v2.1.4 (no wire change) and changes what a caller can meet: a read holder must be a table that already has a `value` slot, in every arm (`{}` refuses `value_out_of_range`); integer and fixed-point write and measure arms trap on a holder that is not a table with an integer value (a two-lane integer array for the 128-bit forms); a write after a flush that stored a partial word traps; `bitsRequired`, `signedToUnsigned` and `unsignedToSigned` trap outside their 32-bit domains; packer byte calls trap on a negative offset or count; the module exports `serialize.version`. 2.2.0 carries format 2.1 (serialize v2.3.0): int_relative's bounded tiers hold exactly 4, 16, 256, 4096 and 65536 values, one bit less each, so it does not interoperate with format 2.0 through int_relative. 2.2.1 loads as dofile(\"serialize.nut\") from the working directory again, which 2.2.0 refused. No uniform-rule work is open."

 :groups
 (
  (group "uniform-rules" :title "IMPLEMENTING.md U1 to U16"
   :text "Each rule the port breaks gets a unit test that is red first, then the fix (IMPLEMENTING.md, Uniform behaviour). Rules already kept get a note.")
 )

 :items
 (
 ))
