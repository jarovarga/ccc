#!/usr/bin/env bash
# Checks install.sh with the repository as a local source, so that no network
# is used: what it copies, how it builds settings.json, what it keeps and what
# it removes on a later run.
set -o nounset
set -o pipefail

# shellcheck source=lib/check.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/lib/check.sh" || exit 1

readonly INSTALLER="${CCC_ROOT}/install.sh"

# macOS mktemp ignores TMPDIR without a template, and the sandbox allows
# writes only there.
WORK_DIR=$(mktemp -d "${TMPDIR:-/tmp}/install.test.XXXXXX") || exit 1
readonly WORK_DIR
trap 'rm -rf -- "${WORK_DIR}"' EXIT
readonly TARGET="${WORK_DIR}/.claude"
readonly SETTINGS="${TARGET}/settings.json"

# Runs the installer on the test target, the default one of the test home.
# Arguments: the topics.
install() {
  HOME="${WORK_DIR}" CLAUDE_CONFIG_DIR='' CCC_SOURCE="${CCC_ROOT}" \
    "${BASH}" -- "${INSTALLER}" "$@" >/dev/null 2>&1
}

# Fails unless the file exists in the target. Argument: the relative path.
assert_installed() {
  [[ -f "${TARGET}/$1" ]] || fail "$1 not installed"
}

# Fails if the file exists in the target. Argument: the relative path.
assert_absent() {
  [[ ! -e "${TARGET}/$1" ]] || fail "$1 still installed"
}

begin 'first run installs the core and the named topics'
install git github || fail "install git github failed"
assert_installed CLAUDE.md
assert_installed hooks/read.sh
assert_installed hooks/compact.sh
assert_installed hooks/lib/shell.sh
assert_installed hooks/git.sh
assert_installed hooks/github.sh
assert_installed rules/security.md
assert_installed rules/git.md
assert_installed rules/local/codex.md
assert_installed agents/Explore.md
assert_installed skills/session/SKILL.md
assert_absent hooks/protected.sh
[[ -x "${TARGET}/hooks/read.sh" ]] || fail "hooks/read.sh not executable"

begin 'settings combine the core and the topics'
assert_jq "${SETTINGS}" '[.hooks.PreToolUse[].hooks[].command] | sort == [
  "~/.claude/hooks/git.sh", "~/.claude/hooks/github.sh",
  "~/.claude/hooks/read.sh"]'
assert_jq "${SETTINGS}" '[.hooks.PostCompact[].hooks[].command]
  == ["~/.claude/hooks/compact.sh"]'
assert_jq "${SETTINGS}" '.permissions.deny | index("Bash(sudo *)") != null'
assert_jq "${SETTINGS}" '.permissions.deny | index("Bash(git reset --hard*)") != null'
assert_jq "${SETTINGS}" '.sandbox.excludedCommands == ["gh *"]'
assert_jq "${SETTINGS}" '.sandbox.enabled == true'

begin 'personal settings and local rules kept'
assert_jq "${TARGET}/ccc.settings.json" '.sandbox.enabled == true'
# Edits settings.json as the user or Claude Code would.
edit_settings() {
  jq "$1" "${SETTINGS}" >"${WORK_DIR}/edited.json" \
    && mv -- "${WORK_DIR}/edited.json" "${SETTINGS}"
}
edit_settings '.model = "opus" | .permissions.allow += ["Bash(make *)"]
  | .sandbox.enabled = false
  | .permissions.deny -= ["Bash(sudo *)"]' || exit 1
printf 'mine\n' >"${TARGET}/rules/local/mine.md" || exit 1
printf 'edited\n' >"${TARGET}/rules/local/codex.md" || exit 1
install || fail "install without topics failed"
assert_jq "${SETTINGS}" '.model == "opus"'
assert_jq "${SETTINGS}" '.permissions.allow | index("Bash(make *)") != null'
assert_jq "${SETTINGS}" \
  '.permissions.allow | index("Edit(./.sandbox/**)") != null'
assert_jq "${SETTINGS}" '.sandbox.enabled == false'
assert_jq "${SETTINGS}" '.permissions.deny | index("Bash(sudo *)") == null'
assert_installed rules/local/mine.md
[[ "$(<"${TARGET}/rules/local/codex.md")" == edited ]] \
  || fail "rules/local/codex.md overwritten"
[[ -f "${SETTINGS}.bak" ]] || fail "settings.json.bak missing"

begin 'settings removed from ccc removed, unless changed'
edit_settings '.permissions.allow += ["Bash(old-ccc *)"]
  | .oldKey = "mine" | .oldUnchanged = 1' || exit 1
jq '.permissions.allow += ["Bash(old-ccc *)"] | .oldKey = "ccc"
  | .oldUnchanged = 1' "${TARGET}/ccc.settings.json" \
  >"${WORK_DIR}/old.json" || exit 1
