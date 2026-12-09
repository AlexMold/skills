#!/usr/bin/env bash
# deadline-test.sh - RED/GREEN test for the Claude port wall-clock deadline
# (change port-deadline, task 1). No model tokens: `claude` is a stub on PATH.
#
#   bash skills/plan-first/tests/deadline-test.sh
#
# Installs the porter output into a system-temp scratch dir, gives that scratch
# dir its own git repo, stubs `claude` and runs scripts/review.sh against it.
# Exit 0 = every assert passed, 1 = a failure. Runs from any git checkout that
# carries skills/plan-first/ (repo root resolved via git, not relative depth).
set -uo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
repo=$(git -C "$here" rev-parse --show-toplevel)
porter=${PORTER:-$repo/skills/plan-first/port-to-claude.sh}
[ -f "$porter" ] || { echo "FAIL: porter not found: $porter" >&2; exit 1; }

scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
skill="$scratch/skills/plan-first"
out="$scratch/cases"; mkdir -p "$out"

pass=0; fail=0
ok()  { pass=$((pass + 1)); printf 'ok    %s\n' "$*"; }
bad() { fail=$((fail + 1)); printf 'FAIL  %s\n' "$*"; }
check() { if eval "$2"; then ok "$1"; else bad "$1"; fi; }

echo "== install (porter checks run inside: bash -n + contamination)"
if bash "$porter" --dest "$skill" --commands "$scratch/commands" "$repo/skills/plan-first" >"$scratch/port.log" 2>&1; then
  ok "porter install into scratch"
else
  bad "porter install into scratch"; sed -n 1,20p "$scratch/port.log"; exit 1
fi
tail -2 "$scratch/port.log" | sed 's/^/      /'

# scratch gets its own repo so review.sh resolves its root here, not in the real repo
( cd "$scratch" && git init -q . ) || { echo "FAIL: git init in scratch" >&2; exit 1; }

# --- stub claude ------------------------------------------------------------
mkdir -p "$scratch/bin"
cat > "$scratch/bin/claude" <<'EOS'
#!/usr/bin/env bash
# stub claude: behaviour from env, arguments ignored
[ -n "${STUB_MARK:-}" ] && echo "invoked: $*" >> "$STUB_MARK"
[ -n "${STUB_PIDFILE:-}" ] && echo $$ > "$STUB_PIDFILE"
case ${STUB_MODE:-ok} in
  ok)          echo "review: stub report"; exit 0 ;;
  slow-ok)     echo "review: stub report"; sleep "${STUB_SLEEP:-3}"; exit 0 ;;
  sleep)       exec sleep "${STUB_SLEEP:-12}" ;;
  ignore-term) trap '' TERM; echo "partial report line"; sleep "${STUB_SLEEP:-12}"; exit 0 ;;
  report-sleep) echo "partial report line"; exec sleep "${STUB_SLEEP:-12}" ;;
  # trap fires between the 0.5 s sleeps, so the stub writes its report and exits 0 on TERM
  term-ok)     trap 'echo "review: report line"; exit 0' TERM; while :; do sleep 0.5; done ;;
  crash)       exit 3 ;;
  *)           echo "stub: bad STUB_MODE ${STUB_MODE}" >&2; exit 9 ;;
esac
EOS
chmod +x "$scratch/bin/claude"

report="$scratch/changes/porttest/reviews/adversarial-task-1.md"
build_report="$scratch/changes/porttest/reviews/build-stop-1.md"
# build-run.sh refuses to start without an approved change on disk
mkdir -p "$scratch/changes/porttest/reviews"
printf '# proposal\n' > "$scratch/changes/porttest/proposal.md"
printf '# tasks\n' > "$scratch/changes/porttest/tasks.md"

run() { # run <case> <env...>  -> sets rc, secs
  local case_name=$1; shift
  local t0 t1
  t0=$(date +%s)
  ( cd "$scratch" && env PATH="$scratch/bin:$PATH" "$@" \
      bash "$skill/scripts/review.sh" adversarial porttest task-1 HEAD \
      >"$out/$case_name.out" 2>"$out/$case_name.err" )
  rc=$?
  t1=$(date +%s)
  secs=$((t1 - t0))
  echo "      case $case_name: rc=$rc secs=$secs"
}

