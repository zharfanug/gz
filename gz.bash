#!/usr/bin/env bash
# gz v1.0.0 - https://github.com/zharfanug/gz
# SPDX-License-Identifier: GPL-3.0-or-later

TOOL_NAME=gz
TOOL_REPO=zharfanug/gz
TOOL_VERSION=1.0.0

# Logging and colors.

LOG_FILE=${LOG_FILE:-/tmp/${TOOL_NAME}.log}
LOG_TO_FILE=${LOG_TO_FILE:-false}

# shellcheck disable=SC2034
if [ -t 2 ]; then
  ESC=$(printf '\033')
  R="${ESC}[1;31m"
  G="${ESC}[1;32m"
  Y="${ESC}[1;33m"
  B="${ESC}[1;34m"
  DIM="${ESC}[2m"
  C0="${ESC}[0m"
else
  R='' G='' Y='' B='' DIM='' C0=''
fi

log_format() {
  _zn_level=$1
  shift
  _zn_ts=$(date '+%Y-%m-%d %H:%M:%S %z')
  _zn_msg="$_zn_ts - $_zn_level : $*"

  case $_zn_level in
    WARN)  printf '%s\n' "$_zn_ts - ${Y}WARN${C0} : $*" >&2 ;;
    ERROR) printf '%s\n' "$_zn_ts - ${R}ERROR${C0} : $*" >&2 ;;
    *)     printf '%s\n' "$_zn_msg" ;;
  esac

  if [ "$LOG_TO_FILE" = "true" ]; then
    printf '%s\n' "$_zn_msg" >>"$LOG_FILE"
  fi
}

log()       { log_format INFO "$@"; }
log_warn()  { log_format WARN "$@"; }
log_error() { log_format ERROR "$@"; }

die() {
  log_error "$@"
  exit 1
}

# Dependency guards.

require_cmd() {
  command -v "$1" >/dev/null 2>&1 || die "Required command not found: $1"
}

require_cmd_list() {
  for _zn_cmd do
    require_cmd "$_zn_cmd"
  done
}

is_root() {
  [ "$(id -u)" -eq 0 ]
}

# Downloading release assets and verifying checksums.

# Where release assets come from. ZN_DL_BASE may point to a URL or to a local
# directory holding the same files (offline install).
zn_asset_base() {
  printf '%s\n' "${ZN_DL_BASE:-https://github.com/${TOOL_REPO}/releases/latest/download}"
}

# download URL OUTPUT: curl, falling back to wget. Returns non-zero on failure.
download() {
  _zn_url=$1
  _zn_out=$2

  if command -v curl >/dev/null 2>&1; then
    curl -fsSL --connect-timeout 5 --max-time 60 -o "$_zn_out" "$_zn_url"
  elif command -v wget >/dev/null 2>&1; then
    wget -qO "$_zn_out" --timeout=10 --tries=1 "$_zn_url"
  else
    log_error "Neither curl nor wget is available, please install one of them"
    return 1
  fi
}

# fetch_asset NAME OUTPUT: get one release asset from zn_asset_base.
fetch_asset() {
  _zn_base=$(zn_asset_base)
  if [ -d "$_zn_base" ]; then
    cp "$_zn_base/$1" "$2" 2>/dev/null
  else
    download "$_zn_base/$1" "$2"
  fi
}

# sha256_of FILE: prints the hash, or nothing if no sha256 tool exists.
sha256_of() {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$1" | awk '{print $1}'
  elif command -v shasum >/dev/null 2>&1; then
    shasum -a 256 "$1" | awk '{print $1}'
  elif command -v sha256 >/dev/null 2>&1; then
    sha256 -q "$1"
  fi
}

