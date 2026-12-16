#!/usr/bin/env bash
# Shared helpers for the prose hooks. Source this file. Do not execute it.
#
# A hook must never break a session, and Claude Code reads exit 2 as a block. The EXIT trap makes
# every hook end with exit 0 whatever fails. Each caller captures the lint result as
# `rc=0; out=$(prose_lint ...) || rc=$?`, so the lint exit 1 (a hard marker) is data, not a failure.
trap 'exit 0' EXIT

# Found from this file, never from CLAUDE_PLUGIN_ROOT, so the hooks also run outside Claude Code.
_prose_hooks_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
_prose_lint_script=$_prose_hooks_dir/../skills/plain/scripts/prose-lint.sh

source "$_prose_hooks_dir/dir-guard.sh"
source "$_prose_hooks_dir/jq-lib.sh"

prose_off() { [ "${BF_PROSE_HOOK:-}" = off ]; }

# Reads the hook input once.
prose_read_raw() { PROSE_INPUT=$(cat); }

# Input that is not JSON, or a missing jq, ends the hook with exit 0.
prose_validate_input() { printf '%s' "$PROSE_INPUT" | jq_true '.' || exit 0; }

prose_read_input() {
  prose_read_raw
  prose_validate_input
}

# prose_field <jq path>: needs PROSE_INPUT, so call prose_read_raw or prose_read_input first. When PROSE_INPUT is
# unset, the shell prints the error to stderr and exits, so the EXIT trap ends the hook with exit 0.
prose_field() {
  : "${PROSE_INPUT?prose_field called before prose_read_raw}"
  printf '%s' "$PROSE_INPUT" | jq -r "$1 // empty" 2>/dev/null || true
}

# prose_cwd: the cwd of the hook input. It has the same precondition as prose_field.
prose_cwd() {
  local c
  c=$(prose_field .cwd)
  printf '%s' "${c:-$PWD}"
}

# prose_lint <cwd> <mode> [extra args]: the text to lint arrives on stdin.
# Returns 0 or 1 with the JSON result on stdout, or 2 with no output when the lint gave no result.
# The caller needs the cwd because the project tier of the convention lookup depends on it.
prose_lint() {
  local cwd=$1 mode=$2 out rc=0
  shift 2
  out=$(bash "$_prose_lint_script" - --mode "$mode" --cwd "$cwd" --format json "$@" 2>/dev/null) || rc=$?
  case $rc in
    0|1) printf '%s\n' "$out"; return "$rc" ;;
    *) return 2 ;;
  esac
}

# prose_classify <path>: prints "<mode> [ext]" for a supported path. Fails for any other path.
prose_classify() {
  bash "$_prose_lint_script" --classify "$1" 2>/dev/null
}

prose_digest() {
  bash "$_prose_lint_script" --digest --cwd "$1" 2>/dev/null
}

# prose_context <event> <text>: hookEventName must equal the name of the event that fired.
prose_context() {
  jq -n --arg e "$1" --arg t "$2" '{hookSpecificOutput:{hookEventName:$e, additionalContext:$t}}'
}

# Record of the last reply, for the Stop and UserPromptSubmit pair. It lives in a per-user 0700 directory
# because a shared /tmp can hold a directory that another user made first, and mkdir -m does not change
# an existing one. BF_PROSE_RECORD_ROOT and BF_PROSE_UID are the test seam for the owner check. A hook
# with its own records passes its own name, so its directory is bf-<name>-<uid>.
_prose_record_uid() { printf '%s' "${BF_PROSE_UID:-$(id -u)}"; }

# _prose_record_dir [name]: the name defaults to prose.
_prose_record_dir() { printf '%s/bf-%s-%s' "${BF_PROSE_RECORD_ROOT:-${TMPDIR:-/tmp}}" "${1:-prose}" "$(_prose_record_uid)"; }

# prose_record_path <session_id> [name]: fails when nothing is left of the id after sanitizing.
prose_record_path() {
  local sid
  sid=$(printf '%s' "$1" | tr -cd 'A-Za-z0-9_-')
  [ -n "$sid" ] || return 1
  printf '%s/%s' "$(_prose_record_dir "${2:-prose}")" "$sid"
}

# The directory must belong to the user and give no access to group or other, because mkdir -m leaves an
# existing directory as it is.
_prose_record_dir_owned() { dir_guard_check "$1" "$(_prose_record_uid)" private; }

