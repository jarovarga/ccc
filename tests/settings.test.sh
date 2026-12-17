#!/usr/bin/env bash
# Checks the keys and the security-relevant values of the root settings.json.
set -o nounset
set -o pipefail

# shellcheck source=lib/check.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/lib/check.sh" || exit 1

readonly CORE="${CCC_ROOT}/settings.json"

begin 'only core keys'
assert_jq "${CORE}" 'keys == [
  "attribution", "autoCompactWindow", "autoContinueAtUsageLimit",
  "awaySummaryEnabled", "bashOutputMaxChars", "cleanupPeriodDays",
  "disableClaudeAiConnectors", "disableSkillShellExecution",
  "enableArtifact", "env", "hooks", "minimumVersion", "permissions",
  "promptSuggestionEnabled",
  "remoteControlAtStartup", "respectGitignore", "sandbox",
  "skillListingMaxDescChars", "statusLine",
  "syncClaudeAiSkills", "workflowKeywordTriggerEnabled"
]'
assert_jq "${CORE}" '.hooks == {
  "PostCompact": [{"hooks": [{"command": "~/.claude/hooks/compact.sh",
    "timeout": 10, "type": "command"}]}],
  "PreToolUse": [{"matcher": "Bash",
    "hooks": [{"command": "~/.claude/hooks/read.sh", "onFailure": "block",
      "timeout": 10, "type": "command"}]}]}'
assert_jq "${CORE}" '.permissions | keys == [
  "additionalDirectories", "allow", "ask",
  "blockReadsOutsideWorkingDirectories",
  "blockWritesOutsideWorkingDirectories", "deny",
  "disableBypassPermissionsMode"
]'
assert_jq "${CORE}" '.sandbox | keys == [
  "allowUnsandboxedCommands", "autoAllowBashIfSandboxed", "credentials",
  "enabled", "excludedCommands", "failIfUnavailable", "network"
]'
assert_jq "${CORE}" '.sandbox.credentials | keys == ["files"]'
assert_jq "${CORE}" '.sandbox.network | keys == ["allowLocalBinding", "allowedDomains"]'

begin 'strict sandbox'
assert_jq "${CORE}" '.sandbox.enabled == true'
assert_jq "${CORE}" '.sandbox.failIfUnavailable == true'
assert_jq "${CORE}" '.sandbox.allowUnsandboxedCommands == false'
assert_jq "${CORE}" '.sandbox.autoAllowBashIfSandboxed == true'

begin 'system credentials only'
assert_jq "${CORE}" '.sandbox.credentials.files | sort_by(.path) == [
  {"mode": "deny", "path": "~/.bash_history"},
  {"mode": "deny", "path": "~/.git-credentials"},
  {"mode": "deny", "path": "~/.gnupg"},
  {"mode": "deny", "path": "~/.netrc"},
  {"mode": "deny", "path": "~/.ssh"},
  {"mode": "deny", "path": "~/.zsh_history"},
  {"mode": "deny", "path": "~/.zsh_sessions"}
]'

begin 'environment scrub and limits only'
assert_jq "${CORE}" '.env | keys == [
  "CLAUDE_CODE_EXPERIMENTAL_CODE_MODE",
  "CLAUDE_CODE_MAX_CONCURRENT_SUBAGENTS",
  "CLAUDE_CODE_MAX_SUBAGENT_SPAWN_DEPTH",
  "CLAUDE_CODE_MAX_WEB_SEARCHES_PER_SESSION",
  "CLAUDE_CODE_SUBPROCESS_ENV_SCRUB",
  "CLAUDE_CODE_WEBFETCH_DEADLINE_MS",
  "CLAUDE_CODE_WEB_SEARCH_MODEL",
  "MAX_MCP_OUTPUT_TOKENS"
]'
assert_jq "${CORE}" '.env | del(.CLAUDE_CODE_WEB_SEARCH_MODEL)
  | all(.[]; type == "string" and test("^[0-9]+$"))'
