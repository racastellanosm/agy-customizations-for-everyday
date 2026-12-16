#!/usr/bin/env bash
set -u

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TITLE_SCRIPT="$REPO_ROOT/bin/agy-title.sh"
STATUS_SCRIPT="$REPO_ROOT/bin/agy-statusline.sh"

TMP_DIR="$(mktemp -d /tmp/agy-tests.XXXXXX)"
trap 'rm -rf "$TMP_DIR"' EXIT

EMPTY_SETTINGS="$TMP_DIR/nonexistent-settings.json"
PASS=0
FAIL=0

strip_ansi() {
  printf '%s' "$1" | sed $'s/\033\\[[0-9;]*m//g'
}

pass() {
  PASS=$(( PASS + 1 ))
  printf '  ✓ %s\n' "$1"
}

fail() {
  FAIL=$(( FAIL + 1 ))
  printf '  ✗ %s\n' "$1" >&2
  if [ -n "${2:-}" ]; then
    printf '    %s\n' "$2" >&2
  fi
}

assert_eq() {
  local desc="$1"
  local actual="$2"
  local expected="$3"
  if [ "$actual" = "$expected" ]; then
    pass "$desc"
  else
    fail "$desc" "expected: [$expected], got: [$actual]"
  fi
}

assert_contains() {
  local desc="$1"
  local haystack="$2"
  local needle="$3"
  case "$haystack" in
    *"$needle"*)
      pass "$desc"
      ;;
    *)
      fail "$desc" "expected to contain: [$needle], got: [$haystack]"
      ;;
  esac
}

assert_not_contains() {
  local desc="$1"
  local haystack="$2"
  local needle="$3"
  case "$haystack" in
    *"$needle"*)
      fail "$desc" "expected NOT to contain: [$needle], got: [$haystack]"
      ;;
    *)
      pass "$desc"
      ;;
  esac
}

run_status() {
  AGY_SETTINGS_FILE="${TEST_SETTINGS_FILE:-$EMPTY_SETTINGS}" "$STATUS_SCRIPT"
}

printf 'Running agy-title.sh tests...\n'

out=$(printf '{"conversation_title":"Customizing Status Line"}' | "$TITLE_SCRIPT")
assert_eq "extracts conversation_title" "$out" "Customizing Status Line"

out=$(printf '{"title":"Fallback Title"}' | "$TITLE_SCRIPT")
assert_eq "falls back to .title" "$out" "Fallback Title"

out=$(printf '{"conversation_title":"","workspace":{"current_dir":"/tmp/my-cool-project"}}' | "$TITLE_SCRIPT")
assert_eq "falls back to workspace.current_dir basename" "$out" "my-cool-project"

out=$(printf '{}' | "$TITLE_SCRIPT")
assert_eq "falls back to Antigravity on empty JSON" "$out" "Antigravity"

out=$(printf '{broken json' | "$TITLE_SCRIPT")
assert_eq "falls back to Antigravity on invalid JSON" "$out" "Antigravity"

out=$(printf '{"conversation_title":"Hello\\n\\tWorld   Test"}' | "$TITLE_SCRIPT")
assert_eq "collapses newlines, tabs, and extra spaces" "$out" "Hello World Test"

long_title="1234567890123456789012345678901234567890123456789012345678901234567890"
out=$(printf '{"conversation_title":"%s"}' "$long_title" | "$TITLE_SCRIPT")
assert_eq "truncates titles longer than 60 chars with ellipsis" "$out" "12345678901234567890123456789012345678901234567890123456789…"

stripped=$(strip_ansi "$out")
assert_eq "title output has no ANSI escape codes" "$out" "$stripped"

printf '\nRunning agy-statusline.sh tests...\n'

# Single models
out=$(printf '{"model":{"display_name":"Gemini 4 Neon (High)","effort":"high"},"workspace":{"current_dir":"/tmp"},"agent_state":"idle","context_window":{"used_percentage":14}}' | run_status)
clean=$(strip_ansi "$out")
assert_contains "single Gemini model normalized" "$clean" "Neon (High)"

out=$(printf '{"model":{"display_name":"Gemini 4 Carbon (Xhigh)"},"workspace":{"current_dir":"/tmp"},"agent_state":"idle","context_window":{"used_percentage":10}}' | run_status)
clean=$(strip_ansi "$out")
assert_contains "supports Xhigh effort tier" "$clean" "Carbon (Xhigh)"

out=$(printf '{"model":{"display_name":"Claude Opus 5.5 (Medium)","effort":"medium"},"workspace":{"current_dir":"/tmp"},"agent_state":"idle","context_window":{"used_percentage":10}}' | run_status)
clean=$(strip_ansi "$out")
assert_contains "displays 3rd-party model name" "$clean" "Claude Opus 5.5 (Medium)"

