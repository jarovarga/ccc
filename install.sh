#!/usr/bin/env bash
# Installs or updates ccc in the Claude Code configuration directory.
#
#   curl -fsSL https://raw.githubusercontent.com/jarovarga/ccc/main/install.sh \
#     | bash -s -- [topic ...]
#
# Downloads the repository from GitHub and copies CLAUDE.md, agents, hooks,
# rules and skills of the core and of the named opt-in topics. The topics are
# remembered in ccc.conf, so a later run without arguments installs the same
# ones. settings.json is rebuilt on every run from the core, the topics and
# the user's own ccc.local.json, so that a rule removed from the repository
# disappears too; arrays are combined, other values of a later file win. The
# previous settings.json is kept as settings.json.bak.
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

# Writes settings.json from the core, the topics and ccc.local.json.
# Arguments: the source, the target, the topics.
build_settings() {
  local source=$1 target=$2 topic
  local -a files=("$1/settings.json")
  shift 2
  for topic in "$@"; do
    [[ -f "${source}/opt-in/${topic}/settings.json" ]] \
      && files+=("${source}/opt-in/${topic}/settings.json")
  done
  files+=("${target}/ccc.local.json")
  jq -s '
    def merge($b):
      if type == "object" and ($b | type) == "object" then
        reduce ($b | keys_unsorted[]) as $k (.; .[$k] |= merge($b[$k]))
      elif type == "array" and ($b | type) == "array" then . + ($b - .)
      elif $b == null then .
      else $b end;
    reduce .[] as $file ({}; merge($file))
  ' "${files[@]}" >"${WORK_DIR}/settings.json" || return 1
  if [[ -f "${target}/settings.json" ]]; then
    cp -p -- "${target}/settings.json" "${target}/settings.json.bak" \
      || return 1
  fi
  mv -- "${WORK_DIR}/settings.json" "${target}/settings.json"
}

main() {
  local target=${CLAUDE_CONFIG_DIR:-${HOME}/.claude} ref=${CCC_REF:-main}
  local source topics topic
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

  [[ -f "${target}/ccc.local.json" ]] || printf '{}\n' \
    >"${target}/ccc.local.json" || die "could not create ccc.local.json."
  build_settings "${source}" "${target}" \
    ${topic_list[@]+"${topic_list[@]}"} \
    || die "could not build settings.json; ccc.local.json may be invalid."
  printf '%s\n' "${topics}" >"${target}/ccc.conf" \
    || die "could not write ccc.conf."

  info "installed into ${target} with topics:" \
    "$(printf '%s ' ${topic_list[@]+"${topic_list[@]}"})"
  info "put your own settings into ${target}/ccc.local.json."
}

main "$@"
