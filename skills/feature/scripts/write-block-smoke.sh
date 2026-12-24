#!/usr/bin/env bash
# Smoke test for write-block.sh: usage errors, create, append, in-place replace, header prefix,
# rejected body, emptying a block, and concurrent writers. The race window is too narrow to hit at normal speed, so
# the lock is proven on copies of the script that pause between the read and the write: intact with the lock,
# corrupted without it.
#
# Usage: write-block-smoke.sh
# Output: one PASS/FAIL line per case; exit 0 when every case passes, 1 otherwise.
set -euo pipefail

dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
script=$dir/write-block.sh
read_block=$dir/read-block.sh
tmp=$(mktemp -d) && [ -n "$tmp" ] && tmp=$(cd "$tmp" && pwd -P) || { echo "ABORT: cannot create a temp directory" >&2; exit 2; }
trap 'rm -rf "$tmp"' EXIT

fails=0
eq() { if [ "$2" = "$3" ]; then echo "PASS $1"; else echo "FAIL $1: got [$2], want [$3]"; fails=$((fails+1)); fi; }

usage() { local rc=0; bash "$script" "$@" </dev/null 2>"$tmp/err" || rc=$?; echo "$rc $(head -n1 "$tmp/err")"; }
eq "no file argument exits 1" "$(usage)" "1 Usage: write-block.sh <file> --block <header> < content"
eq "missing --block exits 1" "$(usage "$tmp/u.md")" "1 Error: --block <header> is required"
eq "empty header exits 1" "$(usage "$tmp/u.md" --block "")" "1 Error: --block requires a header argument"

f=$tmp/sub/t.md
printf 'spec v1\n' | bash "$script" "$f" --block "## Spec"
eq "missing file and directory created" "$(cat "$f")" "$(printf '## Spec\n\nspec v1')"

printf 'long v1\n### sub\nx\n' | bash "$script" "$f" --block "## Specification"
printf 'c1\n' | bash "$script" "$f" --block "## Complexity Report"
eq "absent header appended after a blank line" "$(cat "$f")" "$(printf '## Spec\n\nspec v1\n\n## Specification\n\nlong v1\n### sub\nx\n\n## Complexity Report\n\nc1')"

before=$(bash "$read_block" "$f" --block "## Specification")
printf 'spec v2\nline2\n' | bash "$script" "$f" --block "## Spec"
eq "existing block replaced in place" "$(bash "$read_block" "$f" --block "## Spec")" "$(printf '\nspec v2\nline2\n')"
eq "prefix header untouched" "$(bash "$read_block" "$f" --block "## Specification")" "$before"
eq "block order kept" "$(grep '^## ' "$f" | tr '\n' '|')" "## Spec|## Specification|## Complexity Report|"

cp "$f" "$tmp/pre"
rc=0; printf 'a\n## evil\n' | bash "$script" "$f" --block "## Spec" 2>"$tmp/err" || rc=$?
eq "body with a ## line rejected" "$rc $(cat "$tmp/err")" "1 Error: block body contains a '## ' line, which would split the block"
eq "rejected write leaves file unchanged" "$(cmp -s "$f" "$tmp/pre" && echo same)" same

w=$tmp/ws.md
printf '## Spec  \n\nold\n\n## Plan\n\np\n' > "$w"
printf 'new\n' | bash "$script" "$w" --block "## Spec" 2>"$tmp/err"
eq "header with trailing whitespace replaced in place" "$(cat "$w")" "$(printf '## Spec\n\nnew\n\n## Plan\n\np')"
eq "successful write prints nothing to stderr" "$(cat "$tmp/err")" ""

r=$tmp/race.md
printf '## QA\n\nqa\n' > "$r"
for name in "Complexity Report" "Consistency Report" "Implementation Review"; do
    ( for i in $(seq 1 20); do printf '%s\nrun %s\n' "$name" "$i" | bash "$script" "$r" --block "## $name"; done ) &
done
wait
eq "concurrent writers keep one header each" "$(grep '^## ' "$r" | sort | tr '\n' '|')" "## Complexity Report|## Consistency Report|## Implementation Review|## QA|"
eq "concurrent writers keep each final body" "$(bash "$read_block" "$r" --block "## Consistency Report")" "$(printf '\nConsistency Report\nrun 20\n')"

e=$tmp/emptied.md
printf '## Complexity Report\n\nSTATUS: ADVISORY\n\nold\n\n## QA\n\nqa\n' > "$e"
: | bash "$script" "$e" --block "## Complexity Report"
eq "an emptied block reads as empty" "$(bash "$read_block" "$e" --block "## Complexity Report")" ""
eq "an emptied block keeps its neighbours" "$(bash "$read_block" "$e" --block "## QA")" "$(printf '\nqa\n')"
eq "an emptied block reads as NOT_FOUND to the gate check" "$(bash "$dir/check-report-status.sh" "$e" --block "## Complexity Report")" "NOT_FOUND"

# paused.sh marks try.<header> before the lock and read.<header> after the read, then waits for the file go.
python3 - "$script" "$tmp/paused.sh" "$tmp/paused-nolock.sh" <<'EOF'
import sys
src, paused, nolock = sys.argv[1:]
text = open(src).read()
lock = "    fcntl.flock(f, fcntl.LOCK_EX)\n"
read = "    lines = f.read().splitlines(keepends=True)\n"
if text.count(lock) != 1 or text.count(read) != 1:
    sys.exit("ABORT: write-block.sh changed, update the paused copies")
mark = "    open(f'{path}.%s.{header[3:]}', 'w').close()\n"
wait = "    import os, time\n    while not os.path.exists(path + '.go'): time.sleep(0.02)\n"
text = text.replace(read, read + mark % "read" + wait).replace(lock, mark % "try" + lock)
open(paused, "w").write(text)
open(nolock, "w").write(text.replace(lock, ""))
EOF

# await <file>: waits up to 60s, so a loaded machine is slow here but does not fail.
await() { local i; for i in $(seq 1200); do [ -e "$1" ] && return 0; sleep 0.05; done; echo "TIMEOUT $1" >&2; return 1; }

# race <script> <file> <mark>: writer A stops after its read. Writer B then starts and reaches <mark>.B. Both finish
# after that. Prints whether B read the file while A was between its read and its write, then the headers.
race() {
    local b_read=no
    printf '## QA\n\nqa\n' > "$2"
    printf 'a\n' | bash "$1" "$2" --block "## A" &
    await "$2.read.A" || true
    printf 'b\n' | bash "$1" "$2" --block "## B" &
    await "$2.$3.B" || true
    sleep 0.3
    [ -e "$2.read.B" ] && b_read=yes
    touch "$2.go"
    wait
    echo "$b_read $(grep '^## ' "$2" | sort | tr '\n' '|')"
}
eq "with the lock, the second writer waits and both blocks stay" "$(race "$tmp/paused.sh" "$tmp/lock.md" try)" "no ## A|## B|## QA|"
lockless=$(race "$tmp/paused-nolock.sh" "$tmp/nolock.md" read)
eq "without the lock, both writers read the same file" "${lockless%% *}" yes
eq "without the lock, the file is corrupted" "$([ "${lockless#* }" != "## A|## B|## QA|" ] && echo corrupted)" corrupted

[ "$fails" -eq 0 ]
