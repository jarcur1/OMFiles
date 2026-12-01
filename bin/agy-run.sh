#!/usr/bin/env bash
# agy-run: the only way OMP agents call the Antigravity CLI.
# Caps concurrency (3 runs at a time across all roles and sessions), fixes
# model and mode per role, guards against runaway loops, and stops on
# account problems.
set -u

refuse() { printf '{"status":"REFUSED","error":"%s"}\n' "$1"; exit 3; }

role="${1:-}"
case "$role" in
  scout)   model=gemini-4-hydrogen-low;  mode=plan;         timeout=15m ;;
  builder) model=gemini-4-neon-high;     mode=accept-edits; timeout=30m ;;
  *) refuse "usage: agy-run.sh scout|builder, with the prompt on stdin" ;;
esac
[ "$#" -eq 1 ] || refuse "extra arguments are not allowed"

MAX_CONCURRENT=${AGY_MAX_CONCURRENT:-3}
MIN_GAP_S=${AGY_MIN_GAP_S:-10}
MAX_PER_HOUR=${AGY_MAX_PER_HOUR:-60}
COOLDOWN_S=${AGY_COOLDOWN_S:-900}

# OMP's built-in shell may run this without HOME set, so locate the state
# folder from this script's own path (~/.omp/agent/bin -> ~/.omp/agy-rate).
script_dir=$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" 2>/dev/null && pwd)
if [ -n "$script_dir" ] && [ -d "$script_dir/../.." ]; then
  state="$script_dir/../../agy-rate"
else
  state="${HOME:-${USERPROFILE:-.}}/.omp/agy-rate"
fi
mkdir -p "$state"
log="$state/runs.log"

[ -f "$state/STOP" ] && refuse "agy is stopped after a possible account problem; check your Antigravity account, then delete $state/STOP"

prompt="$(cat)"
[ -n "$prompt" ] || refuse "empty prompt"

# agy's safety check blocks commands it doesn't recognise (such as PowerShell's
# Get-ChildItem) in headless mode, which ends the run with an empty answer.
# Steer the engine to commands it recognises and the allow-list permits.
tool_rules="Tool rules for this task: to list files, run \`git ls-files\`; to search code, run \`git grep -n <pattern>\`; to read a file, use your file viewer. Do not use Get-ChildItem, find, dir, or other shell commands; they are blocked and will end your turn. Run one command at a time: never chain commands with &&, ||, ; or |, and never redirect output. Keep every argument, including git grep patterns, free of the characters | & ; < > \` and \$: search for one plain word or identifier per git grep (no alternation like a\\|b, no anchors like ^ or \$), and run separate git grep commands for separate names. A command containing those characters is blocked and ends your turn."
if [ "$role" = builder ]; then
  tool_rules="$tool_rules Edit files with your file-editing tools, and edit only the files this task assigns to you; other agents may be editing the rest of this workspace at the same time, so never change, revert or reformat files outside your assignment. The only other commands you may run are \`git status\`, \`git diff\`, \`git log\` and the project's build, lint and test commands (for npm projects: \`npm run test\`, \`npm run build\`, \`npm run lint\`; for Rust projects: \`cargo build\`, \`cargo test\`, \`cargo check\`, \`cargo clippy\`, \`cargo fmt --check\`, each with its own options but never chained)."
fi
prompt="$tool_rules

$prompt"

# At most MAX_CONCURRENT runs at once, shared by all roles and OMP sessions.
# Each run claims a numbered slot; mkdir is atomic. A slot older than
# 40 minutes is treated as stale. If every slot is busy, refuse at once.
lock=""
for i in $(seq 1 "$MAX_CONCURRENT"); do
  slot="$state/slot-$i"
  if [ -d "$slot" ] && [ -n "$(find "$slot" -maxdepth 0 -mmin +40 2>/dev/null)" ]; then rmdir "$slot" 2>/dev/null; fi
  if mkdir "$slot" 2>/dev/null; then lock="$slot"; break; fi
