#!/usr/bin/env bash
# agy-run: the only way OMP agents call the Antigravity CLI.
# Fixes model and mode per role, spaces out run starts, backs off after
# rate limiting, and stops on account problems. There is no cap on how many
# runs may be in progress at once or per hour.
set -u

refuse() { printf '{"status":"REFUSED","error":"%s"}\n' "$1"; exit 3; }

usage="usage: agy-run.sh scout|builder [--conversation <uuid>], with the prompt on stdin"
role=""
conversation=""
while [ "$#" -gt 0 ]; do
  case "$1" in
    scout|builder)
      [ -z "$role" ] || refuse "extra arguments are not allowed"
      role=$1; shift ;;
    --conversation)
      [ -z "$conversation" ] || refuse "extra arguments are not allowed"
      [ "$#" -ge 2 ] || refuse "--conversation needs a UUID"
      conversation=$2; shift 2 ;;
    *) refuse "$usage" ;;
  esac
done
[ -n "$role" ] || refuse "$usage"
re_uuid='^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
if [ -n "$conversation" ]; then
  [[ ${conversation,,} =~ $re_uuid ]] || refuse "--conversation takes a canonical UUID"
fi

case "$role" in
  scout)   model=gemini-4-hydrogen-low;  mode=plan;         timeout=15m ;;
  builder) model=gemini-4-neon-high;     mode=accept-edits; timeout=30m ;;
esac

MIN_GAP_S=${AGY_MIN_GAP_S:-10}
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
  tool_rules="$tool_rules Edit files with your file-editing tools, and edit only the files this task assigns to you; other agents may be editing the rest of this workspace at the same time, so never change, revert or reformat files outside your assignment. The only other commands you may run are \`git status\`, \`git diff\`, \`git log\` and the project's build, lint and test commands (for npm projects: \`npm run test\`, \`npm run build\`, \`npm run lint\`; for Rust projects: \`cargo build\`, \`cargo test\`, \`cargo check\`, \`cargo clippy\`, \`cargo fmt\`, each with its own options but never chained). This workspace's toolchain is already on PATH: run those commands directly, and never run \`source\` or \`.\` to load an environment script yourself."
fi
prompt="$tool_rules

$prompt"

now=$(date +%s)
if [ -f "$state/cooldown" ] && [ "$(cat "$state/cooldown")" -gt "$now" ]; then
  refuse "agy is paused after repeated rate limiting; try again later"
fi
touch "$log"
last=$(tail -n 1 "$log" | awk '{print $1}')
if [ -n "$last" ] && [ $((now - last)) -lt "$MIN_GAP_S" ]; then
  sleep $((MIN_GAP_S - (now - last)))
fi

