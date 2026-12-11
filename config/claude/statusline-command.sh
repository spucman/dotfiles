#!/usr/bin/env bash
# Claude Code status line — flat/minimal style with colored text, pipe dividers,
# and a terminal-width-adaptive visual progress bar.
# Line 1: folder | branch | model [effort] | cost | duration | time | cache | [bar] remaining% left
# Line 2 (dim, optional): auto-accept/plan mode indicator — only rendered if
#                         the input JSON actually reports such a mode.

input=$(cat)

# --- truecolor support detection (falls back to nearest 256-color otherwise) ---
truecolor=0
case "$COLORTERM" in
  truecolor|24bit) truecolor=1 ;;
  *) case "$TERM" in *-256color|xterm-kitty|*direct*) truecolor=1 ;; esac ;;
esac

# fg '#rrggbb' 'nearest-256-idx' -> ANSI foreground escape
fg() {
  local hex=${1#\#}
  if [ "$truecolor" = "1" ]; then
    printf '\e[38;2;%d;%d;%dm' 0x${hex:0:2} 0x${hex:2:2} 0x${hex:4:2}
  else
    printf '\e[38;5;%sm' "$2"
  fi
}
reset()  { printf '\e[0m'; }
bold()   { printf '\e[1m'; }

cwd=$(echo "$input" | jq -r '.workspace.current_dir // .cwd // ""')

branch=$(git --git-dir="$cwd/.git" --work-tree="$cwd" --no-optional-locks symbolic-ref --short HEAD 2>/dev/null \
  || git --git-dir="$cwd/.git" --work-tree="$cwd" --no-optional-locks rev-parse --short HEAD 2>/dev/null)

model=$(echo "$input" | jq -r '.model.display_name // .model.id // "unknown"')
effort=$(echo "$input" | jq -r '.effort.level // empty')

# used_pct is computed locally against the real auto-compact trigger, not raw
# context_window_size, since Claude Code compacts extended-context (1M) models
# at ~96.7% fill, not 100%.
total_input_tokens=$(echo "$input" | jq -r '.context_window.total_input_tokens // empty')
context_window_size=$(echo "$input" | jq -r '.context_window.context_window_size // empty')

# Determine the effective auto-compact denominator (defaults to context_window_size
# itself for standard 200k-token models, since auto-compact fires at that boundary;
# extended 1M-token models default to compacting at ~96.7% of the window instead of
# 100%). An explicit override always wins, in the same precedence Claude Code itself
# uses: env var > /autocompact-persisted setting > built-in default.
effective_max="$context_window_size"
if [ -n "$context_window_size" ]; then
  override_tokens=""
  # CLAUDE_CODE_AUTO_COMPACT_WINDOW accepts plain numbers, "500k", or "1M"
  if [ -n "$CLAUDE_CODE_AUTO_COMPACT_WINDOW" ]; then
    raw="$CLAUDE_CODE_AUTO_COMPACT_WINDOW"
    override_tokens=$(awk -v r="$raw" 'BEGIN{
      v=r; mult=1
      if (v ~ /[kK]$/) { mult=1000; sub(/[kK]$/, "", v) }
      else if (v ~ /[mM]$/) { mult=1000000; sub(/[mM]$/, "", v) }
      printf "%d", v*mult
    }')
  fi
  if [ -n "$override_tokens" ] && [ "$override_tokens" -gt 0 ] 2>/dev/null; then
    effective_max="$override_tokens"
  elif [ "$context_window_size" -ge 1000000 ] 2>/dev/null; then
    effective_max=$(awk -v s="$context_window_size" 'BEGIN{printf "%d", s*0.967}')
  fi
fi

used_pct=""
if [ -n "$total_input_tokens" ] && [ -n "$effective_max" ] && [ "$effective_max" -gt 0 ] 2>/dev/null; then
  used_pct=$(awk -v u="$total_input_tokens" -v m="$effective_max" 'BEGIN{
    p = (u/m)*100
    if (p > 100) p = 100
    if (p < 0) p = 0
    printf "%.2f", p
  }')
fi

cost_usd=$(echo "$input" | jq -r '.cost.total_cost_usd // empty')
duration_ms=$(echo "$input" | jq -r '.cost.total_duration_ms // empty')
cache_hit_ratio=$(echo "$input" | jq -r '.prompt_cache.hit_ratio // empty')
cache_warm=$(echo "$input" | jq -r 'if .prompt_cache then (if .prompt_cache.warm == true then "true" else "false" end) else empty end')
cache_expires_at=$(echo "$input" | jq -r '.prompt_cache.expires_at // empty')

# --- terminal width detection ---
# Preference order: explicit field in the input JSON (if Claude Code ever adds
# one) > $COLUMNS (may be inherited from the parent shell) > `tput cols` (only
# works if stdout is a tty, which it usually is NOT for a statusline command
# piped from Claude Code) > `stty size < /dev/tty` (works if a controlling tty
# is still reachable) > hardcoded default.
term_width=$(echo "$input" | jq -r '.terminal_width // .cols // .term_width // empty')
if [ -z "$term_width" ] && [ -n "$COLUMNS" ]; then
  term_width="$COLUMNS"
fi
if [ -z "$term_width" ]; then
  term_width=$(tput cols 2>/dev/null)
fi
if [ -z "$term_width" ]; then
  term_width=$(stty size < /dev/tty 2>/dev/null | awk '{print $2}')
fi
if [ -z "$term_width" ] || ! [[ "$term_width" =~ ^[0-9]+$ ]]; then
  term_width=80
fi

# Below the *actual* minimum full-mode render width (computed further down,
# once all segment texts are known — see min_full_line_len), all other
# segments (branch/model/cost/duration/time/cache/bar) are dropped and only
# the current folder basename is shown. There is no fixed/guessed threshold
# here: it is derived from the real text of this specific session's fields.

# Rosé Pine palette (hex, nearest-256 fallback index)
HEX_ROSE='#ebbcba';    IDX_ROSE=224   # folder / project name
HEX_IRIS='#c4a7e7';    IDX_IRIS=183   # git branch
HEX_GOLD='#f6c177';    IDX_GOLD=222   # model name
HEX_FOAM='#9ccfd8';    IDX_FOAM=152   # effort bracket / cost / session duration
HEX_PINE='#31748f';    IDX_PINE=24    # cache warm / bar "plenty" stop
HEX_LOVE='#eb6f92';    IDX_LOVE=211   # cache cold / bar "low" stop
HEX_SUBTLE='#908caa';  IDX_SUBTLE=103 # last-activity time / bar bracket+label text
HEX_INACTIVE='#6e6a86';IDX_INACTIVE=60 # dividers / empty bar blocks / line2 auto-mode

COL_FOLDER="$HEX_ROSE $IDX_ROSE"
COL_BRANCH="$HEX_IRIS $IDX_IRIS"
COL_MODEL="$HEX_GOLD $IDX_GOLD"
COL_EFFORT="$HEX_FOAM $IDX_FOAM"
COL_COST="$HEX_PINE $IDX_PINE"
COL_DUR="$HEX_FOAM $IDX_FOAM"
COL_CACHE_WARM="$HEX_PINE $IDX_PINE"
COL_CACHE_COLD="$HEX_LOVE $IDX_LOVE"
COL_CACHE="$HEX_SUBTLE $IDX_SUBTLE"
COL_TIME="$HEX_SUBTLE $IDX_SUBTLE"
COL_DIV="$HEX_INACTIVE $IDX_INACTIVE"
COL_BAR_TEXT="$HEX_SUBTLE $IDX_SUBTLE"
COL_BAR_EMPTY="$HEX_INACTIVE $IDX_INACTIVE"
COL_MODE="$HEX_INACTIVE $IDX_INACTIVE"

# 3-stop gradient for the *filled* portion of the context bar, based on how
# far along that block is (0-100): Pine (plenty) -> Gold (mid) -> Love (low).
gradient_rgb() {
  local pct=$1
  # Compute hex->decimal in bash (mawk does not parse 0x.. literals in awk
  # source), then hand awk only plain decimal numbers via -v.
  awk -v p="$pct" \
      -v r0=$((16#31)) -v g0=$((16#74)) -v b0=$((16#8f)) \
      -v r1=$((16#f6)) -v g1=$((16#c1)) -v b1=$((16#77)) \
      -v r2=$((16#eb)) -v g2=$((16#6f)) -v b2=$((16#92)) \
      'BEGIN {
    # Pine  #31748f -> Gold  #f6c177 -> Love  #eb6f92
    t = p/100; if (t<0) t=0; if (t>1) t=1
    if (t <= 0.5) { f=t/0.5;      r=r0+f*(r1-r0); g=g0+f*(g1-g0); b=b0+f*(b1-b0) }
    else          { f=(t-0.5)/0.5; r=r1+f*(r2-r1); g=g1+f*(g2-g1); b=b1+f*(b2-b1) }
    printf "%d %d %d", r, g, b
  }'
}
gradient_idx() {
  # 256-color fallback: same 6x6x6-style green->yellow->red ramp as before.
  local pct=$1
  local r g
  r=$(awk -v p="$pct" 'BEGIN{printf "%d", p/100*5 + 0.5}')
  g=$(awk -v p="$pct" 'BEGIN{printf "%d", (1 - p/100)*5 + 0.5}')
  echo $((16 + 36*r + 6*g))
}
gradient_color() {
  # Emits an already-composed foreground escape for the given fill percent.
  local pct=$1
  if [ "$truecolor" = "1" ]; then
    read -r r g b <<<"$(gradient_rgb "$pct")"
    printf '\e[38;2;%d;%d;%dm' "$r" "$g" "$b"
  else
    printf '\e[38;5;%sm' "$(gradient_idx "$pct")"
  fi
}

cost_text=""
if [ -n "$cost_usd" ]; then
  cost_text=$(awk -v c="$cost_usd" 'BEGIN{printf "$%.4f", c}')
fi

dur_text=""
if [ -n "$duration_ms" ]; then
  dur_text=$(awk -v ms="$duration_ms" 'BEGIN{
    s=int(ms/1000)
    h=int(s/3600); s-=h*3600
    m=int(s/60);   s-=m*60
    if (h>0) printf "%dh %dm", h, m
    else if (m>0) printf "%dm %ds", m, s
    else printf "%ds", s
  }')
fi

cache_text=""
cache_color=$COL_CACHE
if [ "$cache_warm" = "true" ]; then
  cache_color=$COL_CACHE_WARM
  if [ -n "$cache_expires_at" ]; then
    now=$(date +%s)
    if [ "$cache_expires_at" -gt "$now" ]; then
      cold_at=$(date -r "$cache_expires_at" +%H:%M:%S 2>/dev/null || date -d "@${cache_expires_at}" +%H:%M:%S 2>/dev/null)
      cache_text="warm (cold at ${cold_at})"
    else
      cache_text="warm"
    fi
  else
    cache_text="warm"
  fi
elif [ "$cache_warm" = "false" ]; then
  cache_color=$COL_CACHE_COLD
  cache_text="cold"
fi
if [ -n "$cache_hit_ratio" ]; then
  hit_pct=$(awk -v r="$cache_hit_ratio" 'BEGIN{printf "%.0f%%", r*100}')
  if [ -n "$cache_text" ]; then
    cache_text="cache ${cache_text} ${hit_pct}"
  else
    cache_text="cache ${hit_pct}"
  fi
elif [ -n "$cache_text" ]; then
  cache_text="cache ${cache_text}"
fi

activity_time=$(date +%H:%M)

# --- project path segment: adaptively shows basename -> shortened path ->
# full absolute path, depending on how much width is left over once every
# other segment (and a modest min-width reservation for the context bar)
# is accounted for. Never truncates mid-component: it only drops whole
# leading path components, prefixing the remainder with "...".
divider_plain=" | "

rest_plain=""
[ -n "$branch" ] && rest_plain+="${divider_plain}${branch}"
if [ -n "$model" ]; then
  rest_plain+="${divider_plain}${model}"
  [ -n "$effort" ] && rest_plain+=" [${effort}]"
fi
[ -n "$cost_text" ] && rest_plain+="${divider_plain}${cost_text}"
[ -n "$dur_text" ] && rest_plain+="${divider_plain}${dur_text}"
rest_plain+="${divider_plain}${activity_time}"
[ -n "$cache_text" ] && rest_plain+="${divider_plain}${cache_text}"

# number of dividers among the non-folder segments above (one "|" per divider)
divider_count=$(printf '%s' "$rest_plain" | tr -cd '|' | wc -c)

# reserve enough room for the bar to render at its floor width (10) plus
# brackets/suffix/margin, so the path never eats into the bar's minimum.
bar_reserved=0
if [ -n "$used_pct" ]; then
  left_pct_est=$(echo "$used_pct" | awk '{printf "%.0f", 100 - $1}')
  suffix_est=" ${left_pct_est}% left"
  bar_reserved=$(( ${#divider_plain} + 10 + 2 + ${#suffix_est} + 2 ))
fi

# --- narrow-terminal fallback: minimal mode ---
# Compute the actual minimum possible full-mode render length: basename
# folder + all other segment text (rest_plain, already built above) + the
# bar reserved at its floor width of 10 (bar_reserved, already computed
# above; 0 when there's no context-window bar to show). If the terminal is
# narrower than that, full mode would overflow no matter how path/bar
# shrinking is done, so skip straight to folder-basename-only. This replaces
# any fixed/guessed width threshold with one derived from this session's
# real field values (branch/model/effort/cost/duration/cache text lengths).
folder_min=$(basename "$cwd")
min_full_line_len=$(( ${#folder_min} + ${#rest_plain} + bar_reserved ))
if [ "$term_width" -lt "$min_full_line_len" ]; then
  printf '%s%s%s%s' "$(bold)" "$(fg $COL_FOLDER)" "${folder_min}" "$(reset)"
  exit 0
fi

margin=1
path_budget=$(( term_width - ${#rest_plain} - bar_reserved - margin ))
if [ "$path_budget" -lt 1 ]; then path_budget=1; fi

folder=$(basename "$cwd")
if [ -n "$cwd" ]; then
  if [ ${#cwd} -le "$path_budget" ]; then
    folder="$cwd"
  else
    IFS='/' read -ra _path_parts <<< "$cwd"
    n=${#_path_parts[@]}
    found=""
    for ((numdrop = 0; numdrop < n - 1; numdrop++)); do
      start=$((1 + numdrop))
      sub=$(IFS=/; echo "${_path_parts[*]:start}")
      candidate=".../${sub}"
      if [ ${#candidate} -le "$path_budget" ]; then
        folder="$candidate"
        found="true"
        break
      fi
    done
    if [ -z "$found" ]; then
      # even ".../basename" doesn't fit within budget: accept overflow
      # rather than truncate mid-word, and drop the ellipsis prefix too.
      folder=$(basename "$cwd")
    fi
  fi
fi

# --- pre-render width accounting (plain text, no escapes) ---
# Priority order for distributing available term_width:
#   1) path segment (already resolved above via path_budget)
#   2) context bar, up to a max of 70 cols
#   3) whatever is left over -> extra divider padding (capped at +2/side)
bar_present=""
[ -n "$used_pct" ] && bar_present="true"

if [ -n "$bar_present" ]; then
  left_pct=$(echo "$used_pct" | awk '{printf "%.0f", 100 - $1}')
  suffix=" ${left_pct}% left"
  pre_bar_len=$(( ${#folder} + ${#rest_plain} + ${#divider_plain} ))
  reserved=$((2 + ${#suffix} + 2))
  bar_width=$((term_width - pre_bar_len - reserved))
  if [ "$bar_width" -lt 10 ]; then bar_width=10; fi
  if [ "$bar_width" -gt 70 ]; then bar_width=70; fi
  final_len=$((pre_bar_len + 2 + bar_width + ${#suffix}))
  total_dividers=$((divider_count + 1))
else
  final_len=$(( ${#folder} + ${#rest_plain} ))
  total_dividers=$divider_count
fi

leftover=$((term_width - final_len))
if [ "$leftover" -lt 0 ]; then leftover=0; fi

pad_extra=0
if [ "$total_dividers" -gt 0 ]; then
  pad_extra=$((leftover / (total_dividers * 2)))
fi
if [ "$pad_extra" -lt 0 ]; then pad_extra=0; fi
if [ "$pad_extra" -gt 2 ]; then pad_extra=2; fi

div_pad=$(printf '%*s' "$((1 + pad_extra))" '')
DIV="$(reset)$(fg $COL_DIV)${div_pad}|${div_pad}$(reset)"

out=""

if [ -n "$folder" ]; then
  out+="$(bold)$(fg $COL_FOLDER)${folder}$(reset)"
fi

if [ -n "$branch" ]; then
  out+="${DIV}$(fg $COL_BRANCH)${branch}$(reset)"
fi

if [ -n "$model" ]; then
  out+="${DIV}$(fg $COL_MODEL)${model}$(reset)"
  if [ -n "$effort" ]; then
    out+=" $(fg $COL_EFFORT)[${effort}]$(reset)"
  fi
fi

if [ -n "$cost_text" ]; then
  out+="${DIV}$(fg $COL_COST)${cost_text}$(reset)"
fi

if [ -n "$dur_text" ]; then
  out+="${DIV}$(fg $COL_DUR)${dur_text}$(reset)"
fi

out+="${DIV}$(fg $COL_TIME)${activity_time}$(reset)"

if [ -n "$cache_text" ]; then
  out+="${DIV}$(fg $cache_color)${cache_text}$(reset)"
fi

# --- context bar: width adapts to terminal size ---
# bar_width/suffix were already computed above (pre-render width accounting)
# together with the divider padding, so the priority order (path -> bar ->
# divider padding) is respected without recomputing here.
if [ -n "$bar_present" ]; then
  pre_bar_out="${out}${DIV}"

  filled=$(echo "$used_pct" | awk -v w="$bar_width" '{printf "%d", ($1/100)*w + 0.5}')
  if [ "$filled" -gt "$bar_width" ]; then filled=$bar_width; fi
  empty=$((bar_width - filled))

  bar=""
  for ((i = 1; i <= filled; i++)); do
    block_pct=$(( (i * 100) / bar_width ))
    bar+="$(gradient_color "$block_pct")"
    bar+="█"
  done
  bar+=$(fg $COL_BAR_EMPTY)
  for ((i = 1; i <= empty; i++)); do bar+="█"; done
  bar+=$(reset)

  bar_text="[${bar}$(fg $COL_BAR_TEXT)]${suffix}$(reset)"
  out="${pre_bar_out}${bar_text}"
fi

# --- optional second line: auto-accept / plan mode indicator ---
# No field for this is documented in the current Claude Code statusline input
# schema, so this defensively checks a few plausible field names/values. If
# none of them are present, line 2 is omitted entirely (no trailing blank line).
mode_val=$(echo "$input" | jq -r '.mode // .permission_mode // .permissionMode // empty')
auto_accept_val=$(echo "$input" | jq -r 'if .auto_accept == true or .autoAccept == true or .auto_accept_edits == true or .autoAcceptEdits == true then "true" else empty end')

show_mode_line=""
case "$mode_val" in
  auto_accept|autoAccept|acceptEdits|bypassPermissions|plan|planMode|plan_mode)
    show_mode_line="true"
    ;;
esac
[ -n "$auto_accept_val" ] && show_mode_line="true"

line2=""
if [ -n "$show_mode_line" ]; then
  line2=$'\n'"$(fg $COL_MODE)▶▶ auto mode on (shift+tab to cycle) · ← for agents$(reset)"
fi

printf '%s%s' "$out" "$line2"