# Orchestrator via stdin
out=$(printf '{"model":{"display_name":"Orchestrator"},"orchestrator":{"planner_model":"Gemini 4 Neon","planner_effort":"high","executor_model":"gemini-4-hydrogen-tiered-low"},"workspace":{"current_dir":"/tmp"},"agent_state":"working","context_window":{"used_percentage":50}}' | run_status)
clean=$(strip_ansi "$out")
assert_contains "orchestrator via stdin shows Planner and Executor" "$clean" "Orchestrator: Planner (Neon - High) - Executor (Hydrogen - Low)"

# Orchestrator via settings.json with thinkingLevel
MOCK_SETTINGS="$TMP_DIR/settings.json"
printf '{"orchestrator":{"enabled":true,"planner":{"model":"gemini-4-carbon","thinkingLevel":"medium"},"executor":{"model":"gemini-4-hydrogen","thinkingLevel":"low"}}}' > "$MOCK_SETTINGS"
out=$(printf '{"model":{"id":"Orchestrator (Neon)","display_name":"Orchestrator (Neon)"},"workspace":{"current_dir":"/tmp"},"agent_state":"idle","context_window":{"used_percentage":10}}' | TEST_SETTINGS_FILE="$MOCK_SETTINGS" run_status)
clean=$(strip_ansi "$out")
assert_contains "orchestrator via settings.json thinkingLevel" "$clean" "Orchestrator: Planner (Carbon - Medium) - Executor (Hydrogen - Low)"

# Orchestrator via transcript.jsonl (mid-conversation switch)
MOCK_TRANSCRIPT="$TMP_DIR/transcript.jsonl"
cat > "$MOCK_TRANSCRIPT" << 'EOF'
{"type":"USER_INPUT","content":"hello"}
{"type":"PLANNER_RESPONSE","model":"gemini-4-neon-medium"}
{"type":"GENERIC","content":"Plan mode is off."}
{"type":"PLANNER_RESPONSE","model":"gemini-4-hydrogen-medium"}
{"type":"USER_INPUT","content":"switch models"}
{"type":"PLANNER_RESPONSE","model":"gemini-4-carbon-high"}
{"type":"GENERIC","content":"Plan mode is off."}
{"type":"PLANNER_RESPONSE","model":"gemini-4-hydrogen-low"}
EOF
out=$(printf '{"model":{"id":"Orchestrator (Neon)","display_name":"Orchestrator (Neon)"},"transcript_path":"%s","workspace":{"current_dir":"/tmp"},"agent_state":"idle","context_window":{"used_percentage":10}}' "$MOCK_TRANSCRIPT" | run_status)
clean=$(strip_ansi "$out")
assert_contains "transcript.jsonl picks latest Planner and Executor over stale preset" "$clean" "Orchestrator: Planner (Carbon - High) - Executor (Hydrogen - Low)"

# Plain Orchestrator without parentheses
out=$(printf '{"model":{"id":"Orchestrator","display_name":"Orchestrator"},"transcript_path":"%s","workspace":{"current_dir":"/tmp"},"agent_state":"idle","context_window":{"used_percentage":10}}' "$MOCK_TRANSCRIPT" | run_status)
clean=$(strip_ansi "$out")
assert_contains "plain Orchestrator without parens works" "$clean" "Orchestrator: Planner (Carbon - High) - Executor (Hydrogen - Low)"

# Plan Tier
out=$(printf '{"model":{"display_name":"Gemini 4 Neon (High)"},"plan_tier":"Google AI Pro","workspace":{"current_dir":"/tmp"},"agent_state":"idle","context_window":{"used_percentage":10}}' | run_status)
clean=$(strip_ansi "$out")
assert_contains "displays full plan_tier" "$clean" "Google AI Pro"

# Provider-aware Quotas (Gemini vs 3rd-party)
QUOTA_ALL='{"gemini-5h":{"remaining_fraction":0.88,"reset_in_seconds":8940},"gemini-weekly":{"remaining_fraction":0.83,"reset_in_seconds":453600},"3p-5h":{"remaining_fraction":0.45,"reset_in_seconds":3600},"3p-weekly":{"remaining_fraction":1,"reset_time":"1970-01-01T00:00:00Z","reset_in_seconds":0}}'

out=$(printf '{"model":{"display_name":"Gemini 4 Neon (High)"},"workspace":{"current_dir":"/tmp"},"agent_state":"idle","context_window":{"used_percentage":10},"quota":%s}' "$QUOTA_ALL" | run_status)
clean=$(strip_ansi "$out")
assert_contains "Gemini model shows gemini-5h (12%)" "$clean" "12% ( 2h 29m)"
assert_contains "Gemini model shows gemini-weekly (17%)" "$clean" "17% ( 5d 6h)"
assert_not_contains "Gemini model hides 3p-5h (55%)" "$clean" "55%"