# Headless agy starts in the current directory and inherits only exported
# variables, so a workspace whose toolchain lives outside PATH needs a script
# that exports it. bin/agy-env.map lists those workspaces: one line per entry,
# "<absolute directory prefix><TAB><absolute script>", '#' comments allowed.
# The longest matching prefix wins; only listed scripts are ever sourced.
norm_path() {
  local p=$1 drive
  p=${p//\\//}
  case "$p" in
    [A-Za-z]:/*) drive=${p%%:*}; p="/${drive,,}/${p#*:/}" ;;
  esac
  p=${p%/}
  printf '%s' "${p,,}"
}
source_workspace_env() {
  local map="$script_dir/agy-env.map" line prefix script best="" best_len=0 cwd p
  [ -f "$map" ] || return 0
  cwd=$(pwd -P 2>/dev/null) || return 0
  cwd=$(norm_path "$cwd")
  while IFS= read -r line || [ -n "$line" ]; do
    line=${line%$'\r'}
    case "$line" in ''|'#'*) continue ;; esac
    prefix=${line%%$'\t'*}
    script=${line#*$'\t'}
    [ "$script" != "$line" ] || continue
    [ -n "$prefix" ] && [ -n "$script" ] || continue
    p=$(norm_path "$prefix")
    case "$cwd" in
      "$p"|"$p"/*) ;;
      *) continue ;;
    esac
    if [ "${#p}" -gt "$best_len" ]; then best=$script; best_len=${#p}; fi
  done < "$map"
  [ -n "$best" ] || return 0
  [ -f "$best" ] || refuse "environment script is missing: $best"
  # shellcheck disable=SC1090
  . "$best"
}
source_workspace_env

echo "$(date +%s) $role" >> "$log"
agy_args=(-p "$prompt" --mode="$mode" --model "$model" --output-format json --print-timeout "$timeout")
[ -n "$conversation" ] && agy_args+=(--conversation "$conversation")
out=$(agy "${agy_args[@]}" 2>"$state/last-stderr")
code=$?

# Log the call's token usage for the tokenmunchers OMP plugin, if installed.
# Metadata only: ids, model and counters. The session file path stays local;
# the plugin uses it for pause windows and never uploads it.
# A resumed conversation reports usage cumulative over the whole conversation,
# so the record carries only what the newest turn added.
# Bash's own regex: no grep/cut quoting, which OMP's built-in shell mishandles.
# The response text can't match these, because its quotes are escaped.
usage=""; conv=""; turns=""; record=1
re_usage='"usage":\{([^}]*)\}'; re_conv='"conversation_id":"([^"]+)"'; re_turns='"num_turns":([0-9]+)'
[[ $out =~ $re_usage ]] && usage=${BASH_REMATCH[1]}
[[ $out =~ $re_conv ]] && conv=${BASH_REMATCH[1]}
[[ $out =~ $re_turns ]] && turns=${BASH_REMATCH[1]}
num() { local re="\"$1\":([0-9]+)"; if [[ $usage =~ $re ]]; then printf '%s' "${BASH_REMATCH[1]}"; else printf '0'; fi; }

in_now=$(num input_tokens); out_now=$(num output_tokens); cache_now=$(num cache_read_tokens)
in_rec=$in_now; out_rec=$out_now; cache_rec=$cache_now; delta=""
conv_lc=${conv,,}
if [ -n "$conv_lc" ] && [[ $conv_lc =~ $re_uuid ]]; then
  mkdir -p "$state/usage"
  if [ -n "$conversation" ]; then
    delta=" (delta)"
    prev="$state/usage/$conv_lc"
    if [ -f "$prev" ]; then
      p_in=""; p_out=""; p_cache=""
      read -r p_in p_out p_cache < "$prev" || true
      in_rec=$((in_now - ${p_in:-0})); out_rec=$((out_now - ${p_out:-0})); cache_rec=$((cache_now - ${p_cache:-0}))
      if [ "$in_rec" -lt 0 ] || [ "$out_rec" -lt 0 ] || [ "$cache_rec" -lt 0 ]; then
        echo "agy-run: usage counters went backwards; not recording this run" >&2
        record=0
      elif [ "$in_rec" -eq 0 ] && [ "$out_rec" -eq 0 ] && [ "$cache_rec" -eq 0 ]; then
        echo "agy-run: no new tokens since the previous turns; not recording this run" >&2
        record=0
      fi
    fi
  fi
  [ -n "$usage" ] && printf '%s %s %s\n' "$in_now" "$out_now" "$cache_now" > "$state/usage/$conv_lc"
else
  conv=""
fi

tm_dir="${script_dir:+$script_dir/../tokenmunchers}"
if [ -n "$tm_dir" ] && [ -d "$tm_dir" ] && [ -n "$usage" ] && [ -n "$conv" ] && [ "$record" = 1 ]; then
  jstr() { local bs='\' q='"' s=$1; s=${s//"$bs"/"$bs$bs"}; s=${s//"$q"/"$bs$q"}; printf '%s' "$s"; }
  rec_id=$conv
  [ -n "$turns" ] && rec_id="$conv:$turns"
  session=""
  [ -n "${PI_SESSION_ID:-}" ] && session="$session,\"session_id\":\"$(jstr "$PI_SESSION_ID")\""
  [ -n "${PI_SESSION_FILE:-}" ] && session="$session,\"session_file\":\"$(jstr "$PI_SESSION_FILE")\""
  printf '{"v":1,"source":"agy","id":"%s","ts":%s000,"provider":"google-antigravity","model":"%s","input_tokens":%s,"output_tokens":%s,"cache_read_tokens":%s%s}\n' \
    "$(jstr "$rec_id")" "$(date +%s)" "$model" "$in_rec" "$out_rec" "$cache_rec" "$session" \
    >> "$tm_dir/external-usage.jsonl" 2>/dev/null || true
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
  printf 'agy usage: model=%s input=%s cached=%s output=%s%s\n' "$model" "$in_rec" "$cache_rec" "$out_rec" "$delta"
fi
exit "$code"
