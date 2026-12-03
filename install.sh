#!/usr/bin/env bash
# Installs or updates ccc in the Claude Code configuration directory.
#
#   curl -fsSL https://raw.githubusercontent.com/jarovarga/ccc/main/install.sh \
#     | bash -s -- [topic ...]
#
# Downloads the repository from GitHub and copies CLAUDE.md, agents, hooks,
# rules and skills of the core and of the named opt-in topics. The topics are
# remembered in ccc.conf, so a later run without arguments installs the same
# ones. settings.json is updated in place: what ccc installed last time is kept
# in ccc.settings.json, so that a value removed from the repository disappears
# while the user's own settings and changes stay. The previous settings.json
# is kept as settings.json.bak.
#
# Files installed by an earlier run and no longer in the repository are
# removed, as listed in ccc.manifest. rules/local/ belongs to the user: its
# files are created only when missing and never removed.
#
# Environment: CLAUDE_CONFIG_DIR (target, default ~/.claude), CCC_REF (branch,
# tag or commit, default main), CCC_SOURCE (a local checkout to install from
# instead of downloading, as the tests do). The macOS Bash 3.2 is the target.
set -o nounset
set -o pipefail

readonly ARCHIVE_URL='https://codeload.github.com/jarovarga/ccc/tar.gz'
readonly REF_RE='^[A-Za-z0-9._/-]+$'
readonly TOPIC_RE='^[a-z0-9][a-z0-9-]*$'
readonly COMPONENTS=(agents hooks rules skills)
readonly LOCAL_RULES='rules/local/'

WORK_DIR=''

die() {
  printf 'ccc: %s\n' "$*" >&2
  exit 1
}

info() {
  printf 'ccc: %s\n' "$*"
}

warn() {
  printf 'ccc: warning: %s\n' "$*" >&2
}

# Downloads the archive of the ref and unpacks it into the directory.
# Arguments: the ref, the directory.
download() {
  curl -fsSL --connect-timeout 10 --max-time 120 --retry 2 \
    -- "${ARCHIVE_URL}/$1" | tar -xzf - -C "$2" --strip-components=1
}