out=$(printf '{"model":{"display_name":"Claude Opus 5.5 (Medium)"},"workspace":{"current_dir":"/tmp"},"agent_state":"idle","context_window":{"used_percentage":10},"quota":%s}' "$QUOTA_ALL" | run_status)
clean=$(strip_ansi "$out")
assert_contains "Claude model shows 3p-5h (55%)" "$clean" "55% ( 1h 0m)"
assert_contains "Claude model shows 3p-weekly (0%)" "$clean" "0%"
assert_not_contains "Claude model omits bogus <1m on untouched 3p-weekly" "$clean" "<1m"
assert_not_contains "Claude model hides gemini-5h (12%)" "$clean" "12%"

# Context window token fallback & formatted token counts
out=$(printf '{"model":{"display_name":"Gemini 4 Neon (High)"},"workspace":{"current_dir":"/tmp"},"agent_state":"idle","context_window":{"total_input_tokens":250000,"context_window_size":1000000}}' | run_status)
clean=$(strip_ansi "$out")
assert_contains "computes context percentage from tokens when used_percentage is missing" "$clean" "Context ███░░░░░░░ 25% (250k/1M)"

out=$(printf '{"model":{"display_name":"Gemini 4 Neon (High)"},"workspace":{"current_dir":"/tmp"},"agent_state":"idle","context_window":{"used_percentage":8,"total_input_tokens":81678,"context_window_size":1048576}}' | run_status)
clean=$(strip_ansi "$out")
assert_contains "formats context tokens as 82k/1M" "$clean" "Context █░░░░░░░░░ 8% (82k/1M)"

out=$(printf '{"model":{"display_name":"Gemini 4 Neon (Medium)"},"workspace":{"current_dir":"/tmp"},"agent_state":"working","context_window":{"used_percentage":55.7140625,"total_input_tokens":285256,"context_window_size":1048576}}' | run_status)
clean=$(strip_ansi "$out")
assert_contains "computes context percentage from total_input_tokens/context_window_size even when used_percentage differs" "$clean" "Context ███░░░░░░░ 27% (285k/1M)"

out=$(printf '{"model":{"display_name":"Gemini 4 Neon (High)"},"workspace":{"current_dir":"/tmp"},"agent_state":"idle","context_window":{"used_percentage":10}}' | run_status)
clean=$(strip_ansi "$out")
assert_not_contains "omits context tokens when context_window_size is absent" "$clean" "()"

# Background tasks indicator
out=$(printf '{"model":{"display_name":"Gemini 4 Neon (High)"},"workspace":{"current_dir":"/tmp"},"agent_state":"working","task_count":2,"context_window":{"used_percentage":10}}' | run_status)
clean=$(strip_ansi "$out")
assert_contains "shows background task count next to status when task_count > 0" "$clean" " 2  │  ● Running"

out=$(printf '{"model":{"display_name":"Gemini 4 Neon (High)"},"workspace":{"current_dir":"/tmp"},"agent_state":"working","task_count":2,"context_window":{"used_percentage":10}}' | AGY_USE_NERD_FONT=0 run_status)
clean=$(strip_ansi "$out")
assert_contains "AGY_USE_NERD_FONT=0 uses gear fallback for tasks" "$clean" "⚙ 2  │  ● Running"

out=$(printf '{"model":{"display_name":"Gemini 4 Neon (High)"},"workspace":{"current_dir":"/tmp"},"agent_state":"idle","task_count":0,"context_window":{"used_percentage":10}}' | run_status)
clean=$(strip_ansi "$out")
assert_contains "shows 0 background tasks when task_count is 0" "$clean" " 0  │  ● Idle"

out=$(printf '{"model":{"display_name":"Gemini 4 Neon (High)"},"workspace":{"current_dir":"/tmp"},"agent_state":"working","subagents":[{"name":"research","status":"running"},{"name":"research","status":"running"},{"name":"research","status":"completed"}],"context_window":{"used_percentage":10}}' | run_status)
clean=$(strip_ansi "$out")
assert_contains "counts running subagents from subagents array" "$clean" " 2  │  ● Running"

out=$(printf '{"model":{"display_name":"Gemini 4 Neon (High)"},"workspace":{"current_dir":"/tmp"},"agent_state":"idle","subagents":[{"name":"research","status":"completed"}],"context_window":{"used_percentage":10}}' | run_status)
clean=$(strip_ansi "$out")
assert_contains "ignores completed subagents in counter" "$clean" " 0  │  ● Idle"