done
[ -n "$lock" ] || refuse "$MAX_CONCURRENT agy runs are already in progress"
trap 'rmdir "$lock" 2>/dev/null' EXIT

now=$(date +%s)
if [ -f "$state/cooldown" ] && [ "$(cat "$state/cooldown")" -gt "$now" ]; then
  refuse "agy is paused after repeated rate limiting; try again later"
fi
touch "$log"
hour=$(awk -v t=$((now - 3600)) '$1 > t' "$log" | wc -l)
[ "$hour" -lt "$MAX_PER_HOUR" ] || refuse "hourly agy limit reached ($MAX_PER_HOUR)"
last=$(tail -n 1 "$log" | awk '{print $1}')
if [ -n "$last" ] && [ $((now - last)) -lt "$MIN_GAP_S" ]; then
  sleep $((MIN_GAP_S - (now - last)))
fi

echo "$(date +%s) $role" >> "$log"
out=$(agy -p "$prompt" --mode="$mode" --model "$model" --output-format json --print-timeout "$timeout" 2>"$state/last-stderr")
code=$?

# Log the call's token usage for the tokenmunchers OMP plugin, if installed.
# Metadata only: ids, model and counters. The session file path stays local;
# the plugin uses it for pause windows and never uploads it.
# Bash's own regex: no grep/cut quoting, which OMP's built-in shell mishandles.
# The response text can't match these, because its quotes are escaped.
usage=""; conv=""
re_usage='"usage":\{([^}]*)\}'; re_conv='"conversation_id":"([^"]+)"'
[[ $out =~ $re_usage ]] && usage=${BASH_REMATCH[1]}
[[ $out =~ $re_conv ]] && conv=${BASH_REMATCH[1]}
num() { local re="\"$1\":([0-9]+)"; if [[ $usage =~ $re ]]; then printf '%s' "${BASH_REMATCH[1]}"; else printf '0'; fi; }

tm_dir="${script_dir:+$script_dir/../tokenmunchers}"
if [ -n "$tm_dir" ] && [ -d "$tm_dir" ]; then
  jstr() { local bs='\' q='"' s=$1; s=${s//"$bs"/"$bs$bs"}; s=${s//"$q"/"$bs$q"}; printf '%s' "$s"; }
  if [ -n "$usage" ] && [ -n "$conv" ]; then
    session=""
    [ -n "${PI_SESSION_ID:-}" ] && session="$session,\"session_id\":\"$(jstr "$PI_SESSION_ID")\""
    [ -n "${PI_SESSION_FILE:-}" ] && session="$session,\"session_file\":\"$(jstr "$PI_SESSION_FILE")\""
    printf '{"v":1,"source":"agy","id":"%s","ts":%s000,"provider":"google-antigravity","model":"%s","input_tokens":%s,"output_tokens":%s,"cache_read_tokens":%s%s}\n' \
      "$(jstr "$conv")" "$(date +%s)" "$model" "$(num input_tokens)" "$(num output_tokens)" "$(num cache_read_tokens)" "$session" \
      >> "$tm_dir/external-usage.jsonl" 2>/dev/null || true
  fi
fi
all=$(printf '%s\n' "$out" | cat - "$state/last-stderr")

if printf '%s' "$all" | grep -qiE 'terms of service|suspended|account (is )?(locked|disabled)'; then
  date > "$state/STOP"
  refuse "agy reported a possible account problem; all agy runs are stopped until you delete $state/STOP"
fi
if [ "$code" -ne 0 ] && printf '%s' "$all" | grep -qiE 'RESOURCE_EXHAUSTED|"code": ?429|resource has been exhausted'; then
  echo $(( $(date +%s) + COOLDOWN_S )) > "$state/cooldown"
fi
printf '%s\n' "$out"
# A short last line, so the token counts stay visible when a long reply is cut off.
if [ -n "$usage" ]; then
  printf 'agy usage: model=%s input=%s cached=%s output=%s\n' "$model" "$(num input_tokens)" "$(num cache_read_tokens)" "$(num output_tokens)"
fi
exit "$code"