runb() { # runb <case> <env...>  -> same, through scripts/build-run.sh
  local case_name=$1; shift
  local t0 t1
  t0=$(date +%s)
  ( cd "$scratch" && env PATH="$scratch/bin:$PATH" "$@" \
      bash "$skill/scripts/build-run.sh" porttest 1 \
      >"$out/$case_name.out" 2>"$out/$case_name.err" )
  rc=$?
  t1=$(date +%s)
  secs=$((t1 - t0))
  echo "      case $case_name: rc=$rc secs=$secs"
}

dead_pid() { # dead_pid <pidfile> <label>  - the pid must be gone
  if [ ! -f "$1" ]; then bad "$2: stub never wrote its pid"; return; fi
  local p
  p=$(cat "$1")
  if kill -0 "$p" 2>/dev/null; then bad "$2: stub pid $p still alive"; kill -9 "$p" 2>/dev/null; else ok "$2: stub pid $p is dead"; fi
}

# --- 1. timeout: deadline 3 s, stub sleeps 12 s -----------------------------
echo "== timeout (PLAN_FIRST_DEADLINE=3, stub sleep 12)"
rm -f "$report"
run timeout PLAN_FIRST_DEADLINE=3 STUB_MODE=sleep STUB_SLEEP=12 STUB_PIDFILE="$out/pid"
check "timeout: exit 1"                     '[ "$rc" -eq 1 ]'
check "timeout: stderr names the deadline"  'grep -qi deadline "$out/timeout.err"'
check "timeout: stderr says notRun"         'grep -q notRun "$out/timeout.err"'
check "timeout: elapsed >= 3 s"              '[ "$secs" -ge 3 ]'
check "timeout: elapsed < 8 s"              '[ "$secs" -lt 8 ]'
check "timeout: no report file"             '[ ! -f "$report" ]'

# --- 2. kill-proof: the claude pid is dead after the runner exits -----------
echo "== kill-proof (timeout run)"
dead_pid "$out/pid" "kill-proof"

# --- 2b. KILL fallback: a stub that ignores TERM is still dead ------------
echo "== kill fallback (stub ignores TERM, deadline 2)"
rm -f "$report"
run ignoreterm PLAN_FIRST_DEADLINE=2 STUB_MODE=ignore-term STUB_SLEEP=12 STUB_PIDFILE="$out/pid-it"
check "ignore-term: exit 1"                '[ "$rc" -eq 1 ]'
check "ignore-term: elapsed < 8 s"         '[ "$secs" -lt 8 ]'
check "ignore-term: no report file"        '[ ! -f "$report" ]'
dead_pid "$out/pid-it" "ignore-term"

# --- 3. fail-closed: non-empty tmp at expiry never counts -------------------
echo "== fail-closed (stub writes a report line then sleeps)"
rm -f "$report"
run failclosed PLAN_FIRST_DEADLINE=3 STUB_MODE=report-sleep STUB_SLEEP=12
check "fail-closed: exit 1"                 '[ "$rc" -eq 1 ]'
check "fail-closed: stderr says notRun"     'grep -q notRun "$out/failclosed.err"'
check "fail-closed: no report file"         '[ ! -f "$report" ]'

# --- 3b. fail-closed reachable state: a stub that exits 0 on TERM never counts
# Without this, the report-sleep case above passes for a porter that never
# deletes the tmp: after a signal death the fail path runs anyway (rc != 0).
echo "== fail-closed reachable (stub writes a report and exits 0 on TERM, deadline 3)"
rm -f "$report"
run termok PLAN_FIRST_DEADLINE=3 STUB_MODE=term-ok
check "term-ok: exit 1"                     '[ "$rc" -eq 1 ]'
check "term-ok: stderr says notRun"         'grep -q notRun "$out/termok.err"'
check "term-ok: no report file"             '[ ! -f "$report" ]'

# --- 4. crash semantics unchanged ------------------------------------------
echo "== crash (stub exit 3)"
rm -f "$report"
run crash STUB_MODE=crash
check "crash: exit 1"                       '[ "$rc" -eq 1 ]'
check "crash: stderr says notRun"           'grep -q notRun "$out/crash.err"'
check "crash: no report file"               '[ ! -f "$report" ]'

# --- 5. happy path unchanged ----------------------------------------------
echo "== happy (stub report line, exit 0)"
rm -f "$report"
run happy STUB_MODE=ok
check "happy: exit 0"                       '[ "$rc" -eq 0 ]'
check "happy: report file non-empty"        '[ -s "$report" ]'