# verify_sha256 FILE HASH_FILE: 0 = verified or skipped (with warning),
# 1 = mismatch.
verify_sha256() {
  _zn_expected=$(awk '{print $1; exit}' "$2" 2>/dev/null)
  if [ -z "$_zn_expected" ]; then
    log_warn "Checksum file is empty, checksum NOT verified"
    return 0
  fi

  _zn_actual=$(sha256_of "$1")
  if [ -z "$_zn_actual" ]; then
    log_warn "No sha256 tool found (sha256sum/shasum/sha256), checksum NOT verified"
    return 0
  fi

  if [ "$_zn_expected" != "$_zn_actual" ]; then
    log_error "Checksum mismatch for ${1##*/} (expected $_zn_expected, got $_zn_actual)"
    return 1
  fi

  log "Checksum verified"
}

# Installing a tool: /opt/<tool> as root, ~/.local/<tool> otherwise.

zn_default_prefix() {
  if is_root; then
    printf '%s\n' "/opt/$TOOL_NAME"
  else
    printf '%s\n' "$HOME/.local/$TOOL_NAME"
  fi
}

# bash build if bash exists, POSIX sh build otherwise.
zn_variant() {
  if command -v bash >/dev/null 2>&1; then
    printf 'bash\n'
  else
    printf 'sh\n'
  fi
}

# zn_realdir DIR: physical path (symlinks and trailing slashes resolved),
# empty if DIR doesn't exist.
zn_realdir() {
  (cd "$1" 2>/dev/null && pwd -P)
}

# zn_path_hint BIN_DIR: warn only when typing the tool's name would NOT run
# the copy in BIN_DIR: either BIN_DIR isn't in PATH, or another copy of the
# tool comes earlier in PATH.
zn_path_hint() {
  _zn_bin=$1
  _zn_want=$(zn_realdir "$_zn_bin")
  _zn_first=
  _zn_first_dir=
  _zn_in_path=

  _zn_old_ifs=$IFS
  IFS=:
  set -f
  for _zn_d in $PATH; do
    [ -n "$_zn_d" ] || continue
    _zn_real=$(zn_realdir "$_zn_d")
    [ -n "$_zn_real" ] || continue
    if [ -z "$_zn_first" ] && [ -f "$_zn_d/$TOOL_NAME" ] && [ -x "$_zn_d/$TOOL_NAME" ]; then
      _zn_first=$_zn_d/$TOOL_NAME
      _zn_first_dir=$_zn_real
    fi
    [ "$_zn_real" = "$_zn_want" ] && _zn_in_path=1
  done
  set +f
  IFS=$_zn_old_ifs

  if [ -n "$_zn_in_path" ]; then
    [ "$_zn_first_dir" = "$_zn_want" ] && return 0
    log_warn "$_zn_first comes earlier in your PATH, so '$TOOL_NAME' runs that copy, not $_zn_bin/$TOOL_NAME"
    log_warn "Move $_zn_bin before $(dirname "$_zn_first") in PATH, or remove the other copy"
    return 0
  fi

  if [ -f "$HOME/.bashrc" ]; then
    # shellcheck disable=SC2088
    _zn_rc="~/.bashrc"
  else
    # shellcheck disable=SC2088
    _zn_rc="~/.profile"
  fi

  log_warn "$_zn_bin is not in your PATH. Add it with:"
  # shellcheck disable=SC2016
  printf '\n  echo '\''export PATH="%s:$PATH"'\'' >> %s\n\n' "$_zn_bin" "$_zn_rc" >&2
  log_warn "Then open a new shell. Install as root to get a /usr/local/bin/$TOOL_NAME link for all users instead."
  if [ -n "$_zn_first" ]; then
    log_warn "Until then, '$TOOL_NAME' runs $_zn_first"
  fi
}