# prose_record_dir_ensure <dir>: creates the directory when it is missing. Fails unless the result passes
# the owner and mode check.
prose_record_dir_ensure() {
  local dir=$1
  [ ! -L "$dir" ] || return 1
  mkdir -p -m 700 "$dir" 2>/dev/null || return 1
  _prose_record_dir_owned "$dir"
}

# prose_record_write <session_id> <line> [name]: overwrites the record. It never appends, because autopilot can
# stop many times before the next prompt. The name defaults to prose.
prose_record_write() {
  local path
  path=$(prose_record_path "$1" "${3:-prose}") || return 0
  prose_record_dir_ensure "$(dirname "$path")" || return 0
  [ ! -L "$path" ] || return 0
  printf '%s\n' "$2" > "$path"
}

# prose_record_read <session_id> [name]: prints the record and keeps it. It makes the same owner and mode
# check as prose_record_take, so a record in a directory that another user made is not read.
prose_record_read() {
  local path
  path=$(prose_record_path "$1" "${2:-prose}") || return 0
  _prose_record_dir_owned "$(dirname "$path")" || return 0
  [ -f "$path" ] && [ ! -L "$path" ] || return 0
  cat "$path"
}

# prose_record_take <session_id>: prints the record, then deletes it.
prose_record_take() {
  local path line
  path=$(prose_record_path "$1") || return 0
  _prose_record_dir_owned "$(dirname "$path")" || return 0
  [ -f "$path" ] && [ ! -L "$path" ] || return 0
  line=$(cat "$path")
  rm -f "$path"
  printf '%s' "$line"
}

prose_record_clear() {
  local path
  path=$(prose_record_path "$1") || return 0
  _prose_record_dir_owned "$(dirname "$path")" || return 0
  rm -f "$path"
}