mv -- "${WORK_DIR}/old.json" "${TARGET}/ccc.settings.json" || exit 1
install || fail "install after a ccc change failed"
assert_jq "${SETTINGS}" '.permissions.allow | index("Bash(old-ccc *)") == null'
assert_jq "${SETTINGS}" '.oldKey == "mine"'
assert_jq "${SETTINGS}" 'has("oldUnchanged") | not'
assert_jq "${SETTINGS}" '.model == "opus"'

begin 'unchanged values follow ccc, key order and types kept'
# Applies the jq filter to both settings.json and ccc.settings.json, as if an
# earlier ccc release had installed the change. Argument: the filter.
edit_both() {
  edit_settings "$1" || return 1
  jq "$1" "${TARGET}/ccc.settings.json" >"${WORK_DIR}/old.json" \
    && mv -- "${WORK_DIR}/old.json" "${TARGET}/ccc.settings.json"
}
edit_both '.sandbox.enabled = false | .oldGroup = {"a": 1}
  | .hooks.PreToolUse += [{"matcher": "Old", "hooks": [{"type": "command",
      "command": "~/.claude/hooks/gone.sh"}]}]' || exit 1
edit_settings '{"first": 1} + . | .statusLine = false' || exit 1
install || fail "install after an earlier ccc release failed"
assert_jq "${SETTINGS}" '.sandbox.enabled == true'
assert_jq "${SETTINGS}" 'has("oldGroup") | not'
assert_jq "${SETTINGS}" '[.hooks.PreToolUse[].matcher] | index("Old") == null'
assert_jq "${SETTINGS}" 'keys_unsorted[0] == "first"'
assert_jq "${SETTINGS}" '.statusLine == false'

begin 'remembered topics reused'
assert_installed hooks/github.sh
[[ "$(<"${TARGET}/ccc.conf")" == $'git\ngithub' ]] \
  || fail "ccc.conf does not list git and github"

begin 'removed files and topics cleaned up'
printf 'old\n' >"${TARGET}/hooks/old.sh" || exit 1
printf 'hooks/old.sh\n' >>"${TARGET}/ccc.manifest" || exit 1
install git || fail "install git failed"
assert_absent hooks/old.sh
assert_absent hooks/github.sh
assert_absent rules/github.md
assert_installed hooks/git.sh
assert_jq "${SETTINGS}" '(.sandbox.excludedCommands // []) == []'

begin 'existing settings kept on a first install'
rm -f -- "${TARGET}/ccc.settings.json" || exit 1
printf '{"env": {"FOO": "bar"}, "permissions": {"allow": ["Bash(own *)"]}}\n' \
  >"${SETTINGS}" || exit 1
install || fail "install over existing settings failed"
assert_jq "${SETTINGS}" '.env.FOO == "bar"'
assert_jq "${SETTINGS}" '.permissions.allow | index("Bash(own *)") != null'
assert_jq "${SETTINGS}" '.sandbox.enabled == true'
[[ -f "${TARGET}/ccc.settings.json" ]] || fail "ccc.settings.json missing"

begin 'changed hook group of a removed script reported and kept'
edit_settings '(.hooks.PreToolUse[].hooks[]
  | select(.command == "~/.claude/hooks/git.sh") | .timeout) = 20' || exit 1
warnings=$(HOME="${WORK_DIR}" CLAUDE_CONFIG_DIR='' CCC_SOURCE="${CCC_ROOT}" \
  "${BASH}" -- "${INSTALLER}" code 2>&1 >/dev/null) \
  || fail "install code failed"
[[ "${warnings}" == "ccc: warning: settings.json runs the missing ${TARGET}/hooks/git.sh" ]] \
  || fail "unexpected warnings: ${warnings}"
assert_jq "${SETTINGS}" '[.hooks.PreToolUse[].hooks[].command]
  | index("~/.claude/hooks/git.sh") != null'

begin 'failed baseline write restores settings.json'
mkdir -p -- "${WORK_DIR}/bin" || exit 1
# A fake mv that fails only the rename onto ccc.settings.json, as a full disk
# could, after settings.json has been replaced.
cat >"${WORK_DIR}/bin/mv" <<'EOF' || exit 1
#!/usr/bin/env bash
[[ "${!#}" == */ccc.settings.json ]] && exit 1
exec /bin/mv "$@"
EOF
# BSD chmod takes -- only before the mode; the path is absolute anyway.
chmod +x "${WORK_DIR}/bin/mv" || exit 1
# Fails if a temporary settings file is left in the target.
assert_no_leftovers() {
  [[ ! -e "${TARGET}/.settings.json.ccc-new" \
    && ! -e "${TARGET}/.ccc.settings.json.ccc-new" ]] \
    || fail "temporary settings file left behind"
}
cp -p -- "${SETTINGS}" "${WORK_DIR}/before.json" || exit 1
cp -p -- "${TARGET}/ccc.settings.json" "${WORK_DIR}/before-ccc.json" || exit 1
if PATH="${WORK_DIR}/bin:${PATH}" install git github; then
  fail "install succeeded although ccc.settings.json was not written"