# zn_install_files [PREFIX]: download, verify and swap in the latest release,
# and (as root) link it. The part of an install an old copy runs during -U,
# so keep it small and stable. Everything else belongs in zn_post_update.
zn_install_files() {
  _zn_prefix=${1:-$(zn_default_prefix)}
  _zn_variant=$(zn_variant)
  _zn_asset="$TOOL_NAME.$_zn_variant"
  _zn_bin_dir="$_zn_prefix/bin"
  _zn_target="$_zn_bin_dir/$TOOL_NAME"

  _zn_tmp=$(mktemp -d 2>/dev/null) || die "Could not create a temporary directory"
  # shellcheck disable=SC2064
  trap "rm -rf '$_zn_tmp'" EXIT INT TERM

  log "Downloading $_zn_asset from $(zn_asset_base)"
  fetch_asset "$_zn_asset" "$_zn_tmp/$_zn_asset" || die "Failed to download $_zn_asset"

  if fetch_asset "$_zn_asset.sha256" "$_zn_tmp/$_zn_asset.sha256"; then
    verify_sha256 "$_zn_tmp/$_zn_asset" "$_zn_tmp/$_zn_asset.sha256" || die "Aborting install, nothing was changed"
  else
    log_warn "Could not get $_zn_asset.sha256, checksum NOT verified"
  fi

  mkdir -p "$_zn_bin_dir" || die "Could not create $_zn_bin_dir"
  if is_root; then
    # Explicit modes: a hardened umask (e.g. 027) would otherwise leave
    # these 750 and block other users from running the tool.
    chmod 755 "$_zn_prefix" "$_zn_bin_dir" || die "Could not set permissions on $_zn_prefix"
  fi

  # Copy beside the target, then rename: replaces atomically, even while
  # the old copy is running (self-update).
  cp "$_zn_tmp/$_zn_asset" "$_zn_target.new" || die "Could not write to $_zn_bin_dir"
  chmod 755 "$_zn_target.new"
  mv -f "$_zn_target.new" "$_zn_target" || die "Could not install $_zn_target"
  log "Installed $_zn_target ($_zn_variant build)"

  if is_root; then
    ln -sf "$_zn_target" "/usr/local/bin/$TOOL_NAME" || die "Could not link /usr/local/bin/$TOOL_NAME"
    log "Linked /usr/local/bin/$TOOL_NAME"
  fi

  rm -rf "$_zn_tmp"
  trap - EXIT INT TERM
}

# zn_install: fresh install from install.sh (always the newest code).
zn_install() {
  zn_install_files
  is_root || zn_path_hint "$(zn_default_prefix)/bin"
}

# Self-update (-U).

# zn_ver_gt A B: true if version A is newer than B (X.Y.Z, optional "v").
zn_ver_gt() {
  awk -v a="${1#v}" -v b="${2#v}" 'BEGIN {
    na = split(a, x, "."); nb = split(b, y, ".")
    n = na > nb ? na : nb
    for (i = 1; i <= n; i++) {
      if (x[i] + 0 > y[i] + 0) exit 0
      if (x[i] + 0 < y[i] + 0) exit 1
    }
    exit 1
  }'
}

zn_latest_version() {
  _zn_vf=$(mktemp 2>/dev/null) || return 1
  if fetch_asset VERSION "$_zn_vf"; then
    tr -d ' \r\n' <"$_zn_vf"
    rm -f "$_zn_vf"
  else
    rm -f "$_zn_vf"
    return 1
  fi
}