assert_jq "${CORE}" '.env.CLAUDE_CODE_WEB_SEARCH_MODEL | type == "string" and . != ""'
assert_jq "${CORE}" '.env.CLAUDE_CODE_EXPERIMENTAL_CODE_MODE == "0"'
assert_jq "${CORE}" '.env.CLAUDE_CODE_SUBPROCESS_ENV_SCRUB == "1"'

begin 'context limits'
assert_jq "${CORE}" '[.autoCompactWindow, .bashOutputMaxChars,
  .skillListingMaxDescChars] | all(type == "number" and . > 0 and floor == .)'

begin 'closed network, local servers allowed'
assert_jq "${CORE}" '.sandbox.network.allowedDomains == []'
assert_jq "${CORE}" '.sandbox.network.allowLocalBinding == true'

begin 'allow outside Bash'
assert_jq "${CORE}" '[.permissions.allow[] | select(startswith("Bash(") | not)]
  == ["Edit(./.sandbox/**)"]'

begin 'only local rules as an extra working directory'
assert_jq "${CORE}" \
  '.permissions.additionalDirectories == ["~/.claude/rules/local"]'

begin 'permission switches'
assert_jq "${CORE}" '.permissions.disableBypassPermissionsMode == "disable"'
assert_jq "${CORE}" '.permissions.blockReadsOutsideWorkingDirectories == true'
assert_jq "${CORE}" '.permissions.blockWritesOutsideWorkingDirectories == true'

begin 'behaviour switches'
assert_jq "${CORE}" '.disableSkillShellExecution == true'
assert_jq "${CORE}" '.remoteControlAtStartup == false'
assert_jq "${CORE}" \
  '.attribution == {"commit": "", "pr": "", "sessionUrl": false}'
assert_jq "${CORE}" '.disableClaudeAiConnectors == true'
assert_jq "${CORE}" '.enableArtifact == false'
assert_jq "${CORE}" '.respectGitignore == true'
assert_jq "${CORE}" '.autoContinueAtUsageLimit == false'
assert_jq "${CORE}" '.cleanupPeriodDays == 14'
assert_jq "${CORE}" '.syncClaudeAiSkills == false'
assert_jq "${CORE}" '.minimumVersion == "2.1.332"'
assert_jq "${CORE}" '.awaySummaryEnabled == false'
assert_jq "${CORE}" '.promptSuggestionEnabled == false'
assert_jq "${CORE}" '.workflowKeywordTriggerEnabled == false'

begin 'deny rules'
assert_jq "${CORE}" '[.permissions.deny[] | select(startswith("Bash("))]
  | sort == ([
  "Bash(bash -c*)", "Bash(eval *)", "Bash(sh -c*)", "Bash(zsh -c*)",
  "Bash(env)", "Bash(printenv*)", "Bash(sudo *)"
] | sort)'

begin 'credential files denied'
assert_jq "${CORE}" '[.permissions.deny[] | select(startswith("Bash(") | not)]
  | sort == ([
  "**/*.env", "**/*.kdbx", "**/*.key", "**/*.keystore",
  "**/*.p12", "**/*.pem", "**/*.pfx", "**/*.ppk",
  "**/.env", "**/.env.*", "**/.envrc", "**/.git-credentials", "**/.netrc",
  "**/.ssh/**", "**/id_ecdsa*", "**/id_ed25519*", "**/id_rsa*",
  "~/.bash_history", "~/.git-credentials", "~/.gnupg/**", "~/.netrc",
  "~/.ssh/**", "~/.zsh_history", "~/.zsh_sessions/**"
] | map("Read(" + . + ")", "Edit(" + . + ")") | sort)'

begin 'ask rules'
assert_jq "${CORE}" '.permissions.ask | sort == ([
  "Bash(find *-delete*)", "Bash(rsync *--delete*)",
  "Bash(shred *)", "Bash(truncate *)",
  "Edit(**/.mcp.json)"
] | sort)'

finish