# Prints the topics to install, one per line: the arguments, or else the
# topics remembered in ccc.conf. Arguments: the source, ccc.conf, the topics.
resolve_topics() {
  local source=$1 conf=$2 topic
  shift 2
  if [[ $# -eq 0 && -f "${conf}" ]]; then
    while IFS= read -r topic; do
      [[ -z "${topic}" || "${topic}" == '#'* ]] && continue
      set -- "$@" "${topic}"
    done <"${conf}"
  fi
  for topic in "$@"; do
    # The name becomes part of a path, so only known topics are accepted.
    if [[ ! "${topic}" =~ ${TOPIC_RE} || ! -d "${source}/opt-in/${topic}" ]]
    then
      die "unknown topic: ${topic}"
    fi
    printf '%s\n' "${topic}"
  done
}

# Copies the components of a tree into the target and lists each copied file,
# relative to the target, in the manifest. Arguments: the tree, the target,
# the manifest.
copy_tree() {
  local tree=$1 target=$2 manifest=$3 component file relative
  for component in "${COMPONENTS[@]}"; do
    [[ -d "${tree}/${component}" ]] || continue
    while IFS= read -r file; do
      relative=${file#"${tree}"/}
      [[ "${relative}" == "${LOCAL_RULES}"* ]] && continue
      mkdir -p -- "${target}/${relative%/*}" || return 1
      cp -p -- "${file}" "${target}/${relative}" || return 1
      printf '%s\n' "${relative}" >>"${manifest}"
    done < <(find "${tree}/${component}" -type f ! -name '.DS_Store')
  done
}

# Creates the files of rules/local/ that the user does not have yet.
# Arguments: the source, the target.
seed_local_rules() {
  local file name
  mkdir -p -- "$2/${LOCAL_RULES}" || return 1
  for file in "$1/${LOCAL_RULES}"*; do
    [[ -f "${file}" ]] || continue
    name=${file##*/}
    [[ -e "$2/${LOCAL_RULES}${name}" ]] && continue
    cp -p -- "${file}" "$2/${LOCAL_RULES}${name}" || return 1
  done
}

# Removes the files of the old manifest that the new one no longer lists.
# Arguments: the target, the old manifest, the new manifest.
remove_stale() {
  local relative
  [[ -f "$2" ]] || return 0
  while IFS= read -r relative; do
    # The manifest lies in the target, so a path from it is checked first.
    [[ -z "${relative}" || "${relative}" == /* || "${relative}" == *..* ]] \
      && continue
    grep -Fqx -- "${relative}" "$3" && continue
    rm -f -- "$1/${relative}" || return 1
    info "removed ${relative}"
  done <"$2"
}

# Prints the jq functions for settings. merge($b) is a deep merge: arrays are
# combined, other values of $b win. update(current; previous ccc; new ccc) is
# a three-way merge: a value the user has not changed follows ccc, a changed
# or own value stays, and what ccc no longer has is removed unless the user
# changed it. null stands for a missing key, which settings never need as a
# value.
jq_functions() {
  cat <<'EOF'
  def merge($b):
    if type == "object" and ($b | type) == "object" then
      reduce ($b | keys_unsorted[]) as $k (.; .[$k] |= merge($b[$k]))
    elif type == "array" and ($b | type) == "array" then . + ($b - .)
    elif $b == null then .
    else $b end;
  def obj: if type == "object" then . else {} end;
  def arr: if type == "array" then . else [] end;
  def update($c; $o; $n):
    if $n != null and $c != null and ($c | type) != ($n | type) then
      if $c == $o then $n else $c end
    elif ($n | type) == "object" then
      ($c | obj) as $cur | ($o | obj) as $old
      | ($cur | keys_unsorted) as $keys
      | reduce ($keys + (($n | keys_unsorted) - $keys))[] as $k ({};
            update($cur[$k]; $old[$k]; $n[$k]) as $v
            | if $v == null then . else .[$k] = $v end)
      | if . == {} and ($c | type) != "object" then null else . end
    elif ($n | type) == "array" then
      (($c | arr) - (($o | arr) - $n)) as $kept
      | $kept + ((($n - ($o | arr)) - $kept))
    elif $n != null then
      if $c == $o then $n else $c end
    elif $o == null or $c == null then $c
    elif ($c | type) == "object" and ($o | type) == "object" then
      update($c; $o; {}) | if . == {} then null else . end
    elif ($c | type) == "array" and ($o | type) == "array" then
      ($c - $o) | if . == [] then null else . end
    elif $c == $o then null
    else $c end;
  def combine: reduce .[] as $file ({}; merge($file));
  def retarget($dir):
    reduce paths(strings) as $p (.;
      getpath($p) as $s
      | if $s | startswith("~/.claude/") | not then .
        elif $p[-1] == "command" then setpath($p; $dir + $s[9:] | @sh)
        else setpath($p; $dir + $s[9:]) end);
  def install: update($c[0]; $o[0]; $n[0]) // {};
EOF
}

# Writes the settings of the core and the topics to a file. Paths under
# ~/.claude/ are rewritten to point into another target, so that the hooks and
# directories installed there are used; a command path is quoted for the shell.
# Arguments: the source, the other target or empty, the file, the topics.
build_ccc_settings() {
  local source=$1 target=$2 out=$3 topic filter
  local -a files=("$1/settings.json")
  shift 3
  for topic in "$@"; do
    [[ -f "${source}/opt-in/${topic}/settings.json" ]] \
      && files+=("${source}/opt-in/${topic}/settings.json")
  done
  filter="$(jq_functions) combine"
  [[ -z "${target}" ]] || filter+=' | retarget(env.CCC_TARGET)'
  CCC_TARGET="${target}" jq -s "${filter}" "${files[@]}" >"${out}"
}

# Succeeds if the file is missing or holds a JSON object. Argument: the file.
check_settings_file() {
  [[ ! -e "$1" ]] || jq -e 'type == "object"' -- "$1" >/dev/null 2>&1
}

# Updates settings.json with the new ccc settings, keeping the user's own
# changes. ccc.settings.json holds what the previous run installed; both files
# are replaced together, so that they always match.
# Arguments: the target, the new ccc settings.
update_settings() {
  local target=$1 new=$2
  local current="${target}/settings.json" old="${target}/ccc.settings.json"
  local empty="${WORK_DIR}/empty.json"
  # Temporary files in the target, so that mv renames on one file system.
  local next="${target}/.settings.json.ccc-new"
  local next_old="${target}/.ccc.settings.json.ccc-new"
  printf '{}\n' >"${empty}" || return 1
  [[ -f "${current}" ]] || current=${empty}
  [[ -f "${old}" ]] || old=${empty}
  if ! jq -n --slurpfile c "${current}" --slurpfile o "${old}" \
    --slurpfile n "${new}" "$(jq_functions) install" >"${next}" \
    || ! cp -- "${new}" "${next_old}"; then
    rm -f -- "${next}" "${next_old}"
    return 1
  fi
  if [[ -f "${target}/settings.json" ]]; then
    cp -p -- "${target}/settings.json" "${target}/settings.json.bak" \
      || return 1
  fi
  mv -- "${next}" "${target}/settings.json" || return 1
  if ! mv -- "${next_old}" "${target}/ccc.settings.json"; then
    # A stale ccc.settings.json would make ccc values look like the user's.
    if [[ "${current}" == "${empty}" ]]; then
      rm -f -- "${target}/settings.json"
    else
      cp -p -- "${target}/settings.json.bak" "${target}/settings.json"
    fi
    rm -f -- "${next_old}"
    return 1
  fi
}

# Warns about hook and status line commands in settings.json that run a
# missing script of the target's hooks/. A group the user changed outlives the
# removal of its script by ccc, and a hook with onFailure block would then stop
# every matching call. The user's settings stay as they are.
# Arguments: the target, the other target or empty.
warn_missing_hooks() {
  local path
  while IFS= read -r path; do
    [[ -e "${path}" ]] || warn "settings.json runs the missing ${path}"
  done < <(CCC_TARGET="$2" jq -r '
    (if env.CCC_TARGET == "" then "~/.claude" else env.CCC_TARGET end
      + "/hooks/") as $hooks
    | ([39] | implode) as $quote
    # retarget quotes the whole path, which may itself hold a quote; the
    # script names do not.
    | ($hooks | @sh | rtrimstr($quote)) as $quoted
    | ([.hooks | objects | .. | objects | .command | strings]
      + [.statusLine | objects | .command | strings])[]
    | if startswith($quoted) then
        $hooks + (.[($quoted | length):] | split($quote)[0])
      else split(" ")[0] | select(startswith($hooks)) end
    | if startswith("~/") then (env.HOME | rtrimstr("/")) + .[1:]
      else . end' \
    -- "$1/settings.json")
}

main() {
  local target=${CLAUDE_CONFIG_DIR:-${HOME}/.claude} ref=${CCC_REF:-main}
  local source topics topic file retarget
  local -a topic_list=()

  command -v jq >/dev/null || die "jq is required."
  [[ "${ref}" =~ ${REF_RE} ]] || die "invalid CCC_REF: ${ref}"
  WORK_DIR=$(mktemp -d "${TMPDIR:-/tmp}/ccc.XXXXXX") \
    || die "could not create a temporary directory."
  trap 'rm -rf -- "${WORK_DIR}"' EXIT

  if [[ -n "${CCC_SOURCE:-}" ]]; then
    source=${CCC_SOURCE}
  else
    source="${WORK_DIR}/source"
    mkdir -p -- "${source}" || die "could not create ${source}."
    download "${ref}" "${source}" || die "could not download ${ref}."
  fi
  [[ -f "${source}/settings.json" ]] || die "${source} is not a ccc tree."

  mkdir -p -- "${target}" || die "could not create ${target}."
  # Settings need an absolute path when it is written into them; CDPATH could
  # send cd elsewhere and make it print the directory.
  target=$(CDPATH='' cd -- "${target}" && pwd) \
    || die "could not open ${target}."
  # Physical paths, so that a trailing slash or a symlink in HOME still
  # matches the default target, whose settings keep ~/.claude/.
  retarget=${target}
  if [[ "$(CDPATH='' cd -- "${target}" && pwd -P)" \
    == "$(CDPATH='' cd -- "${HOME}/.claude" 2>/dev/null && pwd -P)" ]]; then
    retarget=''
  fi
  # Checked before copying anything, so that a failure leaves no half install.
  for file in settings.json ccc.settings.json; do
    check_settings_file "${target}/${file}" \
      || die "${target}/${file} is not a valid JSON object; fix it first."
  done
  topics=$(resolve_topics "${source}" "${target}/ccc.conf" "$@") || exit 1
  while IFS= read -r topic; do
    [[ -n "${topic}" ]] && topic_list+=("${topic}")
  done <<<"${topics}"

  : >"${WORK_DIR}/manifest" || die "could not write the manifest."
  cp -p -- "${source}/CLAUDE.md" "${target}/CLAUDE.md" \
    || die "could not copy CLAUDE.md."
  printf 'CLAUDE.md\n' >>"${WORK_DIR}/manifest"
  copy_tree "${source}" "${target}" "${WORK_DIR}/manifest" \
    || die "could not copy the core."
  for topic in ${topic_list[@]+"${topic_list[@]}"}; do
    copy_tree "${source}/opt-in/${topic}" "${target}" "${WORK_DIR}/manifest" \
      || die "could not copy the topic ${topic}."
  done
  seed_local_rules "${source}" "${target}" \
    || die "could not create ${LOCAL_RULES}."
  remove_stale "${target}" "${target}/ccc.manifest" "${WORK_DIR}/manifest" \
    || die "could not remove stale files."
  mv -- "${WORK_DIR}/manifest" "${target}/ccc.manifest" \
    || die "could not write ccc.manifest."

  build_ccc_settings "${source}" "${retarget}" "${WORK_DIR}/ccc.json" \
    ${topic_list[@]+"${topic_list[@]}"} \
    || die "could not build the ccc settings."
  update_settings "${target}" "${WORK_DIR}/ccc.json" \
    || die "could not update settings.json and ccc.settings.json."
  warn_missing_hooks "${target}" "${retarget}"
  printf '%s\n' "${topics}" >"${target}/ccc.conf" \
    || die "could not write ccc.conf."

  info "installed into ${target} with topics:" \
    "$(printf '%s ' ${topic_list[@]+"${topic_list[@]}"})"
}

main "$@"