# --- 6. env override -------------------------------------------------------
echo "== override (PLAN_FIRST_DEADLINE=2, stub sleep 10)"
run override PLAN_FIRST_DEADLINE=2 STUB_MODE=sleep STUB_SLEEP=10
check "override: exit 1"                    '[ "$rc" -eq 1 ]'
check "override: elapsed >= 2 s"           '[ "$secs" -ge 2 ]'
check "override: elapsed <= 4 s"           '[ "$secs" -le 4 ]'

# --- 6a. a larger deadline is honoured: a fixed 3 s kill fails this bound ---
echo "== larger deadline (PLAN_FIRST_DEADLINE=6, stub sleep 12)"
run big PLAN_FIRST_DEADLINE=6 STUB_MODE=sleep STUB_SLEEP=12
check "deadline 6: exit 1"                 '[ "$rc" -eq 1 ]'
check "deadline 6: elapsed >= 5 s"         '[ "$secs" -ge 5 ]'
check "deadline 6: elapsed <= 8 s"         '[ "$secs" -le 8 ]'

# --- 6b. build-run.sh enforces the same deadline (delta covers BOTH runners)
echo "== build-run timeout (PLAN_FIRST_DEADLINE=3, stub sleep 12)"
rm -f "$build_report"
runb build-timeout PLAN_FIRST_DEADLINE=3 STUB_MODE=sleep STUB_SLEEP=12 STUB_PIDFILE="$out/pid-b"
check "build timeout: exit 1"              '[ "$rc" -eq 1 ]'
check "build timeout: stderr names deadline" 'grep -qi deadline "$out/build-timeout.err"'
check "build timeout: elapsed < 8 s"       '[ "$secs" -lt 8 ]'
check "build timeout: no report file"      '[ ! -f "$build_report" ]'
dead_pid "$out/pid-b" "build timeout"

echo "== build-run fail-closed (report line, then sleep)"
rm -f "$build_report"
runb build-failclosed PLAN_FIRST_DEADLINE=3 STUB_MODE=report-sleep STUB_SLEEP=12
check "build fail-closed: exit 1"          '[ "$rc" -eq 1 ]'
check "build fail-closed: no report file"  '[ ! -f "$build_report" ]'

echo "== build-run fail-closed reachable (stub writes a report and exits 0 on TERM, deadline 3)"
rm -f "$build_report"
runb build-termok PLAN_FIRST_DEADLINE=3 STUB_MODE=term-ok
check "build term-ok: exit 1"              '[ "$rc" -eq 1 ]'
check "build term-ok: stderr names deadline" 'grep -qi deadline "$out/build-termok.err"'
check "build term-ok: no report file"      '[ ! -f "$build_report" ]'

echo "== build-run kill fallback (stub ignores TERM, deadline 2)"
rm -f "$build_report"
runb build-ignoreterm PLAN_FIRST_DEADLINE=2 STUB_MODE=ignore-term STUB_SLEEP=12 STUB_PIDFILE="$out/pid-bit"
check "build ignore-term: exit 1"          '[ "$rc" -eq 1 ]'
check "build ignore-term: elapsed < 8 s"   '[ "$secs" -lt 8 ]'
check "build ignore-term: no report file"  '[ ! -f "$build_report" ]'
dead_pid "$out/pid-bit" "build ignore-term"

echo "== build-run happy (stub report line, exit 0)"
rm -f "$build_report"
runb build-happy STUB_MODE=ok
check "build happy: exit 0"                '[ "$rc" -eq 0 ]'
check "build happy: report file non-empty" '[ -s "$build_report" ]'

# --- 6c. build-run.sh validates the env var (branch parity with review.sh) ---
for bad_val in abc 0; do
  rm -f "$out/mark-b-$bad_val"
  runb "build-invalid-$bad_val" PLAN_FIRST_DEADLINE="$bad_val" STUB_MODE=ok STUB_MARK="$out/mark-b-$bad_val"
  check "build invalid $bad_val: exit 2"                   '[ "$rc" -eq 2 ]'
  check "build invalid $bad_val: error names the variable" 'grep -q PLAN_FIRST_DEADLINE "$out/build-invalid-$bad_val.err"'
  check "build invalid $bad_val: stub never ran"           '[ ! -f "$out/mark-b-$bad_val" ]'
