#!/usr/bin/env bash
# check-ci.sh -- TestCheckCI: the CI workflow holds the design's pins.
#
# DESIGN.md (i) THE RUNNER: the interpreter is fetched and built by
# `make dist-squirrel`, and its URL and sha256 live in the Makefile and only
# there. DESIGN.md's pins table: STANDARD.md, IMPLEMENTING.md, conformance/
# and conformance-controls/ are vendored from mas-bandwidth/serialize, at the
# commit the wire's authority row names.
#
# This reads files only. It fails, naming the file and line, when
# .github/workflows/ci.yml repeats the interpreter URL or a sha256, when it
# does not run `make dist-squirrel`, `make test` and `make test-ubsan`, or when its corpus pin
# differs from DESIGN.md's, or when a job of any workflow runs on anything but
# ubuntu-24.04. Its own controls are scratch copies of ci.yml, among them one
# with a pasted sha256, one on a self-hosted runner, one on ubuntu-latest and
# one with another corpus pin: every copy must fail too.

set -u

root=$(cd "$(dirname "$0")/../.." && pwd)
ci=${1:-"$root/.github/workflows/ci.yml"}
design="$root/DESIGN.md"
makefile="$root/Makefile"

# check_runners <file> -- every job runs on ubuntu-24.04. The repository is
# public, and self-hosted runners take no job from a public repository: a job
# that names one waits until GitHub cancels it.
check_runners() {
	local file=$1
	local rc=0
	local line
	if ! grep -qE '^[[:space:]]*runs-on:' "$file"; then
		echo "--- FAIL TestCheckCI ($file: no job declares runs-on)"
		rc=1
	fi
	while IFS= read -r line; do
		[ -n "$line" ] || continue
		echo "--- FAIL TestCheckCI (${file}:${line%%:*} runs-on must be ubuntu-24.04)"
		rc=1
	done < <(grep -nE '^[[:space:]]*runs-on:' "$file" | grep -vE '^[0-9]+:[[:space:]]*runs-on:[[:space:]]*ubuntu-24\.04[[:space:]]*$' || true)
	return "$rc"
}

