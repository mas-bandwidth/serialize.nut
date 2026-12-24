// TestSmoke: the skeleton of serialize-squirrel-design (DESIGN.md (i), the
// runner; the card's TEST line). It pins, with no family file present or
// needed: the entry loads under the pinned VM; every API name DESIGN.md lists
// exists; the lazy dispatch raises its not-implemented error by name; the
// latch holds; and loading is closed. A test throws to fail.

local check = function(cond, what) {
  if (!cond) throw "TestSmoke: " + what;
};

// raises(fn, prefix): fn() throws a string starting with prefix. fn is called
// directly, never through .call or acall: sq prints a throw that crosses a
// native call to stderr even when it is caught (DESIGN.md (i)).
local raises = function(fn, prefix, what) {
  local got = null;
  try { fn(); } catch (e) { got = e; }
  check(got != null, what + ": did not raise");
  check(typeof got == "string" && got.len() >= prefix.len() && got.slice(0, prefix.len()) == prefix,
    what + ": raised " + got + ", want " + prefix);
};

local readText = function(path) {
  local f = file(path, "rb");
  local b = f.readblob(f.len());
  f.close();
  local s = "";
  foreach (c in b) s += c.tochar();
  return s;
};

local writeText = function(path, text) {
  local f = file(path, "wb");
  foreach (c in text) f.writen(c, 'b');
  f.close();
};

local exists = function(path) {
  try {
    local f = file(path, "rb");
    f.close();
    return true;
  } catch (e) {
    return false;
  }
};

// loadModule(root, name): a module loaded the way a host that vendors one file
// does (DESIGN.md (f)): vargv[0] is the exports table and vargv[1] the loader's
// require.
local loadModule = function(root, name) {
  local require;
  require = function(mod, who = null) {
    local m = {};
    loadfile(root + "/src/" + mod + ".nut", true).bindenv(::getroottable())(m, require);
    return m;
  };
  local m = {};
  loadfile(root + "/src/" + name + ".nut", true).bindenv(::getroottable())(m, require);
  return m;
};

// the names DESIGN.md (a) lists, one per line in its API block:
//   api <name>            a name of the table the entry returns
//   method <name>         a method of every stream
//   write <name>          a method of WriteStream only
local designNames = function(root) {
  local names = { api = [], method = [], write = [] };
  local text = readText(root + "/DESIGN.md");
  foreach (line in split(text, "\n")) {
    local words = split(line, " ");
    if (words.len() == 2 && words[0] in names) names[words[0]].append(words[1]);
  }
  return names;
};