zn_self_update() {
  _zn_self=$(readlink -f "$0" 2>/dev/null) || _zn_self=$0
  _zn_prefix=${_zn_self%/bin/*}

  if [ "$_zn_self" != "$_zn_prefix/bin/$TOOL_NAME" ]; then
    die "$_zn_self is not an installed copy, use the install script instead"
  fi

  if [ ! -w "$_zn_prefix/bin" ]; then
    case $_zn_prefix in
      /opt/*) die "No write access to $_zn_prefix/bin, run as root: sudo $TOOL_NAME -U" ;;
      *) die "No write access to $_zn_prefix/bin, run -U as the user who installed it" ;;
    esac
  fi

  _zn_latest=$(zn_latest_version) || die "Could not get the latest version"
  case $_zn_latest in
    ''|*[!0-9.]*|.*|*.|*..*) die "Got an invalid latest version ('$(printf '%.40s' "$_zn_latest")'), check your network or proxy" ;;
  esac

  if ! zn_ver_gt "$_zn_latest" "$TOOL_VERSION"; then
    log "$TOOL_NAME v$TOOL_VERSION is up to date"
    return 0
  fi

  log "Updating $TOOL_NAME v$TOOL_VERSION -> v$_zn_latest"
  zn_install_files "$_zn_prefix"

  _zn_new="$_zn_prefix/bin/$TOOL_NAME"
  _zn_now=$("$_zn_new" -v 2>/dev/null)
  if [ "$_zn_now" != "$TOOL_NAME v$_zn_latest" ]; then
    die "Update finished but the installed copy reports '${_zn_now:-nothing}', expected v$_zn_latest"
  fi

  # Hand over: the rest of the update runs in the NEW version's code.
  exec "$_zn_new" --post-update "$TOOL_VERSION"
}

# zn_post_update OLD_VERSION: runs in the new copy right after -U swapped it
# in. Tools can define tool_post_update OLD_VERSION for config migrations,
# service restarts, cleanup.
zn_post_update() {
  _zn_old=$1
  [ -n "$_zn_old" ] || die "--post-update needs the previous version"

  _zn_self=$(readlink -f "$0" 2>/dev/null) || _zn_self=$0
  _zn_prefix=${_zn_self%/bin/*}

  if command -v tool_post_update >/dev/null 2>&1; then
    tool_post_update "$_zn_old" \
      || die "Post-update step failed, fix the problem and run: $TOOL_NAME --post-update $_zn_old"
  fi

  is_root || zn_path_hint "$_zn_prefix/bin"
  log "Updated to v$TOOL_VERSION"
}

# Options every tool shares. Each tool defines show_help and calls
# zn_common_opt "$@" before parsing its own arguments.

zn_help_common() {
  cat <<EOF
  -U            Update to the latest release
  -v, --version Show version
  -h, --help    Show this help
EOF
}

zn_common_opt() {
  case $1 in
    -h|--help)
      show_help
      exit 0
      ;;
    -v|--version)
      printf '%s v%s\n' "$TOOL_NAME" "$TOOL_VERSION"
      exit 0
      ;;
    -U)
      zn_self_update
      exit $?
      ;;
    --post-update)
      # Internal, not in help: run by the previous version after -U.
      zn_post_update "$2"
      exit $?
      ;;
  esac
}

# Helpers shared by gz subcommands.

# confirm PROMPT [DEFAULT]: DEFAULT is y or n. -y (SKIP_PROMPT=true) skips
# the question. With no answer to read (stdin closed / not a terminal) the
# answer is "no", so nothing happens unattended without -y.
confirm() {
  _prompt=$1
  _default=${2:-y}

  [ "${SKIP_PROMPT:-false}" = "true" ] && return 0

  if [ "$_default" = "n" ]; then
    printf '%s (y/N): ' "$_prompt"
  else
    printf '%s (Y/n): ' "$_prompt"
  fi

  if ! read -r _answer; then
    printf '\n'
    log_warn "No answer (input is not a terminal), use -y to skip the question"
    return 1
  fi

  case $_answer in
    y|Y|yes|YES) return 0 ;;
    n|N|no|NO) return 1 ;;
    "") [ "$_default" = "y" ] ;;
    *) return 1 ;;
  esac
}

require_git_identity() {
  if [ -z "$(git config user.name)" ] || [ -z "$(git config user.email)" ]; then
    log_error "Git user.name and user.email must be set before committing:"
    log_error "  git config --global user.name \"Your Name\""
    log_error "  git config --global user.email \"you@example.com\""
    exit 1
  fi
}

require_repo() {
  git rev-parse --git-dir >/dev/null 2>&1 || die "Not a git repository (run: $TOOL_NAME init)"
}

current_branch() {
  git symbolic-ref --short HEAD 2>/dev/null || die "Not on a branch (detached HEAD)"
}

# push_remote REF [--force]: push REF to origin if there is one. Never fails
# the caller: a missing or unreachable remote only warns.
push_remote() {
  _ref=$1
  _force=${2:-}

  if ! git remote get-url origin >/dev/null 2>&1; then
    log "No origin remote, skipping push of '$_ref'"
    return 0
  fi

  if ! git ls-remote origin >/dev/null 2>&1; then
    log_warn "Origin is not reachable. Fix access, then run:"
    log_warn "  git push ${_force:+--force }origin $_ref"
    return 0
  fi

  log "Pushing '$_ref' to origin${_force:+ (force)}"
  # shellcheck disable=SC2086
  if ! git push $_force origin "$_ref"; then
    log_warn "Push failed. Fix access, then run:"
    log_warn "  git push ${_force:+--force }origin $_ref"
  fi
}

# tag_latest: move tag 'latest' to HEAD and force-push it (-l).
tag_latest() {
  git tag -f latest >/dev/null || die "Could not move tag 'latest'"
  log "Moved tag 'latest' to $(git rev-parse --short HEAD)"
  push_remote latest --force
}

# parse_args USAGE_FN ALLOWED ARG...: parse a subcommand's arguments.
# ALLOWED lists the options it accepts, from: y (-y, skip confirmation),
# l (-l/--latest, also move the 'latest' tag). -h always works.
# Sets SKIP_PROMPT, TAG_LATEST, ARGC and ARG1..ARG3.
parse_args() {
  _usage_fn=$1
  _allowed=" $2 "
  shift 2
  SKIP_PROMPT=false
  TAG_LATEST=false
  ARGC=0
  ARG1='' ARG2='' ARG3=''
  while [ $# -gt 0 ]; do
    case $1 in
      -h|--help) "$_usage_fn"; exit 0 ;;
      -y) parse_allowed y "$1"; SKIP_PROMPT=true ;;
      -l|--latest) parse_allowed l "$1"; TAG_LATEST=true ;;
      --) shift; break ;;
      -*) parse_bad_opt "$1" ;;
      *) parse_push_arg "$1" ;;
    esac
    shift
  done
  for _a do
    parse_push_arg "$_a"
  done
}

parse_allowed() {
  case $_allowed in
    *" $1 "*) ;;
    *) parse_bad_opt "$2" ;;
  esac
}

parse_bad_opt() {
  log_error "Unknown option: $1"
  "$_usage_fn" >&2
  exit 1
}

parse_push_arg() {
  ARGC=$((ARGC + 1))
  case $ARGC in
    1) ARG1=$1 ;;
    2) ARG2=$1 ;;
    3) ARG3=$1 ;;
    *) die "Too many arguments" ;;
  esac
}

# gz init: create a repo on branch main with the standard .gitignore entries.

GZ_GITIGNORE='.*/
!.gitignore
!.gitmodules
.env
*.code-workspace'

cmd_init_usage() {
  cat <<EOF
Usage: $TOOL_NAME init

Initialize a git repository in the current directory (if there isn't one),
on branch main, and make sure .gitignore starts with the standard entries:

$(printf '%s\n' "$GZ_GITIGNORE" | sed 's/^/  /')

No commit, no push.
EOF
}

cmd_init() {
  parse_args cmd_init_usage "" "$@"
  [ "$ARGC" -eq 0 ] || die "init takes no arguments"

  if git rev-parse --git-dir >/dev/null 2>&1; then
    log "Already a git repository, skipping git init"
  else
    log "Initializing git repository on branch main"
    git init -q . || die "git init failed"
    git symbolic-ref HEAD refs/heads/main
  fi

  if [ ! -f .gitignore ]; then
    log "Creating .gitignore"
    printf '%s\n' "$GZ_GITIGNORE" >.gitignore
    return 0
  fi

  _missing=$(printf '%s\n' "$GZ_GITIGNORE" | while IFS= read -r _line; do
    grep -qxF -- "$_line" .gitignore || printf '%s\n' "$_line"
  done)

  if [ -z "$_missing" ]; then
    log ".gitignore already has the standard entries"
    return 0
  fi

  log "Adding missing standard entries to the top of .gitignore"
  _tmp=$(mktemp) || die "Could not create a temporary file"
  { printf '%s\n' "$_missing"; cat .gitignore; } >"$_tmp" && cat "$_tmp" >.gitignore
  rm -f "$_tmp"
}

# gz update: commit everything and push (optionally move tag 'latest').

cmd_update_usage() {
  cat <<EOF
Usage: $TOOL_NAME update [-y] [-l] [COMMIT_MESSAGE]

Stage and commit all changes (default message: "minor update"), then push
the current branch to origin (skipped if there is no origin).

  -y            Don't ask for confirmation
  -l, --latest  Also move tag 'latest' to the new commit and force-push it
EOF
}

cmd_update() {
  parse_args cmd_update_usage "y l" "$@"
  [ "$ARGC" -le 1 ] || die "Too many arguments (quote the commit message)"
  _msg=${ARG1:-minor update}

  require_repo
  require_git_identity
  _branch=$(current_branch) || exit 1

  if [ -z "$(git status --porcelain)" ]; then
    log_warn "Nothing to commit"
    return 0
  fi

  log "Changes:"
  git status --short

  if ! confirm "Commit these changes to '$_branch'?"; then
    log "Cancelled"
    return 0
  fi

  git add -A || die "git add failed"
  git commit -q -m "$_msg" || die "git commit failed"
  log "Committed: $(git log -1 --format='%h %s')"

  push_remote "$_branch"
  [ "$TAG_LATEST" = true ] && tag_latest
  return 0
}

# gz merge: squash the whole history into one fresh commit.

cmd_merge_usage() {
  cat <<EOF
Usage: $TOOL_NAME merge [-y] [-l] [COMMIT_MESSAGE]

WARNING: deletes all git history. Replaces the current branch with a single
commit of the current files (default message: "Initial commit"), then
force-pushes the branch to origin (skipped if there is no origin).

  -y            Don't ask for confirmation
  -l, --latest  Also move tag 'latest' to the new commit and force-push it
EOF
}

cmd_merge() {
  parse_args cmd_merge_usage "y l" "$@"
  [ "$ARGC" -le 1 ] || die "Too many arguments (quote the commit message)"
  _msg=${ARG1:-Initial commit}

  require_git_identity

  if ! git rev-parse --git-dir >/dev/null 2>&1; then
    log "Initializing git repository on branch main"
    git init -q . || die "git init failed"
    git symbolic-ref HEAD refs/heads/main
    _branch=main
  elif ! git rev-parse -q --verify HEAD >/dev/null; then
    _branch=$(current_branch) || exit 1
  else
    _branch=$(current_branch) || exit 1
    _count=$(git rev-list --count HEAD)
    if ! confirm "${Y}WARNING: this deletes all $_count commits of history on '$_branch'. Continue?${C0}" n; then
      log "Cancelled"
      return 0
    fi

    _tmp_branch="gz-merge-$$"
    git checkout -q --orphan "$_tmp_branch" || die "Could not create a temporary branch"
    git branch -q -D "$_branch" || die "Could not delete branch '$_branch'"
    git branch -q -m "$_branch"
  fi

  git add -A || die "git add failed"
  if git diff --cached --quiet; then
    log_warn "Nothing to commit"
    return 0
  fi

  git commit -q -m "$_msg" || die "git commit failed"
  log "History replaced by: $(git log -1 --format='%h %s')"

  push_remote "$_branch" --force
  [ "$TAG_LATEST" = true ] && tag_latest
  return 0
}

# gz tag: create or move a tag and push it.

cmd_tag_usage() {
  cat <<EOF
Usage: $TOOL_NAME tag [-y] TAG [MESSAGE]

Create TAG on the current commit, replacing it if it exists: annotated if
MESSAGE is given, lightweight otherwise. Then force-push it to origin
(skipped if there is no origin).

  -y    Don't ask for confirmation
EOF
}

cmd_tag() {
  parse_args cmd_tag_usage "y" "$@"
  [ "$ARGC" -ge 1 ] || { cmd_tag_usage >&2; die "Missing TAG"; }
  [ "$ARGC" -le 2 ] || die "Too many arguments (quote the message)"
  _tag=$ARG1
  _tag_msg=$ARG2

  require_repo
  git check-ref-format "refs/tags/$_tag" || die "Invalid tag name: $_tag"
  git rev-parse -q --verify HEAD >/dev/null || die "No commits yet"

  if git rev-parse -q --verify "refs/tags/$_tag" >/dev/null; then
    _q="Move tag '$_tag' to $(git rev-parse --short HEAD)?"
  else
    _q="Create tag '$_tag' on $(git rev-parse --short HEAD)?"
  fi
  if ! confirm "$_q"; then
    log "Cancelled"
    return 0
  fi

  if [ -n "$_tag_msg" ]; then
    git tag -f -a "$_tag" -m "$_tag_msg" >/dev/null || die "Could not create tag '$_tag'"
    log "Tagged '$_tag' (annotated)"
  else
    git tag -f "$_tag" >/dev/null || die "Could not create tag '$_tag'"
    log "Tagged '$_tag'"
  fi

  push_remote "$_tag" --force
}

# gz submodule: manage git submodules.

cmd_submodule_usage() {
  cat <<EOF
Usage: $TOOL_NAME submodule <command> [args]

  add URL PATH [BRANCH]   Add a submodule
  ls                      List submodules with their checked-out version
  rm [-y] PATH            Remove a submodule (asks first)
  tags PATH [N]           Show the N newest tags of a submodule (default 20)
  checkout PATH REF       Fetch and check out a tag, branch or commit

add, rm and checkout don't commit: review, then commit in this repo.
EOF
}

submodule_version() {
  git -C "$1" describe --tags --long 2>/dev/null || git -C "$1" rev-parse --short HEAD
}

submodule_require() {
  [ -d "$1" ] || die "No such path: $1"
  [ -e "$1/.git" ] || die "$1 is not an initialized submodule (run: git submodule update --init -- $1)"
}

submodule_add() {
  parse_args cmd_submodule_usage "" "$@"
  case $ARGC in 2|3) ;; *) die "Usage: $TOOL_NAME submodule add URL PATH [BRANCH]" ;; esac

  if [ -n "$ARG3" ]; then
    git submodule add -b "$ARG3" -- "$ARG1" "$ARG2" || die "git submodule add failed"
  else
    git submodule add -- "$ARG1" "$ARG2" || die "git submodule add failed"
  fi
  log "Added $ARG2 at $(submodule_version "$ARG2")"
  log "Review, then commit: git add .gitmodules $ARG2 && git commit"
}

submodule_ls() {
  parse_args cmd_submodule_usage "" "$@"
  [ "$ARGC" -eq 0 ] || die "ls takes no arguments"

  _top=$(git rev-parse --show-toplevel) || exit 1
  if [ ! -f "$_top/.gitmodules" ]; then
    log "No submodules"
    return 0
  fi

  # PATH  VERSION  URL, aligned.
  git -C "$_top" config -f .gitmodules --get-regexp '^submodule\..*\.path$' | while read -r _key _path; do
    _name=${_key#submodule.}
    _name=${_name%.path}
    _url=$(git -C "$_top" config -f .gitmodules --get "submodule.$_name.url")
    if [ -e "$_top/$_path/.git" ]; then
      _ver=$(submodule_version "$_top/$_path")
    else
      _ver="(not initialized)"
    fi
    printf '%s\t%s\t%s\n' "$_path" "$_ver" "$_url"
  done | awk -F '\t' '
    { p[NR] = $1; v[NR] = $2; u[NR] = $3
      if (length($1) > wp) wp = length($1)
      if (length($2) > wv) wv = length($2) }
    END {
      if (NR == 0) exit
      printf "%-" wp "s  %-" wv "s  %s\n", "PATH", "VERSION", "URL"
      for (i = 1; i <= NR; i++) printf "%-" wp "s  %-" wv "s  %s\n", p[i], v[i], u[i]
    }'
}

submodule_rm() {
  parse_args cmd_submodule_usage "y" "$@"
  [ "$ARGC" -eq 1 ] || die "Usage: $TOOL_NAME submodule rm [-y] PATH"
  _path=${ARG1%/}
  submodule_require "$_path"

  if ! confirm "Remove submodule '$_path' (at $(submodule_version "$_path"))?" n; then
    log "Cancelled"
    return 0
  fi

  _modules="$(git rev-parse --git-common-dir)/modules/$(git config -f .gitmodules --get-regexp '^submodule\..*\.path$' \
    | awk -v p="$_path" '$2 == p { sub(/^submodule\./, "", $1); sub(/\.path$/, "", $1); print $1; exit }')"

  git submodule deinit -q -f -- "$_path" || die "git submodule deinit failed"
  git rm -q -f -- "$_path" || die "git rm failed"
  case $_modules in
    */modules/) ;;
    *) rm -rf "$_modules" ;;
  esac
  log "Removed $_path"
  log "Review, then commit: git commit -m 'Remove $_path submodule'"
}