out=$(printf '{"model":{"display_name":"Gemini 4 Neon (High)"},"workspace":{"current_dir":"/tmp"},"agent_state":"working","task_count":1,"subagents":[{"name":"research","status":"running"},{"name":"research","status":"running"}],"context_window":{"used_percentage":10}}' | run_status)
clean=$(strip_ansi "$out")
assert_contains "combines task_count and running subagents" "$clean" " 3  │  ● Running"

# IDE alignment with task_count > 0
out=$(printf '{"model":{"id":"Orchestrator (Neon)","display_name":"Orchestrator (Neon)"},"plan_tier":"Google AI Pro","workspace":{"current_dir":"/tmp"},"agent_state":"working","task_count":2,"context_window":{"used_percentage":12,"total_input_tokens":81678,"context_window_size":1048576},"quota":{"gemini-5h":{"remaining_fraction":0.77,"reset_in_seconds":7980},"gemini-weekly":{"remaining_fraction":0.79,"reset_in_seconds":450000}},"terminal_width":140}' | run_status)
clean=$(strip_ansi "$out")
line1=$(printf '%s\n' "$clean" | sed -n '1p')
line2=$(printf '%s\n' "$clean" | sed -n '2p')
len1=$(printf '%s' "$line1" | wc -m | tr -d ' ')
len2=$(printf '%s' "$line2" | wc -m | tr -d ' ')
assert_eq "IDE alignment with tasks: Line 1 visible length is 138" "$len1" "138"
assert_eq "IDE alignment with tasks: Line 2 visible length is 138" "$len2" "138"

# Agent states
for pair in "idle:Idle" "working:Running" "tool_use:Tool" "reviewing:Reviewing" "error:Error"; do
  st="${pair%%:*}"
  lbl="${pair#*:}"
  out=$(printf '{"model":{"display_name":"Gemini 4 Neon (High)"},"workspace":{"current_dir":"/tmp"},"agent_state":"%s","context_window":{"used_percentage":5}}' "$st" | run_status)
  clean=$(strip_ansi "$out")
  assert_contains "agent_state $st -> $lbl" "$clean" "● $lbl"
done

# IDE alignment (terminal_width: 120)
out=$(printf '{"model":{"id":"Orchestrator (Neon)","display_name":"Orchestrator (Neon)"},"plan_tier":"Google AI Pro","workspace":{"current_dir":"/tmp"},"agent_state":"idle","context_window":{"used_percentage":12},"quota":{"gemini-5h":{"remaining_fraction":0.77,"reset_in_seconds":7980},"gemini-weekly":{"remaining_fraction":0.79,"reset_in_seconds":450000}},"terminal_width":120}' | run_status)
clean=$(strip_ansi "$out")
line1=$(printf '%s\n' "$clean" | sed -n '1p')
line2=$(printf '%s\n' "$clean" | sed -n '2p')
len1=$(printf '%s' "$line1" | wc -m | tr -d ' ')
len2=$(printf '%s' "$line2" | wc -m | tr -d ' ')
assert_eq "IDE alignment: Line 1 visible length is 118 at terminal_width 120" "$len1" "118"
assert_eq "IDE alignment: Line 2 visible length is 118 at terminal_width 120" "$len2" "118"

# Narrow terminal fallback
out=$(printf '{"model":{"display_name":"Gemini 4 Neon (High)"},"plan_tier":"Google AI Pro","workspace":{"current_dir":"/tmp"},"agent_state":"idle","context_window":{"used_percentage":12},"terminal_width":30}' | run_status)
clean=$(strip_ansi "$out")
assert_contains "narrow terminal falls back to compact separator" "$clean" "│  ● Idle"

# Unicode fallback
out=$(printf '{"model":{"display_name":"Gemini 4 Neon (High)"},"workspace":{"current_dir":"/tmp"},"agent_state":"idle","context_window":{"used_percentage":10}}' | AGY_USE_NERD_FONT=0 run_status)
clean=$(strip_ansi "$out")
assert_contains "AGY_USE_NERD_FONT=0 uses robot emoji" "$clean" "🤖 Neon (High)"

# Resilience on empty / invalid JSON + ANSI color presence
err_file="$TMP_DIR/err.txt"
out=$(printf '{}' | run_status 2>"$err_file")
rc=$?
err_content=$(cat "$err_file")
assert_eq "empty JSON exits 0" "$rc" "0"
assert_eq "empty JSON produces no stderr" "$err_content" ""
assert_contains "normal output includes ANSI color codes" "$out" $'\033[38;2;'

out=$(printf '{invalid' | run_status 2>"$err_file")
rc=$?
err_content=$(cat "$err_file")
assert_eq "invalid JSON exits 0" "$rc" "0"
assert_eq "invalid JSON produces no stderr" "$err_content" ""

printf '\nResults: %d passed, %d failed\n' "$PASS" "$FAIL"
if [ "$FAIL" -gt 0 ]; then
  exit 1
fi
exit 0