# check_file <file> -- prints one --- FAIL line per broken rule, returns 1 if
# any rule broke.
check_file() {
	local file=$1
	local rc=0
	local line

	# An interpreter URL, by either its host path or its project name.
	while IFS= read -r line; do
		[ -n "$line" ] || continue
		echo "--- FAIL TestCheckCI (${file}:${line%%:*} spells the interpreter URL)"
		rc=1
	done < <(grep -nEi 'https?://[^[:space:]]*(squirrel|albertodemichelis)|albertodemichelis|SQUIRREL_URL|squirrel/archive|tar\.gz|v3\.2' "$file" || true)

	# Any sha256 literal: the interpreter pin belongs in the Makefile, not here.
	while IFS= read -r line; do
		[ -n "$line" ] || continue
		echo "--- FAIL TestCheckCI (${file}:${line%%:*} spells a sha256 (64 hex digits))"
		rc=1
	done < <(grep -nE '[0-9a-fA-F]{64}' "$file" || true)

	# setup-go must not archive the runner's shared Go caches. Inspect
	# each step separately, so another step's cache setting cannot satisfy it.
	while IFS= read -r line; do
		[ -n "$line" ] || continue
		echo "--- FAIL TestCheckCI (${file}:${line} setup-go must set cache: false)"
		rc=1
	done < <(awk '
		function indent(s, t) { t=s; sub(/[^ ].*$/, "", t); return length(t) }
		function finish() { if (setup && (cache_count != 1 || !cache_false)) print setup_line; setup=0; cache_count=0; cache_false=0; with_indent=-1 }
		/^[[:space:]]*#/ || /^[[:space:]]*$/ { next }
		{
			n=indent($0)
			if ($0 ~ /^[ ]*-[ ]+/) { finish(); step_indent=n }
			else if (setup && n <= step_indent) finish()
			if ($0 ~ /^[ ]*(-[ ]*)?uses:[ ]*actions\/setup-go@[^ ]+/) { setup=1; setup_line=NR }
			if (setup && $0 ~ /^[ ]*with:[ ]*($|#)/) with_indent=n
			else if (setup && with_indent >= 0 && n <= with_indent) with_indent=-1
			if (setup && with_indent >= 0 && n == with_indent+2 && $0 ~ /^[ ]*cache:/) {
				cache_count++
				if ($0 ~ /^[ ]*cache:[ ]*false[ ]*($|#)/) cache_false=1
			}
		}
		END { finish() }
	' "$file")

	check_runners "$file" || rc=1

	# The two commands the workflow must call, and only through make.
	if ! grep -vE '^[[:space:]]*#' "$file" | grep -qE '(^|[^[:alnum:]_-])make[[:space:]]+dist-squirrel([^[:alnum:]_-]|$)'; then
		echo "--- FAIL TestCheckCI ($file: no line runs make dist-squirrel)"
		rc=1
	fi
	if ! grep -vE '^[[:space:]]*#' "$file" | grep -qE '(^|[^[:alnum:]_-])make[[:space:]]+test([^[:alnum:]_-]|$)'; then
		echo "--- FAIL TestCheckCI ($file: no line runs make test)"
		rc=1
	fi
	# DESIGN.md (c): the UBSan leg, the witness that the library never
	# overflows (make/ubsan.mk)
	if ! grep -vE '^[[:space:]]*#' "$file" | grep -qE '(^|[^[:alnum:]_-])make[[:space:]]+test-ubsan([^[:alnum:]_-]|$)'; then
		echo "--- FAIL TestCheckCI ($file: no line runs make test-ubsan)"
		rc=1
	fi

	# DESIGN.md's pins table names the corpus commit; the workflow must name
	# the same commit.
	local design_ref ci_ref
	design_ref=$(sed -n "s/.*wire's authority.*commit \`\([0-9a-f]\{40\}\)\`.*/\1/p" "$design" | head -n 1)
	ci_ref=$(sed -n 's/^[[:space:]]*SERIALIZE_REF:[[:space:]]*\([0-9a-f]\{40\}\)\([[:space:]].*\)\{0,1\}$/\1/p' "$file" | head -n 1)
	if [ -z "$design_ref" ]; then
		echo "--- FAIL TestCheckCI ($design: no corpus pin in the wire's authority row)"
		rc=1
	elif [ -z "$ci_ref" ]; then
		echo "--- FAIL TestCheckCI ($file: no SERIALIZE_REF names the corpus commit)"
		rc=1
	elif [ "$ci_ref" != "$design_ref" ]; then
		echo "--- FAIL TestCheckCI ($file: corpus pin $ci_ref differs from DESIGN.md's $design_ref)"
		rc=1
	fi

	return "$rc"
}

if [ ! -f "$ci" ]; then
	echo "--- FAIL TestCheckCI ($ci: no such workflow file)"
	exit 1
fi

echo "RUN TestCheckCI"

# THE CONTROL. A scratch ci.yml with the interpreter pin pasted in is the
# mistake this gate exists to catch, so it must be red. Its failure is printed
# as evidence, indented so the gate's own verdict stays unambiguous.
pin=$(sed -n 's/^SQUIRREL_SHA256[[:space:]]*:=[[:space:]]*//p' "$makefile" | head -n 1)
if [ -z "$pin" ]; then
	echo "--- FAIL TestCheckCI ($makefile: no SQUIRREL_SHA256 pin)"
	exit 1
fi

scratch=$(mktemp -d "${TMPDIR:-/tmp}/checkci.XXXXXX") || exit 1
cleanup() { rm -rf "$scratch"; }
trap cleanup EXIT
cp "$ci" "$scratch/ci-pasted-sha.yml"
printf '\n# control: pasted interpreter sha256 %s\n' "$pin" >> "$scratch/ci-pasted-sha.yml"

control=$(check_file "$scratch/ci-pasted-sha.yml") || control_rc=$?
control_rc=${control_rc:-0}
if [ "$control_rc" -eq 0 ]; then
	echo "--- FAIL TestCheckCI (control: a pasted interpreter sha256 was accepted)"
	exit 1
fi
echo "control: a scratch ci.yml with a pasted sha256 fails as it must:"
printf '%s\n' "$control" | sed 's/^/  /'

# THE RUNNER AND PIN CONTROLS. A self-hosted runner, a floating image and a
# corpus pin that is not DESIGN.md's are what those rules exist to catch: every
# copy must be red.
sed 's/runs-on: ubuntu-24\.04/runs-on: [self-hosted, Linux, X64]/' "$ci" > "$scratch/ci-self-hosted.yml"
sed 's/runs-on: ubuntu-24\.04/runs-on: ubuntu-latest/' "$ci" > "$scratch/ci-floating.yml"
sed 's/\(SERIALIZE_REF:\).*/\1 0000000000000000000000000000000000000000/' "$ci" > "$scratch/ci-other-pin.yml"
for copy in self-hosted floating other-pin; do
	control_rc=0
	control=$(check_file "$scratch/ci-$copy.yml") || control_rc=$?
	if [ "$control_rc" -eq 0 ]; then
		echo "--- FAIL TestCheckCI (control: the scratch ci-$copy.yml was accepted)"
		exit 1
	fi
	echo "control: the scratch ci-$copy.yml fails as it must:"
	printf '%s\n' "$control" | sed 's/^/  /'
done

# THE UBSAN CONTROL. A workflow that dropped the UBSan leg must be red.
grep -vE 'make[[:space:]]+test-ubsan' "$ci" > "$scratch/ci-no-ubsan.yml"
control_rc=0
control=$(check_file "$scratch/ci-no-ubsan.yml") || control_rc=$?
if [ "$control_rc" -eq 0 ]; then
	echo "--- FAIL TestCheckCI (control: a scratch ci.yml without make test-ubsan was accepted)"
	exit 1
fi
echo "control: a scratch ci.yml without make test-ubsan fails as it must:"
printf '%s\n' "$control" | sed 's/^/  /'

# THE GO CACHE CONTROL. Removing the setting must fail.
sed '/^[[:space:]]*cache:[[:space:]]*false[[:space:]]*$/d' "$ci" > "$scratch/ci-go-cache.yml"
control_rc=0
control=$(check_file "$scratch/ci-go-cache.yml") || control_rc=$?
if [ "$control_rc" -eq 0 ]; then
	echo "--- FAIL TestCheckCI (control: a setup-go step without cache: false was accepted)"
	exit 1
fi
echo "control: a scratch ci.yml without cache: false fails as it must:"
printf '%s\n' "$control" | sed 's/^/  /'

rc=0
check_file "$ci" || rc=1
for wf in "$root"/.github/workflows/*.yml; do
	[ "$wf" = "$ci" ] || check_runners "$wf" || rc=1
done
[ "$rc" -eq 0 ] || exit 1

echo "--- PASS TestCheckCI"
exit 0