submodule_tags() {
  parse_args cmd_submodule_usage "" "$@"
  case $ARGC in 1|2) ;; *) die "Usage: $TOOL_NAME submodule tags PATH [N]" ;; esac
  _count=${ARG2:-20}
  case $_count in ''|*[!0-9]*) die "N must be a number: $_count" ;; esac
  submodule_require "$ARG1"

  git -C "$ARG1" fetch -q --tags || log_warn "Could not fetch tags, showing local tags"
  git -C "$ARG1" tag --sort=-creatordate | head -n "$_count"
}

submodule_checkout() {
  parse_args cmd_submodule_usage "" "$@"
  [ "$ARGC" -eq 2 ] || die "Usage: $TOOL_NAME submodule checkout PATH REF"
  submodule_require "$ARG1"

  git -C "$ARG1" fetch -q --all --tags || log_warn "Could not fetch, using local refs"
  git -C "$ARG1" checkout -q "$ARG2" || die "Could not check out '$ARG2' in $ARG1"
  log "$ARG1 is now at $(submodule_version "$ARG1")"
  log "To record it here: git add $ARG1 && git commit"
}

cmd_submodule() {
  _action=${1:-}
  [ $# -gt 0 ] && shift
  case $_action in
    ""|-h|--help) cmd_submodule_usage ;;
    add|ls|rm|tags|checkout)
      require_repo
      "submodule_$_action" "$@"
      ;;
    *)
      log_error "Unknown submodule command: $_action"
      cmd_submodule_usage >&2
      exit 1
      ;;
  esac
}

# gz: entry point.

show_help() {
  cat <<EOF
Usage: $TOOL_NAME <command> [options] [args]

Git housekeeping: bootstrap, commit + push, squash history, tags, submodules.

Commands:
  init          Initialize a repo on main with the standard .gitignore
  update        Commit all changes and push (-l: also move tag 'latest')
  merge         Squash all history into one commit and force-push (-l: tag 'latest')
  tag           Create or move a tag and push it
  submodule     Manage submodules (add, ls, rm, tags, checkout)

Options:
$(zn_help_common)

Run '$TOOL_NAME <command> -h' for the options of a command.
EOF
}

main() {
  zn_common_opt "$@"

  if [ $# -eq 0 ]; then
    show_help >&2
    exit 1
  fi

  _cmd=$1
  shift
  case $_cmd in
    init|update|merge|tag|submodule)
      require_cmd git
      "cmd_$_cmd" "$@"
      ;;
    *)
      log_error "Unknown command: $_cmd"
      show_help >&2
      exit 1
      ;;
  esac
}

main "$@"