done

# --- 7. invalid env: exit 2, stub never runs ------------------------------
echo "== invalid env (abc, 0)"
for bad_val in abc 0; do
  rm -f "$out/mark-$bad_val"
  run "invalid-$bad_val" PLAN_FIRST_DEADLINE="$bad_val" STUB_MODE=ok STUB_MARK="$out/mark-$bad_val"
  check "invalid $bad_val: exit 2"                    '[ "$rc" -eq 2 ]'
  check "invalid $bad_val: error names the variable"  'grep -q PLAN_FIRST_DEADLINE "$out/invalid-$bad_val.err"'
  check "invalid $bad_val: stub never ran"            '[ ! -f "$out/mark-$bad_val" ]'
done

# --- 8. default 600 s: a 3 s stub is not killed ---------------------------
echo "== default (no env, stub 3 s)"
rm -f "$report"
run default STUB_MODE=slow-ok STUB_SLEEP=3
check "default: exit 0"                     '[ "$rc" -eq 0 ]'
check "default: report file non-empty"      '[ -s "$report" ]'
check "default: elapsed >= 3 s"             '[ "$secs" -ge 3 ]'

# --- 9. pin: 600 s default literal in BOTH generated runners --------------
echo "== pin PLAN_FIRST_DEADLINE:-600"
for s in review.sh build-run.sh; do
  n=$(grep -c 'PLAN_FIRST_DEADLINE:-600' "$skill/scripts/$s" || true)
  printf '      %s: PLAN_FIRST_DEADLINE:-600 count = %s\n' "$s" "${n:-0}"
  check "pin: $s has PLAN_FIRST_DEADLINE:-600" '[ "${n:-0}" -ge 1 ]'
done

# --- 10. text pins, anchored to the launch sections ----------------------
echo "== text pins (launch sections + 60 s cap)"
pin_block() { # 0 when <needle> sits between both anchors; 1 when it does not or an anchor is missing
  local f=$1 s=$2 e=$3 n=$4 i j
  i=$(grep -nF -- "$s" "$f" 2>/dev/null | head -1 | cut -d: -f1)
  j=$(grep -nF -- "$e" "$f" 2>/dev/null | head -1 | cut -d: -f1)
  [ -n "$i" ] && [ -n "$j" ] && [ "$j" -gt "$i" ] || return 1
  sed -n "${i},$((j - 1))p" "$f" | grep -qF -- "$n"
}
pin_case() { if pin_block "$@"; then ok "$5"; else bad "$5"; fi }
pin_case "$skill/references/review.md" "### Launching the reviewers" "### Persona 1" "PLAN_FIRST_DEADLINE" "review.md launch block names PLAN_FIRST_DEADLINE"
pin_case "$skill/references/review.md" "### Launching the reviewers" "### Persona 1" "600" "review.md launch block names 600"
pin_case "$skill/references/build.md" "### Implementer agent" "### Task contract" "PLAN_FIRST_DEADLINE" "build.md implementer block names PLAN_FIRST_DEADLINE"
pin_case "$skill/references/build.md" "### Implementer agent" "### Task contract" "600" "build.md implementer block names 600"
check "build-run.sh prompt carries the 60 s cap sentence" 'grep -q "No command runs longer than 60 s" "$skill/scripts/build-run.sh"'

# --- 10b. oracle self-check: a pin that fails open is not evidence (fix T3) --
doctor="$out/doctor.md"
sed '/PLAN_FIRST_DEADLINE/d' "$skill/references/review.md" > "$doctor"
if pin_block "$doctor" "### Launching the reviewers" "### Persona 1" "PLAN_FIRST_DEADLINE"; then bad "pin oracle: passes with the sentence removed"; else ok "pin oracle: fails with the sentence removed"; fi
sed 's/^### Persona 1/### Persona one/' "$skill/references/review.md" > "$doctor"
if pin_block "$doctor" "### Launching the reviewers" "### Persona 1" "PLAN_FIRST_DEADLINE"; then bad "pin oracle: passes with the end anchor missing"; else ok "pin oracle: fails with the end anchor missing"; fi

# --- summary --------------------------------------------------------------
echo
echo "pass=$pass fail=$fail  scratch=$scratch"
if [ "$fail" -eq 0 ]; then echo "GREEN"; exit 0; fi
echo "RED"; exit 1