function TestSmoke() {
  local root = ::SERIALIZE_ROOT;

  // THE NUMBER MODEL (DESIGN.md (c)): the pin is sq64 with SQUSEDOUBLE
  check(_intsize_ == 8 && _floatsize_ == 8, "the VM is not sq64 + SQUSEDOUBLE");

  // LOADING IS CLOSED (DESIGN.md (f)): a shadowing serialize_stream.nut in the
  // working directory and one level above src is never loaded. Each shadow
  // raises when run, which is proved first, so a load of either would raise.
  // The proof runs in a copy of src/ in this test's scratch directory, so the
  // repository root is never written.
  local scratch = root + "/build/test/smoke/TestSmoke/shadow";
  check(system("rm -rf '" + scratch + "' && mkdir -p '" + scratch + "/src' && cp '" + root + "/src/'*.nut '" + scratch + "/src/'") == 0,
    "could not make " + scratch);
  local shadows = [ "serialize_stream.nut", scratch + "/serialize_stream.nut" ];
  foreach (path in shadows) writeText(path, "throw \"SHADOW \" + \"" + path + "\";\n");
  check(!exists(root + "/serialize_stream.nut"), "the shadow test wrote serialize_stream.nut into the repository root");
  local failure = null;
  local serialize = null;
  try {
    foreach (path in shadows) {
      local shadow = loadfile(path, true);
      raises(function() { shadow(); }, "SHADOW", "the shadow at " + path);
    }
    serialize = dofile(scratch + "/src/serialize.nut", true);
  } catch (e) {
    failure = e;
  }
  foreach (path in shadows) remove(path);
  if (failure != null) throw failure;

  // THE ENTRY'S DIRECTORY (DESIGN.md (f)): a backslash separator names the
  // entry's own directory just as a slash does, and dofile("serialize.nut")
  // loads a copy of the library in the working directory (v2.2.0 refused it).
  local entry = readText(root + "/src/serialize.nut");
  local backslash = scratch + "/src\\smoke_backslash_entry.nut";
  writeText(backslash, entry);
  check(!exists(root + "/src\\smoke_backslash_entry.nut"), "the entry test wrote into the repository root");
  local backslashFn = loadfile(backslash, true);
  local viaBackslash = null;
  local backslashError = null;
  local viaBare = null;
  local bareError = null;
  try { viaBackslash = backslashFn(); } catch (e) { backslashError = e; }
  check(system("cp '" + root + "/src/'*.nut .") == 0, "could not copy src/ into the working directory");
  try { viaBare = dofile("serialize.nut", true); } catch (e) { bareError = e; }
  system("for f in '" + root + "/src/'*.nut; do rm -f \"./${f##*/}\"; done");
  remove(backslash);
  check(system("rm -rf '" + scratch + "'") == 0, "could not remove " + scratch);
  if (backslashError != null) throw backslashError;
  serialize = dofile(root + "/src/serialize.nut", true);
  check(typeof viaBackslash == "table", "a backslash entry returned " + typeof viaBackslash + ", not the API table");
  check(viaBackslash.WriteStream(blob(16)).isWriting(), "a backslash entry's WriteStream direction");
  if (bareError != null) throw bareError;
  check(typeof viaBare == "table", "a bare entry returned " + typeof viaBare + ", not the API table");
  check(viaBare.WriteStream(blob(16)).isWriting(), "a bare entry's WriteStream direction");

  check(typeof serialize == "table", "the entry returned " + typeof serialize + ", not the API table");
  // the loader's directory is internal (IMPLEMENTING.md U15, the export
  // ruling): not on the API table
  check(!("dir" in serialize), "the API table exports the loader's dir");

  // every API name DESIGN.md lists exists
  local names = designNames(root);
  check(names.api.len() > 0 && names.method.len() > 0 && names.write.len() > 0, "DESIGN.md lists no API names");
  local ws = serialize.WriteStream(blob(16));
  local rs = serialize.ReadStream(blob(0));
  local ms = serialize.MeasureStream();
  foreach (n in names.api) check(n in serialize, "the API table has no " + n);
  foreach (n in names.method) {
    foreach (s in [ws, rs, ms]) check(n in s, "a stream has no method " + n);
  }
  foreach (n in names.write) check(n in ws, "WriteStream has no method " + n);
  check(ws.isWriting() && !ws.isReading(), "WriteStream direction");
  check(!rs.isWriting() && rs.isReading(), "ReadStream direction");
  check(ms.isWriting() && !ms.isReading(), "MeasureStream direction");

  // THE LAZY DISPATCH (DESIGN.md (h)): a family whose file is absent raises
  // its not-implemented error by name, on every stream kind. The family is a
  // test-only name no card creates, so this stays green as families land.
  foreach (s in [ws, rs, ms]) {
    raises(function() { s._arm("smoke_test_only", "serializeSmokeTestOnly"); },
      "serialize: serializeSmokeTestOnly not implemented", "the absent family");
  }
  // and the loader refuses a name that is not a basename beside it
  raises(function() { ws._arm("../smoke", "serializeSmokeTestOnly"); },
    "serialize: the loader refuses serialize_../smoke", "a traversal name");

  // THE REFUSAL REASONS (STANDARD.md, Refusal reasons): exactly the closed
  // list of nine, each spelled as the standard spells it, and None
  local reasons = {
    PastEnd = "past_end", ValueOutOfRange = "value_out_of_range",
    NonzeroPadding = "nonzero_padding", TrailingData = "trailing_data",
    NonFiniteFloat = "non_finite_float", InvalidUtf8 = "invalid_utf8",
    EmbeddedNul = "embedded_nul", NonCanonical = "non_canonical",
    Rejected = "rejected",
  };
  local kinds = 0;
  foreach (k, v in serialize.SerializeError) {
    kinds++;
    if (k == "None") { check(v == null, "SerializeError.None is " + v); continue; }
    check(k in reasons && reasons[k] == v, "SerializeError." + k + " = " + v + " is not on the closed list");
  }
  check(kinds == 10, "SerializeError has " + kinds + " kinds, want the nine reasons and None");

  // THE LATCH (DESIGN.md (g)): on a ReadStream over empty data a read of one
  // bit fails and latches PastEnd (STANDARD.md Reader Obligations); a later
  // call fails, consumes nothing and leaves its holder unchanged; the first
  // error sticks
  check(rs.ok() && rs.error() == serialize.SerializeError.None, "a fresh ReadStream is not healthy");
  check(rs._room(1) == false, "a one-bit read of empty data did not fail");
  check(rs.error() == serialize.SerializeError.PastEnd, "the empty read latched " + rs.error());
  // zero-bit operations consult the latch too: an align on an aligned stream
  // and an end refuse on a failed stream, keeping the first reason (STANDARD.md,
  // Failure is terminal). Reversed witness: the format 1.1 align returned true.
  check(rs.alignBits() == 0 && rs.serializeAlign() == false, "an aligned align succeeded on a failed stream");
  check(rs.serializeEnd() == false && rs.error() == serialize.SerializeError.PastEnd, "an end on a failed stream answered " + rs.error());
  local holder = { value = 7 };
  local later = { serialize = function(stream) { holder.value = 9; return true; } };
  check(rs.serializeObject(later) == false, "a call after the latch succeeded");
  check(holder.value == 7, "a call after the latch changed its holder to " + holder.value);
  check(rs.bitsProcessed() == 0, "a call after the latch consumed bits");
  local refusing = { serialize = function(stream) { return false; } };
  check(rs.serializeObject(refusing) == false && rs.error() == serialize.SerializeError.PastEnd,
    "the first error did not stick");
  // an object that refuses its own value latches Rejected (STANDARD.md,
  // Refusal reasons; IMPLEMENTING.md U2)
  local rs2 = serialize.ReadStream(blob(0));
  check(rs2.serializeObject(refusing) == false && rs2.error() == serialize.SerializeError.Rejected,
    "a refusing object latched " + rs2.error());
  check(rs2.serializeObject(later) == false && holder.value == 7, "the object latch is not terminal");
  // reset clears the latch
  rs2.reset(blob(0));
  check(rs2.ok(), "reset did not clear the latch");

  // the write capacity and the measure bound (DESIGN.md (g)): a write past the
  // buffer traps (IMPLEMENTING.md U9, U10); a measure has no room to run out
  // of and charges 7 per align
  check(ws._room(128), "the write capacity");
  raises(function() { ws._room(129); }, "serialize: write misuse: ", "a write past the capacity");
  check(ws.error() == serialize.SerializeError.None, "the write trap latched " + ws.error());
  check(ms._room(1 << 40) && ms.alignBits() == 7, "the measure bound");
  // write misuse on a measure traps and latches nothing (U6, U9): every later
  // call charges as it would have. Reversed witness: the 2.1.0 measure latched
  // non_finite_float and refused every later call.
  local mf = serialize.MeasureStream();
  raises(function() { mf.serializeFloat({ value = casti2f(0x7FF8000000000000) }); }, "serialize: write misuse: ", "a measure of a NaN");
  local mcalls = [
    function() { return mf.serializeBits({ value = 1 }, 3); },
    function() { return mf.serializeBits64({ value = 1 }, 40); },
    function() { return mf.serializeBool({ value = true }); },
    function() { return mf.serializeUint8({ value = 1 }); },
    function() { return mf.serializeUint16({ value = 1 }); },
    function() { return mf.serializeUint32({ value = 1 }); },
    function() { return mf.serializeUint64({ value = 1 }); },
    function() { return mf.serializeAlign(); },
    function() { return mf.serializeCompressedFloat({ value = 1.0 }, 0.0, 10.0, 0.01); },
  ];
  foreach (i, call in mcalls) check(call() == true, "measure call " + i + " failed after a trapped measure");
  // end on a measure is a no-op returning true, whatever its state (U12)
  check(mf.serializeEnd() == true, "the measure's end answered false; end on a measure is a no-op returning true (U12)");
  check(mf.bitsProcessed() == 3 + 40 + 1 + 8 + 16 + 32 + 64 + 7 + 10 && mf.error() == serialize.SerializeError.None,
    "the measure charged " + mf.bitsProcessed() + " bits, reason " + mf.error());
  raises(function() { serialize.WriteStream(blob(12)); }, "serialize: bit writer buffer size must be a multiple of 8 bytes", "a 12-byte buffer");
}

// TestModuleVmGuard: every module loaded directly carries the entry's
// number-model refusal (DESIGN.md (c)), so a host that vendors one module file
// enforces the 64-bit integer and double requirement by name.
function TestModuleVmGuard() {
  local root = ::SERIALIZE_ROOT;
  local prefix = "serialize: refuses this VM: ";
  local savedInt = ::_intsize_;
  local savedFloat = ::_floatsize_;
  local badVm = [
    { intsize = 4, floatsize = 8 },
    { intsize = 8, floatsize = 4 },
  ];
  foreach (vm in badVm) {
    foreach (name in ["serialize_float", "serialize_stream"]) {
      local got = null;
      ::_intsize_ = vm.intsize;
      ::_floatsize_ = vm.floatsize;
      try { loadModule(root, name); } catch (e) { got = e; }
      ::_intsize_ = savedInt;
      ::_floatsize_ = savedFloat;
      check(got != null, name + " loaded with _intsize_ " + vm.intsize + " and _floatsize_ " + vm.floatsize);
      check(typeof got == "string" && got.len() >= prefix.len() && got.slice(0, prefix.len()) == prefix,
        name + " refused with " + got);
    }
  }
}