fi
cmp -s -- "${WORK_DIR}/before.json" "${SETTINGS}" \
  || fail "settings.json not restored"
cmp -s -- "${WORK_DIR}/before-ccc.json" "${TARGET}/ccc.settings.json" \
  || fail "ccc.settings.json changed"
assert_no_leftovers
rm -f -- "${SETTINGS}" "${TARGET}/ccc.settings.json" || exit 1
if PATH="${WORK_DIR}/bin:${PATH}" install git github; then
  fail "first install succeeded although ccc.settings.json was not written"
fi
assert_absent settings.json
assert_absent ccc.settings.json
assert_no_leftovers
install git || fail "install after the failed runs failed"

begin 'invalid settings.json stops before any change'
cp -p -- "${TARGET}/ccc.settings.json" "${WORK_DIR}/baseline.json" || exit 1
cp -p -- "${TARGET}/ccc.manifest" "${WORK_DIR}/manifest" || exit 1
for invalid in '{not json' '[1]'; do
  printf '%s\n' "${invalid}" >"${SETTINGS}" || exit 1
  if install git github; then
    fail "settings.json ${invalid} was accepted"
  fi
  [[ "$(<"${SETTINGS}")" == "${invalid}" ]] || fail "settings.json changed"
done
cmp -s -- "${WORK_DIR}/baseline.json" "${TARGET}/ccc.settings.json" \
  || fail "ccc.settings.json changed"
cmp -s -- "${WORK_DIR}/manifest" "${TARGET}/ccc.manifest" \
  || fail "files installed despite an invalid settings.json"

begin 'another target gets its own paths'
readonly OTHER="${WORK_DIR}/other dir"
# Fails unless the filter holds for the settings of the other target, with
# env.D set to that target as the installer resolves it, since a TMPDIR that
# ends in a slash puts // into OTHER. Argument: the filter.
assert_other() {
  local dir
  dir=$(CDPATH='' cd -- "${OTHER}" && pwd) || fail "${OTHER} missing"
  D="${dir}" jq -e "$1" "${OTHER}/settings.json" >/dev/null \
    || fail "${OTHER}/settings.json: $1"
}
HOME="${WORK_DIR}" CLAUDE_CONFIG_DIR="${OTHER}" CCC_SOURCE="${CCC_ROOT}" \
  "${BASH}" -- "${INSTALLER}" rtk >/dev/null 2>&1 \
  || fail "install into another target failed"
assert_other '([.hooks.PreToolUse[].hooks[].command] | sort)
  == ([env.D + "/hooks/read.sh" | @sh, "rtk hook claude"] | sort)'
assert_other '.statusLine.command == (env.D + "/hooks/statusline.sh" | @sh)'
assert_other '.permissions.additionalDirectories == [env.D + "/rules/local"]'
assert_other '.sandbox.filesystem.allowRead
  | index(env.D + "/settings.json") != null'

begin 'default target keeps ~ with a trailing slash in HOME'
# The invalid settings.json test left [1] behind; start as a first install.
rm -f -- "${SETTINGS}" "${TARGET}/ccc.settings.json" || exit 1
HOME="${WORK_DIR}/" CLAUDE_CONFIG_DIR='' CCC_SOURCE="${CCC_ROOT}" \
  "${BASH}" -- "${INSTALLER}" >/dev/null 2>&1 \
  || fail "install with HOME ending in a slash failed"
assert_jq "${SETTINGS}" \
  '.statusLine.command == "~/.claude/hooks/statusline.sh"'

begin 'relative target resolved despite CDPATH'
mkdir -p -- "${WORK_DIR}/decoy/rel" "${WORK_DIR}/cwd" || exit 1
(
  cd -- "${WORK_DIR}/cwd" || exit 1
  HOME="${WORK_DIR}" CLAUDE_CONFIG_DIR=rel CDPATH="${WORK_DIR}/decoy" \
    CCC_SOURCE="${CCC_ROOT}" "${BASH}" -- "${INSTALLER}" >/dev/null 2>&1
) || fail "install into a relative target failed"
[[ -f "${WORK_DIR}/cwd/rel/settings.json" ]] \
  || fail "relative target not installed into the working directory"
[[ ! -e "${WORK_DIR}/decoy/rel/settings.json" ]] \
  || fail "relative target followed CDPATH"

begin 'unknown topic rejected'
if install ../etc; then
  fail "a path as a topic was accepted"
fi
if install nosuchtopic; then
  fail "an unknown topic was accepted"
fi

finish
