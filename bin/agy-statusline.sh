#!/usr/bin/env bash
set -u

# ── Configuration ─────────────────────────────────────────────────────────────
USE_NERD_FONT="${AGY_USE_NERD_FONT:-1}"
DEBUG="${AGY_STATUSLINE_DEBUG:-0}"
SETTINGS_FILE="${AGY_SETTINGS_FILE:-$HOME/.gemini/antigravity-cli/settings.json}"

# ── Icons ─────────────────────────────────────────────────────────────────────
if [ "$USE_NERD_FONT" = "1" ]; then
  ICON_MODEL="󰚩"
  ICON_TIER=""
  ICON_FOLDER=""
  ICON_GIT=""
  ICON_DOT="●"
  ICON_CTX=""
  ICON_USAGE=""
  ICON_CLOCK=""
  ICON_TASKS=""
else
  ICON_MODEL="🤖"
  ICON_TIER="◈"
  ICON_FOLDER="▤"
  ICON_GIT="⎇"
  ICON_DOT="●"
  ICON_CTX="▣"
  ICON_USAGE="⚡"
  ICON_CLOCK="◷"
  ICON_TASKS="⚙"
fi

# ── TrueColor ANSI Palette ────────────────────────────────────────────────────
C_RESET=$'\033[0m'
C_CYAN=$'\033[38;2;56;189;248m'
C_BLUE=$'\033[38;2;96;165;250m'
C_TEAL=$'\033[38;2;45;212;191m'
C_ORANGE=$'\033[38;2;251;146;60m'
C_PURPLE=$'\033[38;2;192;132;252m'
C_GREEN=$'\033[38;2;34;197;94m'
C_YELLOW=$'\033[38;2;250;204;21m'
C_RED=$'\033[38;2;239;68;68m'
C_WHITE=$'\033[38;2;243;244;246m'
C_GRAY=$'\033[38;2;156;163;175m'
C_DIM=$'\033[38;2;107;114;128m'
C_BAR_EMPTY=$'\033[38;2;55;65;81m'

# ── Helpers ───────────────────────────────────────────────────────────────────
render_bar() {
  local pct="${1:-0}"
  if [ "$pct" -lt 0 ] 2>/dev/null; then pct=0; fi
  if [ "$pct" -gt 100 ] 2>/dev/null; then pct=100; fi

  local filled=$(( (pct * 10 + 50) / 100 ))
  if [ "$filled" -gt 10 ]; then filled=10; fi
  local empty=$(( 10 - filled ))

  local bar_color="$C_GREEN"
  if [ "$pct" -ge 75 ]; then
    bar_color="$C_RED"
  elif [ "$pct" -ge 25 ]; then
    bar_color="$C_YELLOW"
  fi

  local out=""
  local i=0
  if [ "$filled" -gt 0 ]; then
    out="${bar_color}"
    while [ "$i" -lt "$filled" ]; do
      out="${out}█"
      i=$(( i + 1 ))
    done
  fi
  if [ "$empty" -gt 0 ]; then
    out="${out}${C_BAR_EMPTY}"
    i=0
    while [ "$i" -lt "$empty" ]; do
      out="${out}░"
      i=$(( i + 1 ))
    done
  fi
  printf '%s%s' "$out" "$C_RESET"
}

format_countdown() {
  local secs="${1:--1}"
  if [ "$secs" -lt 0 ] 2>/dev/null; then
    return
  fi
  if [ "$secs" -ge 86400 ]; then
    local d=$(( secs / 86400 ))
    local h=$(( (secs % 86400) / 3600 ))
    printf '%sd %sh' "$d" "$h"
  elif [ "$secs" -ge 3600 ]; then
    local h=$(( secs / 3600 ))
    local m=$(( (secs % 3600) / 60 ))
    printf '%sh %sm' "$h" "$m"
  elif [ "$secs" -ge 60 ]; then
    local m=$(( secs / 60 ))
    printf '%sm' "$m"
  else
    printf '%s' "<1m"
  fi
}