# prose_commit_values <command>: prints the plain quoted values of the commit and PR text flags in a shell
# command, separated by a blank line. The tokenizer reads quotes and escapes and never evaluates the text.
# A value made only of quoted parts and backslash escapes, such as 'don'\''t', is printed. A value is skipped
# when it has a bare part, is glued to a short flag (such as -m"x"), comes from -F or --body-file, or holds a
# heredoc, a command substitution or a backtick. A value in the form --flag="value" is printed.
# The context (ctx) is commit, pr or fin (finalize-git.sh). Each context has one row in takes.
# commit and pr also have one in skips.
# A first pass removes the text that bash does not read as words: a backslash before a newline outside
# single quotes, and the body of each heredoc.
prose_commit_values() {
  printf '%s\n' "$1" | awk '
function ok(v) { return v != "" && !index(v, "<<") && !index(v, "$(") && !index(v, "`") }
function add(v) { if (ok(v)) out = out (out == "" ? "" : "\n\n") v }
function takes(context, word) {
  if (context == "commit") return word == "-m" || word == "--message" || word ~ /^-[A-Za-z]+m$/
  if (context == "pr") return word == "--body" || word == "-b" || word == "--title" || word == "-t"
  if (context == "fin") return word == "--commit-msg" || word == "--pr-title" || word == "--pr-body"
  return 0
}
function skips(context, word) {
  if (context == "commit") return word == "-F" || word == "--file"
  if (context == "pr") return word == "--body-file" || word == "-F"
  return 0
}
function reset() { ctx = ""; want = ""; p1 = ""; p2 = ""; g = 0 }
function push(v) { p2 = p1; p1 = v }
function flag_action() { return takes(ctx, text) ? "take" : skips(ctx, text) ? "skip" : "" }
function git_word() {
  if (text == "-C" || text == "-c") { want = "skip"; return 1 }
  if (text == "commit") { ctx = "commit"; g = 0; return 1 }
  if (text !~ /^-/) { g = 0; return 1 }
  return 0
}
function bare_token() {
  if (text == "git") g = 1
  else if (g && ctx == "" && git_word()) { }
  else if (text == "create" && p1 == "pr" && p2 == "gh") ctx = "pr"
  else want = flag_action()
  push(text)
}
function quoted_token(   flag) {
  if (nseg == 1 && !tail && pre ~ /^--[A-Za-z-]+=$/) {
    flag = substr(pre, 1, length(pre) - 1)
    if (takes(ctx, flag)) add(substr(text, length(pre) + 1))
  }
  push("")
}
function endtok() {
  if (!intok) return
  intok = 0
  if (want == "take") { want = ""; if (nseg >= 1 && !bare) add(text); push(""); return }
  if (want == "skip") { want = ""; push(""); return }
  if (text ~ /(^|\/)finalize-git\.sh$/) { ctx = "fin"; push(text); return }
  if (nseg == 0) bare_token(); else quoted_token()
}
function quoted_char(c,   d) {
  if (c == q) { q = ""; return }
  if (q == dq && c == bs) {
    d = substr(cmd, i + 1, 1)
    if (d == dq || d == bs || d == "$" || d == "`") { text = text d; i++; return }
  }
  text = text c
}
function cut_heredoc(s, i, delim, strip,   pos, e, line, t, nx) {
  pos = i
  while (pos <= length(s)) {
    e = index(substr(s, pos), "\n")
    if (e == 0) { line = substr(s, pos); nx = length(s) + 1 } else { line = substr(s, pos, e - 1); nx = pos + e }
    t = line
    if (strip) sub(/^\t+/, "", t)
    if (t == delim) return nx
    pos = nx
  }
  return 0
}
function heredoc_delim(s, j,   d, k, w) {
  while (substr(s, j, 1) == " " || substr(s, j, 1) == "\t") j++
  d = substr(s, j, 1)
  if (d == sq || d == dq) {
    k = index(substr(s, j + 1), d)
    return k > 0 ? substr(s, j + 1, k - 1) : ""
  }
  w = substr(s, j)
  return match(w, /^[A-Za-z0-9_]+/) ? substr(w, 1, RLENGTH) : ""
}
function prep(s,   n, i, c, d, r, q, delim, strip, nx, subst) {
  n = length(s); r = ""; q = ""; delim = ""; strip = 0; subst = 0
  for (i = 1; i <= n; i++) {
    c = substr(s, i, 1)
    if (c == "\n" && delim != "") {
      nx = cut_heredoc(s, i + 1, delim, strip)
      delim = ""
      if (nx) { r = r c; i = nx - 1; continue }
    }
    if (q == sq) { if (c == sq) q = ""; r = r c; continue }
    if (c == bs) { d = substr(s, i + 1, 1); i++; if (d != "\n") r = r c d; continue }
    if (c == dq) { q = (q == dq) ? "" : dq; subst = 0; r = r c; continue }
    # Inside double quotes, << starts a heredoc only within a $( substitution.
    if (q == dq && c == "$" && substr(s, i + 1, 1) == "(") subst = 1
    if (q == "" && c == sq) { q = sq; r = r c; continue }
    if (q == "" && c == "#" && (i == 1 || substr(s, i - 1, 1) ~ /[ \t\n;&|(]/)) {
      while (i <= n && substr(s, i, 1) != "\n") { r = r substr(s, i, 1); i++ }
      i--
      continue
    }
    if ((q == "" || subst) && c == "<" && delim == "" && substr(s, i + 1, 1) == "<" && substr(s, i - 1, 1) != "<" && substr(s, i + 2, 1) != "<") {
      strip = substr(s, i + 2, 1) == "-"
      delim = heredoc_delim(s, i + 2 + strip)
    }
    r = r c
  }
  return r
}
BEGIN { sq = sprintf("%c", 39); dq = "\""; bs = "\\"; q = "" }
{ cmd = cmd (NR > 1 ? "\n" : "") $0 }
END {
  cmd = prep(cmd)
  n = length(cmd)
  for (i = 1; i <= n; i++) {
    c = substr(cmd, i, 1)
    if (q != "") { quoted_char(c); continue }
    if (c == sq || c == dq) {
      if (!intok) { intok = 1; text = ""; nseg = 0; tail = 0; pre = ""; bare = 0 }
      nseg++
      if (nseg == 1) pre = text
      q = c
      continue
    }
    if (c == " " || c == "\t") { endtok(); continue }
    if (c == "\n" || c == ";" || c == "&" || c == "|" || c == "(" || c == ")") { endtok(); reset(); continue }
    if (c == "#" && !intok) { while (i < n && substr(cmd, i + 1, 1) != "\n") i++; continue }
    if (!intok) { intok = 1; text = ""; nseg = 0; tail = 0; pre = ""; bare = 0 }
    if (c == bs) { c = substr(cmd, i + 1, 1); i++ } else bare = 1
    text = text c
    if (nseg >= 1) tail = 1
  }
  endtok()
  if (q == "") print out
}'
}
