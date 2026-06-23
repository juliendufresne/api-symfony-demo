#!/usr/bin/env bash
set -euo pipefail

# ─── Guard ────────────────────────────────────────────────────────────────────

# Those variables can be set anywhere (very likely) so can't rely on [[ -v ONE COLOR ]]
[[ -z "${COLOR_LOADED:-}" ]] || return 0
readonly COLOR_LOADED=1

# ─── Constants / globals ──────────────────────────────────────────────────────

BOLD=$'\033[1m'
DARK_CYAN=$'\033[38;2;0;139;139m'
GRAY=$'\033[2m'
GREEN=$'\033[38;2;0;200;0m'
ITALIC=$'\033[3m'
RED=$'\033[38;2;200;0;0m'
RESET=$'\033[0m'
UNDERLINE=$'\033[4m'
YELLOW=$'\033[38;2;200;200;0m'

[[ -t 1 ]] || { BOLD=''; DARK_CYAN=''; GRAY=''; GREEN=''; ITALIC=''; RED=''; RESET=''; UNDERLINE=''; YELLOW=''; }

export BOLD
export DARK_CYAN
export GRAY
export GREEN
export ITALIC
export RED
export RESET
export UNDERLINE
export YELLOW