visible_len() {
  local stripped
  stripped=$(printf '%s' "$1" | sed $'s/\033\\[[0-9;]*m//g')
  printf '%s' "$stripped" | wc -m | tr -d ' '
}

align_line() {
  local left="$1"
  local right="$2"
  local tw="${3:-0}"

  if [ -z "$right" ]; then
    printf '%s' "$left"
    return
  fi

  if [ "$tw" -gt 0 ] 2>/dev/null; then
    local eff_w=$(( tw - 2 ))
    local l_len r_len pad
    l_len=$(visible_len "$left")
    r_len=$(visible_len "$right")
    pad=$(( eff_w - l_len - r_len ))
    if [ "$pad" -ge 2 ]; then
      printf '%s%*s%s' "$left" "$pad" "" "$right"
      return
    fi
  fi

  printf '%s%s%s' "$left" "$SEP" "$right"
}

# ── Read Stdin ────────────────────────────────────────────────────────────────
INPUT=$(cat)
if [ -z "$INPUT" ]; then
  INPUT="{}"
fi

if [ "$DEBUG" = "1" ]; then
  printf '%s\n' "$INPUT" > /tmp/agy-statusline-debug.json 2>/dev/null || true
fi

SETTINGS_ORCH="null"
for sf in "$SETTINGS_FILE" "$HOME/Library/Application Support/antigravity-cli/settings.json"; do
  if [ -r "$sf" ]; then
    PARSED_ORCH=$(jq -c '{
      orchestrator: (.orchestrator // .orchestratorSettings // .planExecute // null),
      root_model: (.model // .selectedModel // null),
      root_effort: (.effort // .thinkingLevel // .thinking_level // null),
      plannerModel: (.plannerModel // .planner_model // null),
      plannerEffort: (.plannerEffort // .planner_effort // .plannerThinkingLevel // null),
      executorModel: (.executorModel // .executor_model // null),
      executorEffort: (.executorEffort // .executor_effort // .executorThinkingLevel // null)
    }' "$sf" 2>/dev/null || true)
    if [ -n "$PARSED_ORCH" ] && [ "$PARSED_ORCH" != "null" ]; then
      SETTINGS_ORCH="$PARSED_ORCH"
      break
    fi
  fi
done

# Extract Planner/Executor from transcript.jsonl when in Orchestrator mode
TRANSCRIPT_PLANNER=""
TRANSCRIPT_EXECUTOR=""
if printf '%s' "$INPUT" | grep -qi 'orchestrator'; then
  T_PATH=$(printf '%s' "$INPUT" | jq -r '.transcript_path // .transcriptPath // ""' 2>/dev/null || true)
  if [ -n "$T_PATH" ]; then
    if [ ! -r "$T_PATH" ]; then
      ALT_PATH=$(printf '%s' "$T_PATH" | sed 's|/.gemini/antigravity/|/.gemini/antigravity-cli/|')
      if [ -r "$ALT_PATH" ]; then
        T_PATH="$ALT_PATH"
      else
        T_PATH=""
      fi
    fi
    if [ -n "$T_PATH" ]; then
      T_OUT=$(awk '
        BEGIN { phase = "planner"; lp = ""; le = "" }
        /"type":"USER_INPUT"/ || /\[plan review\]/ { phase = "planner" }
        /Plan mode is off\./ { phase = "executor" }
        /"type":"PLANNER_RESPONSE"/ {
          if (match($0, /"model":"[^"]+"/)) {
            m = substr($0, RSTART + 9, RLENGTH - 10)
            if (phase == "planner") lp = m
            else le = m
          }
        }
        END { printf "%s\t%s\n", lp, le }
      ' "$T_PATH" 2>/dev/null || true)
      TRANSCRIPT_PLANNER="${T_OUT%%	*}"
      TRANSCRIPT_EXECUTOR="${T_OUT#*	}"
    fi
  fi
fi

# ── Parse JSON with jq ────────────────────────────────────────────────────────
PARSED=$(printf '%s' "$INPUT" | jq -r --argjson settings_orch "$SETTINGS_ORCH" --arg t_planner "$TRANSCRIPT_PLANNER" --arg t_executor "$TRANSCRIPT_EXECUTOR" '
  def titlecase:
    ascii_downcase
    | split(" ")
    | map(select(length > 0) | (.[0:1] | ascii_upcase) + .[1:])
    | join(" ");

  def fmt_tokens:
    if . >= 1000000 then
      ((((. / 1000000) * 10) | round) / 10 | tostring | sub("\\.0$"; "")) + "M"
    elif . >= 1000 then
      (((. / 1000) | round) | tostring) + "k"
    else
      ((. | round) | tostring)
    end;

  def normalize_model($raw; $sep_effort):
    ($raw // "" | tostring) as $s
    | ($s | sub("^(?i)gemini[- ]+[0-9]+(\\.[0-9]+)?[- ]*"; "")) as $no_prefix
    | if ($sep_effort // "" | length) > 0 then
        {
          name: ($no_prefix | sub("\\s*\\((?i)(low|medium|standard|high|xhigh|max)\\)$"; "") | sub("(?i)-tiered-(low|medium|standard|high|xhigh|max)$"; "") | sub("(?i)-(low|medium|standard|high|xhigh|max)$"; "") | gsub("-"; " ") | titlecase),
          effort: ($sep_effort | tostring | gsub("-"; " ") | titlecase)
        }
      elif ($no_prefix | test("\\((?i)(low|medium|standard|high|xhigh|max)\\)$")) then
        ($no_prefix | capture("^(?<n>.*?)\\s*\\((?<e>(?i)(low|medium|standard|high|xhigh|max))\\)$")) as $m
        | { name: ($m.n | gsub("-"; " ") | titlecase), effort: ($m.e | titlecase) }
      elif ($no_prefix | test("(?i)-tiered-(low|medium|standard|high|xhigh|max)$")) then
        ($no_prefix | capture("^(?<n>.*?)(?i)-tiered-(?<e>low|medium|standard|high|xhigh|max)$")) as $m
        | { name: ($m.n | gsub("-"; " ") | titlecase), effort: ($m.e | titlecase) }
      elif ($no_prefix | test("(?i)-(low|medium|standard|high|xhigh|max)$")) then
        ($no_prefix | capture("^(?<n>.*?)(?i)-(?<e>low|medium|standard|high|xhigh|max)$")) as $m
        | { name: ($m.n | gsub("-"; " ") | titlecase), effort: ($m.e | titlecase) }
      else
        { name: ($no_prefix | gsub("-"; " ") | titlecase), effort: "" }
      end;

  def extract_role($obj; $role; $sobj):
    (if ($sobj | type) == "object" and ($sobj.orchestrator | type) == "object" then $sobj.orchestrator else ($sobj // {}) end) as $so
    | (
      $obj[$role + "_model"]
      // $obj[$role + "Model"]
      // (if ($obj[$role] | type) == "object" then ($obj[$role].model // $obj[$role].display_name // $obj[$role].id) elif ($obj[$role] | type) == "string" and ($obj[$role] != "custom") then $obj[$role] else null end)
      // .model[$role].model
      // .model[$role].display_name
      // .model[$role].id
      // $so[$role + "Model"]
      // $so[$role + "_model"]
      // (if ($so[$role] | type) == "object" then ($so[$role].model // $so[$role].display_name // $so[$role].id) elif ($so[$role] | type) == "string" and ($so[$role] != "custom") then $so[$role] else null end)
      // (if ($sobj | type) == "object" then ($sobj[$role + "Model"] // $sobj[$role + "_model"]) else null end)
      // ""
    ) as $raw_m
    | (
      $obj[$role + "_effort"]
      // $obj[$role + "Effort"]
      // $obj[$role + "ThinkingLevel"]
      // (if ($obj[$role] | type) == "object" then ($obj[$role].effort // $obj[$role].thinkingLevel // $obj[$role].thinking_level) else null end)
      // .model[$role].effort
      // .model[$role].thinkingLevel
      // $so[$role + "Effort"]
      // $so[$role + "_effort"]
      // $so[$role + "ThinkingLevel"]
      // (if ($so[$role] | type) == "object" then ($so[$role].effort // $so[$role].thinkingLevel // $so[$role].thinking_level) else null end)
      // (if ($sobj | type) == "object" then ($sobj[$role + "Effort"] // $sobj[$role + "_effort"] // $sobj[$role + "ThinkingLevel"]) else null end)
      // ""
    ) as $raw_e
    | normalize_model($raw_m; $raw_e);

  ((.orchestrator | type) == "object"
    or (.model.planner != null)
    or (.model.executor != null)
    or ((.model.display_name // .model.id // "") | test("(?i)orchestrator"))) as $is_orch

  | (if $is_orch then
      (extract_role((.orchestrator // {}); "planner"; $settings_orch)) as $p0
      | (extract_role((.orchestrator // {}); "executor"; $settings_orch)) as $e0
      | ((.model.display_name // .model.id // "") | if test("(?i)orchestrator\\s*\\([^)]+\\)") then (capture("(?i)orchestrator\\s*\\((?<preset>[^)]+)\\)").preset // "") else "" end) as $preset
      | (if ($t_planner | length) > 0 then normalize_model($t_planner; "") else {name: "", effort: ""} end) as $tp
      | (if ($preset | length) > 0 then normalize_model($preset; "") else {name: "", effort: ""} end) as $pr
      | (if ($p0.name | length) > 0 then $p0
         elif ($tp.name | length) > 0 then $tp
         elif ($pr.name | length) > 0 then $pr
         else {name: "", effort: ""} end) as $p
      | (if ($e0.name | length) > 0 then $e0
         elif ($t_executor | length) > 0 then normalize_model($t_executor; "")
         elif ($p.name | length) > 0 then normalize_model("gemini-4-hydrogen-low"; "")
         else {name: "", effort: ""} end) as $e
      | if ($p.name | length) > 0 or ($e.name | length) > 0 then
          [
            "ORCH",
            (if ($p.effort | length) > 0 then "\($p.name) - \($p.effort)" else $p.name end),
            (if ($e.effort | length) > 0 then "\($e.name) - \($e.effort)" else $e.name end)
          ]
        else
          ["SINGLE", (.model.display_name // .model.id // "Orchestrator"), ""]
        end
    else
      (normalize_model((.model.display_name // .model.id // "Antigravity"); (.model.effort // ""))) as $m
      | [
          "SINGLE",
          (if ($m.effort | length) > 0 then "\($m.name) (\($m.effort))" else $m.name end),
          ""
        ]
    end) as $model_info

  | (((.model.display_name // .model.id // "") + " " + $model_info[1] + " " + $model_info[2])
      | test("(?i)(claude|opus|sonnet|haiku|gpt|openai|\\bo[134]\\b|3p)")) as $is_3p

  | (.workspace.current_dir // .workspace.project_dir // .cwd // "") as $cwd
  | (.plan_tier // "" | tostring | sub("^\\s+"; "") | sub("\\s+$"; "")) as $tier
  | (.terminal_width // 0 | floor | tostring) as $term_width
  | (if (.context_window.context_window_size // 0) > 0 then
       (((.context_window.total_input_tokens // 0) | fmt_tokens) + "/" + (.context_window.context_window_size | fmt_tokens))
     else
       ""
     end) as $ctx_tokens
  | (if (.exceeds_200k_tokens // false) == true then "1" else "0" end) as $exceeds_200k
  | (
      ((.task_count // 0) | if type == "number" then floor else 0 end)
      + (if (.background_tasks | type) == "array" then
           ([.background_tasks[] | select((.status // "" | tostring | ascii_downcase) | test("^(running|working|active|in_progress)$"))] | length)
         elif (.background_tasks | type) == "object" then
           ((.background_tasks.running_count // .background_tasks.active_count // 0) | if type == "number" then floor else 0 end)
         else
           0
         end)
      + (if (.subagents | type) == "array" then
           ([.subagents[] | select((.status // "" | tostring | ascii_downcase) | test("^(running|working|active|in_progress)$"))] | length)
         elif (.subagents | type) == "object" then
           ((.subagents.active_count // .subagents.running_count // 0) | if type == "number" then floor else 0 end)
         else
           ((.subagent_count // 0) | if type == "number" then floor else 0 end)
         end)
      | if . < 0 then 0 else . end | tostring
    ) as $task_count
  | (.agent_state // "idle" | tostring) as $state
  | (
      if (.context_window.total_input_tokens != null) and ((.context_window.context_window_size // 0) > 0) then
        ((.context_window.total_input_tokens * 100 / .context_window.context_window_size) | round)
      elif .context_window.used_percentage != null then
        (.context_window.used_percentage | round)
      else
        0
      end
    ) as $ctx_pct
  | (
      (.quota // {})
      | to_entries
      | map(select((.value | type) == "object" and ((.value.disabled // false) != true) and (.value.remaining_fraction != null)))
      | (if $is_3p then "3p-" else "gemini-" end) as $q_prefix
      | (map(select(.key | startswith($q_prefix)))) as $filtered
      | (if ($filtered | length) > 0 then $filtered else . end)
      | map({
          key: .key,
          used: (((1 - .value.remaining_fraction) * 100) | round | if . < 0 then 0 elif . > 100 then 100 else . end),
          secs: (
            if ((.value.reset_time // "") == "1970-01-01T00:00:00Z") or ((.value.remaining_fraction == 1) and ((.value.reset_in_seconds // -1) == 0)) then
              -1
            elif .value.reset_in_seconds != null then
              (.value.reset_in_seconds | floor)
            elif .value.reset_time != null then
              (((.value.reset_time | fromdateiso8601) - now) | floor)
            else
              -1
            end
          )
        })
      | sort_by(
          (if (.key | endswith("5h")) then 0 elif (.key | endswith("weekly")) then 1 else 2 end),
          (if .secs < 0 then 999999999 else .secs end)
        )
      | map("\(.used):\(.secs)")
      | join(",")
    ) as $quotas

  | [
      $model_info[0],
      (if ($model_info[1] | length) > 0 then $model_info[1] else "__EMPTY__" end),
      (if ($model_info[2] | length) > 0 then $model_info[2] else "__EMPTY__" end),
      (if ($cwd | length) > 0 then $cwd else "__EMPTY__" end),
      (if ($state | length) > 0 then $state else "__EMPTY__" end),
      ($ctx_pct | tostring),
      (if ($quotas | length) > 0 then $quotas else "__EMPTY__" end),
      (if ($tier | length) > 0 then $tier else "__EMPTY__" end),
      $term_width,
      (if ($ctx_tokens | length) > 0 then $ctx_tokens else "__EMPTY__" end),
      $exceeds_200k,
      $task_count
    ]
  | join("\t")
' 2>/dev/null)

if [ -z "$PARSED" ]; then
  PARSED="SINGLE	Antigravity	__EMPTY__	__EMPTY__	idle	0	__EMPTY__	__EMPTY__	0	__EMPTY__	0	0"
fi

IFS=$'\t' read -r MODEL_MODE MODEL_A MODEL_B CWD AGENT_STATE CTX_PCT QUOTAS_RAW PLAN_TIER TERM_WIDTH CTX_TOKENS EXCEEDS_200K TASK_COUNT <<< "$PARSED"
[ "$MODEL_A" = "__EMPTY__" ] && MODEL_A=""
[ "$MODEL_B" = "__EMPTY__" ] && MODEL_B=""
[ "$CWD" = "__EMPTY__" ] && CWD=""
[ "$AGENT_STATE" = "__EMPTY__" ] && AGENT_STATE=""
[ "$QUOTAS_RAW" = "__EMPTY__" ] && QUOTAS_RAW=""
[ "$PLAN_TIER" = "__EMPTY__" ] && PLAN_TIER=""
[ "$CTX_TOKENS" = "__EMPTY__" ] && CTX_TOKENS=""

# ── Line 1: Model │ Folder │ Git │ Status ─────────────────────────────────────
if [ "$MODEL_MODE" = "ORCH" ]; then
  SEG_MODEL="${C_CYAN}${ICON_MODEL} Orchestrator:${C_RESET}"
  if [ -n "$MODEL_A" ]; then
    SEG_MODEL="${SEG_MODEL} ${C_BLUE}Planner (${MODEL_A})${C_RESET}"
  fi
  if [ -n "$MODEL_A" ] && [ -n "$MODEL_B" ]; then
    SEG_MODEL="${SEG_MODEL} ${C_DIM}-${C_RESET}"
  fi
  if [ -n "$MODEL_B" ]; then
    SEG_MODEL="${SEG_MODEL} ${C_TEAL}Executor (${MODEL_B})${C_RESET}"
  fi
else
  SEG_MODEL="${C_CYAN}${ICON_MODEL} ${MODEL_A:-Antigravity}${C_RESET}"
fi

# Workspace folder
SEG_FOLDER=""
if [ -n "$CWD" ]; then
  if [ "$CWD" = "$HOME" ]; then
    DIR_NAME="~"
  else
    DIR_NAME=$(basename "$CWD")
  fi
  SEG_FOLDER="${C_ORANGE}${ICON_FOLDER} ${DIR_NAME}${C_RESET}"
fi

# Git branch & dirty indicator
SEG_GIT=""
if [ -n "$CWD" ] && [ -d "$CWD" ]; then
  if git -C "$CWD" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    BRANCH=$(git -C "$CWD" symbolic-ref --short HEAD 2>/dev/null || git -C "$CWD" rev-parse --short HEAD 2>/dev/null || true)
    if [ -n "$BRANCH" ]; then
      DIRTY=""
      if [ -n "$(git -C "$CWD" status --porcelain --ignore-submodules -uno 2>/dev/null | head -n 1)" ]; then
        DIRTY="${C_YELLOW}*${C_RESET}"
      fi
      SEG_GIT="${C_PURPLE}${ICON_GIT} ${BRANCH}${C_RESET}${DIRTY}"
    fi
  fi
fi

# Agent state
STATE_LOWER=$(printf '%s' "$AGENT_STATE" | tr '[:upper:]' '[:lower:]')
case "$STATE_LOWER" in
  ""|idle)
    SEG_STATE="${C_GREEN}${ICON_DOT} Idle${C_RESET}"
    ;;
  working|running|thinking|planning)
    SEG_STATE="${C_CYAN}${ICON_DOT} Running${C_RESET}"
    ;;
  tool_use|tool)
    SEG_STATE="${C_YELLOW}${ICON_DOT} Tool${C_RESET}"
    ;;
  reviewing)
    SEG_STATE="${C_PURPLE}${ICON_DOT} Reviewing${C_RESET}"
    ;;
  error|failed)
    SEG_STATE="${C_RED}${ICON_DOT} Error${C_RESET}"
    ;;
  initializing|authenticating)
    STATE_CAP=$(printf '%s' "$STATE_LOWER" | awk '{print toupper(substr($0,1,1)) substr($0,2)}')
    SEG_STATE="${C_YELLOW}${ICON_DOT} ${STATE_CAP}${C_RESET}"
    ;;
  *)
    STATE_CAP=$(printf '%s' "$STATE_LOWER" | awk '{print toupper(substr($0,1,1)) substr($0,2)}')
    SEG_STATE="${C_CYAN}${ICON_DOT} ${STATE_CAP}${C_RESET}"
    ;;
esac

SEP="  ${C_DIM}│${C_RESET}  "
SEG_TIER=""
if [ -n "$PLAN_TIER" ]; then
  SEG_TIER="${C_YELLOW}${ICON_TIER} ${PLAN_TIER}${C_RESET}"
fi

LINE1_LEFT="$SEG_MODEL"
if [ -n "$SEG_TIER" ]; then
  LINE1_LEFT="${LINE1_LEFT}${SEP}${SEG_TIER}"
fi

LINE1_RIGHT=""
if [ -n "$SEG_FOLDER" ] && [ -n "$SEG_GIT" ]; then
  LINE1_RIGHT="${SEG_FOLDER}${SEP}${SEG_GIT}"
elif [ -n "$SEG_FOLDER" ]; then
  LINE1_RIGHT="$SEG_FOLDER"
elif [ -n "$SEG_GIT" ]; then
  LINE1_RIGHT="$SEG_GIT"
fi

LINE1=$(align_line "$LINE1_LEFT" "$LINE1_RIGHT" "$TERM_WIDTH")

# ── Line 2: Context │ Usage Quotas ────────────────────────── (left) │ Tasks │ Status (right)
CTX_BAR=$(render_bar "$CTX_PCT")
LINE2_LEFT="${C_WHITE}${ICON_CTX} Context${C_RESET} ${CTX_BAR} ${C_WHITE}${CTX_PCT}%${C_RESET}"
if [ -n "$CTX_TOKENS" ]; then
  TOK_COLOR="$C_GRAY"
  if [ "$EXCEEDS_200K" = "1" ]; then
    TOK_COLOR="$C_YELLOW"
  fi
  LINE2_LEFT="${LINE2_LEFT} ${TOK_COLOR}(${CTX_TOKENS})${C_RESET}"
fi

if [ -n "$QUOTAS_RAW" ]; then
  QUOTA_STR=""
  OLD_IFS="$IFS"
  IFS=','
  for entry in $QUOTAS_RAW; do
    q_used="${entry%%:*}"
    q_secs="${entry#*:}"
    q_bar=$(render_bar "$q_used")
    q_time=$(format_countdown "$q_secs")

    slot="${q_bar} ${C_WHITE}${q_used}%${C_RESET}"
    if [ -n "$q_time" ]; then
      slot="${slot} ${C_GRAY}(${ICON_CLOCK} ${q_time})${C_RESET}"
    fi

    if [ -z "$QUOTA_STR" ]; then
      QUOTA_STR="${C_WHITE}${ICON_USAGE} Usage${C_RESET} ${slot}"
    else
      QUOTA_STR="${QUOTA_STR}${SEP}${slot}"
    fi
  done
  IFS="$OLD_IFS"

  if [ -n "$QUOTA_STR" ]; then
    LINE2_LEFT="${LINE2_LEFT}${SEP}${QUOTA_STR}"
  fi
fi

TASK_COLOR="$C_GRAY"
if [ "$TASK_COUNT" -gt 0 ] 2>/dev/null; then
  TASK_COLOR="$C_YELLOW"
fi
LINE2_RIGHT="${TASK_COLOR}${ICON_TASKS} ${TASK_COUNT}${C_RESET}${SEP}${SEG_STATE}"

LINE2=$(align_line "$LINE2_LEFT" "$LINE2_RIGHT" "$TERM_WIDTH")

printf '%s\n%s\n' "$LINE1" "$LINE2"
exit 0
