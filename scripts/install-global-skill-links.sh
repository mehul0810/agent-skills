#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
codex_skills_dir="${CODEX_HOME:-$HOME/.codex}/skills"
claude_skills_dir="${CLAUDE_HOME:-$HOME/.claude}/skills"
force=0
design_defaults=0
check_design_defaults=0
antigravity=auto
refresh=0
antigravity_manifest="$HOME/.gemini/config/skills.json"

usage() {
  cat <<'USAGE'
Usage:
  bash scripts/install-global-skill-links.sh [--force] [--design-defaults] [--antigravity] [skill-name ...]
  bash scripts/install-global-skill-links.sh --check-antigravity [skill-name ...]
  bash scripts/install-global-skill-links.sh --check-design-defaults
  bash scripts/install-global-skill-links.sh --refresh

Options:
  --force    Repoint incorrect symlinks. Real files/directories are never replaced.
  --refresh  Verify existing selections without enrolling skills or hosts.
  --design-defaults  Append this repo's marked design defaults to CODEX_HOME/AGENTS.md.
  --check-design-defaults  Check the marked policy and shared-reference link without writing.
  --antigravity  Register this Git checkout in ~/.gemini/config/skills.json.
  --check-antigravity  Check this checkout's Antigravity allowlist without writing.

Defaults:
  - No skill names: link all committed top-level skills (or skills in a reviewed ZIP).
  - Codex target:  ${CODEX_HOME:-~/.codex}/skills/<skill-name>
  - Claude target: ${CLAUDE_HOME:-~/.claude}/skills/<skill-name>
  - Once registered, a normal rerun syncs Antigravity too. Named installs add
    only those skills. Antigravity manifest handling needs Python 3, not npm.
USAGE
}

if [ "${1:-}" = "--help" ] || [ "${1:-}" = "-h" ]; then
  usage
  exit 0
fi

args=()
while [ "$#" -gt 0 ]; do
  case "$1" in
    --force) force=1 ;;
    --refresh) refresh=1 ;;
    --design-defaults) design_defaults=1 ;;
    --check-design-defaults) check_design_defaults=1 ;;
    --antigravity|--check-antigravity)
      [ "$antigravity" = auto ] || { echo "choose one Antigravity mode" >&2; exit 2; }
      if [ "$1" = --antigravity ]; then antigravity=sync; else antigravity=check; fi ;;
    --) shift; args+=("$@"); break ;;
    -*) echo "unknown option: $1" >&2; exit 2 ;;
    *) args+=("$1") ;;
  esac
  shift
done
if [ "$refresh" -eq 1 ] && { [ "${#args[@]}" -gt 0 ] || [ "$force" -eq 1 ] || [ "$design_defaults" -eq 1 ] || [ "$check_design_defaults" -eq 1 ] || [ "$antigravity" != auto ]; }; then
  echo "--refresh cannot be combined with names or other options" >&2; exit 2
fi
if [ "${#args[@]}" -gt 0 ]; then
  set -- "${args[@]}"
else
  set --
fi
if { [ "$antigravity" != auto ] && [ "$check_design_defaults" -eq 1 ]; } ||
   { [ "$antigravity" = check ] && { [ "$force" -eq 1 ] || [ "$design_defaults" -eq 1 ]; }; }; then
  echo "run Antigravity checks separately from policy or link changes" >&2; exit 2
fi

design_policy="$repo_root/templates/global-design-defaults.md"
design_agents_file="${CODEX_HOME:-$HOME/.codex}/AGENTS.md"
design_marker_start='<!-- agent-skills:global-design-defaults:start -->'
design_marker_end='<!-- agent-skills:global-design-defaults:end -->'

# Reject symlinked path components so mkdir, temp files, and policy writes cannot
# be redirected outside the explicitly configured home.
assert_no_symlink_components() {
  local path="$1" current="" part
  # macOS may expose these paths as aliases; normalize only the exact aliases,
  # then inspect every lexical component without following links.
  case "$path" in
    /var/*)
      if [ -L /var ] && { [ "$(readlink /var)" = /private/var ] || [ "$(readlink /var)" = private/var ]; }; then
        path="/private$path"
      fi
      ;;
    /tmp/*)
      if [ -L /tmp ] && { [ "$(readlink /tmp)" = /private/tmp ] || [ "$(readlink /tmp)" = private/tmp ]; }; then
        path="/private$path"
      fi
      ;;
    /*) ;;
    *) path="$PWD/$path" ;;
  esac
  IFS='/' read -r -a parts <<< "$path"
  for part in "${parts[@]}"; do
    [ -z "$part" ] && continue
    current="$current/$part"
    if [ -L "$current" ]; then
      echo "refusing symlinked target path component: $current" >&2
      return 1
    fi
  done
}

preflight_directory() {
  local dir="$1" probe="$1"
  assert_no_symlink_components "$dir"
  while [ ! -e "$probe" ]; do
    probe="$(dirname "$probe")"
  done
  [ -d "$probe" ] || { echo "target parent is not a directory: $probe" >&2; return 1; }
  [ -w "$probe" ] && [ -x "$probe" ] || { echo "target parent is not writable: $probe" >&2; return 1; }
}

check_design_policy_state() {
  local f="$design_agents_file" body expected actual
  body="$(cat "$design_policy")"
  assert_no_symlink_components "$f"
  if [ -L "$f" ]; then
    echo "refusing symlinked policy file: $f" >&2
    return 1
  fi
  if [ -e "$f" ]; then
    [ -f "$f" ] || { echo "policy target is not a regular file: $f" >&2; return 1; }
    [ -r "$f" ] || { echo "policy target is not readable: $f" >&2; return 1; }
    if grep -Fq "$design_marker_start" "$f" || grep -Fq "$design_marker_end" "$f"; then
      expected="$( { printf '%s\n' "$design_marker_start"; cat "$design_policy"; printf '\n%s' "$design_marker_end"; } )"
      actual="$(awk -v start="$design_marker_start" -v end="$design_marker_end" \
        '$0==start {inside=1} inside {print} $0==end {exit}' "$f")"
      marker_count="$(awk -v start="$design_marker_start" -v end="$design_marker_end" \
        '$0==start {starts++} $0==end {ends++} END {print starts+0, ends+0}' "$f")"
      if [ "$actual" = "$expected" ] && [ "$marker_count" = "1 1" ] && \
        [ "$(grep -Ec '^# Design Defaults[[:space:]]*$' "$f")" = "1" ]; then
        return 0
      fi
      echo "conflicting or incomplete marked design defaults in $f; review manually" >&2
      return 1
    fi
    if grep -Eq '^# Design Defaults[[:space:]]*$' "$f"; then
      if [ "$check_design_defaults" -eq 1 ]; then
        legacy="$(awk '/^# Design Defaults[[:space:]]*$/ {inside=1} inside && /^# / && !/^# Design Defaults[[:space:]]*$/ {exit} inside {print}' "$f")"
        if [ "$legacy" = "$body" ]; then
          echo "design defaults exist as an unmarked legacy section in $f" >&2
          return 0
        fi
      fi
      echo "unmarked Design Defaults section already exists in $f; review manually" >&2
      return 1
    fi
    if [ "$design_defaults" -eq 1 ] && [ ! -w "$f" ]; then
      echo "policy target is not writable: $f" >&2
      return 1
    fi
  fi
}

if [ "$check_design_defaults" -eq 1 ]; then
  check_design_policy_state
  if [ ! -f "$design_agents_file" ] || { ! grep -Fq "$design_marker_start" "$design_agents_file" && ! grep -Eq '^# Design Defaults[[:space:]]*$' "$design_agents_file"; }; then
    echo "global design defaults are not installed in $design_agents_file" >&2
    exit 1
  fi
  if [ ! -L "$codex_skills_dir/shared" ] || [ "$(readlink "$codex_skills_dir/shared")" != "$repo_root/shared" ] || [ ! -f "$codex_skills_dir/shared/references/native-design-authoring.md" ]; then
    echo "shared design reference is not resolvable through $codex_skills_dir/shared" >&2
    exit 1
  fi
  echo "design defaults are linked and reference-resolvable; runtime loading is not verified by this filesystem check"
  exit 0
fi

if [ "$design_defaults" -eq 1 ]; then
  check_design_policy_state
fi

validate_skill() {
  local skill_dir="$1"
  local skill_name
  local skill_file="$skill_dir/SKILL.md"
  skill_name="$(basename "$skill_dir")"

  if [[ ! "$skill_name" =~ ^[a-z0-9-]+$ ]]; then
    echo "invalid skill directory name: $skill_name (allowed: lowercase letters, numbers, hyphens)" >&2
    return 1
  fi

  if [ ! -f "$skill_file" ]; then
    echo "missing SKILL.md: $skill_file" >&2
    return 1
  fi

  if ! awk 'BEGIN {ok=0} NR==1 && $0=="---" {in_frontmatter=1; next} in_frontmatter && $0=="---" {ok=1; exit} END {exit ok ? 0 : 1}' "$skill_file"; then
    echo "invalid frontmatter delimiters in: $skill_file" >&2
    return 1
  fi

  if ! awk -v wanted="$skill_name" '
    NR==1 {next} $0=="---" {exit}
    /^name:([[:space:]]|$)/ {count++; value=$0; sub(/^name:[[:space:]]*/, "", value); sub(/[[:space:]]*$/, "", value); if (value==wanted || value=="\"" wanted "\"" || value=="\047" wanted "\047") ok=1}
    END {exit !(ok && count==1)}' "$skill_file"; then
    echo "frontmatter name must match directory: $skill_file (expected name: ${skill_name})" >&2
    return 1
  fi

  if ! awk '
    NR==1 {next} $0=="---" {exit}
    /^description:([[:space:]]|$)/ {
      count++
      value=$0; sub(/^description:[[:space:]]*/, "", value); sub(/[[:space:]]*$/, "", value)
      if (value ~ /^"/) {
        if (value !~ /^"([^"\\]|\\.)*"([[:space:]]+#.*)?$/) next
        sub(/^"/, "", value); sub(/"([[:space:]]+#.*)?$/, "", value)
      } else if (value ~ /^\047/) {
        if (value !~ /^\047([^\047]|\047\047)*\047([[:space:]]+#.*)?$/) next
        sub(/^\047/, "", value); sub(/\047([[:space:]]+#.*)?$/, "", value)
      } else {
        sub(/[[:space:]]+#.*$/, "", value)
        if (value ~ /^[>|]([+-]?[1-9]?|[1-9][+-]?)$/) {block=1; next}
        # Validate the portable text subset, not collections, aliases, or typed YAML.
        if (value ~ /^[][{}#&*!>|]/ || tolower(value) ~ /^(null|~|true|false|[-+]?\.inf|\.nan)$/ ||
            value ~ /^[-+]?[0-9.]+([eE][-+]?[0-9]+)?$/ || value ~ /^0[xob][[:xdigit:]_]+$/) next
      }
      if (value ~ /[^[:space:]]/) ok=1
      next
    }
    block && /^[[:space:]]+[^[:space:]]/ {ok=1; block=0}
    block && /^[^[:space:]]/ {block=0}
    END {exit !(ok && count==1)}' "$skill_file"; then
    echo "missing non-empty description in frontmatter: $skill_file" >&2
    return 1
  fi

  return 0
}

ensure_link() {
  ensure_named_link "$1" "${2##*/}" "$2"
}

ensure_named_link() {
  local target_root="$1"
  local link_name="$2"
  local source_dir="$3"
  local link_path="$target_root/$link_name"

  mkdir -p "$target_root"

  if [ -L "$link_path" ]; then
    local current
    current="$(readlink "$link_path")"
    if [ "$current" = "$source_dir" ]; then
      echo "ok: $link_path -> $source_dir"
      return 0
    fi
    if [ "$force" -ne 1 ]; then
      echo "incorrect symlink, skipped: $link_path -> $current (use --force to repoint)" >&2
      return 1
    fi
    python3 - "$source_dir" "$link_path" "$current" <<'PY'
import os
import sys
import tempfile

source, target, previous = sys.argv[1:]
with tempfile.TemporaryDirectory(prefix=".skill-link-", dir=os.path.dirname(target)) as stage:
    candidate = os.path.join(stage, "link")
    os.symlink(source, candidate)
    if not os.path.islink(target) or os.readlink(target) != previous:
        raise SystemExit("Skill link changed during installation; retry after review")
    os.replace(candidate, target)
PY
    echo "updated: $link_path -> $source_dir"
    return 0
  fi

  if [ -e "$link_path" ]; then
    echo "exists and is not a symlink, preserved: $link_path" >&2
    return 1
  fi

  ln -s "$source_dir" "$link_path"
  echo "created: $link_path -> $source_dir"
}

skill_dirs=()
inventory="$(bash "$repo_root/scripts/list-global-skills.sh")"

if [ "$refresh" -eq 1 ]; then
  errors=0
  for root in "$codex_skills_dir" "$claude_skills_dir"; do
    assert_no_symlink_components "$root"
    count=0
    if [ -d "$root" ]; then
      for link in "$root"/*; do
        [ -L "$link" ] || continue
        name="$(basename "$link")"
        target="$(readlink "$link")"
        if [ "$target" = "$repo_root/$name" ] && grep -Fxq -- "$name" <<< "$inventory"; then
          validate_skill "$repo_root/$name"
          count=$((count + 1))
          echo "selected: $link -> $target"
        elif [[ "$target" == "$repo_root/"* ]]; then
          if { [ "$name" = shared ] || [ "$name" = templates ]; } && [ "$target" = "$repo_root/$name" ] && [ -e "$link" ]; then
            continue
          fi
          echo "stale or ambiguous pack link, preserved: $link -> $target" >&2
          errors=$((errors + 1))
        elif grep -Fxq -- "$name" <<< "$inventory"; then
          echo "ambiguous skill link, preserved: $link -> $target (not an exact link to this checkout)" >&2
          errors=$((errors + 1))
        fi
      done
    fi
    if [ "$count" -eq 0 ]; then
      echo "no prior skill links to this checkout: $root"
    else
      for name in shared templates; do
        link="$root/$name"
        if [ ! -L "$link" ] || [ "$(readlink "$link")" != "$repo_root/$name" ] || [ ! -d "$link" ]; then
          echo "missing or incorrect required dependency link, preserved: $link (expected $repo_root/$name); repair manually" >&2
          errors=$((errors + 1))
        fi
      done
    fi
  done
  assert_no_symlink_components "$antigravity_manifest"
  if [ -e "$antigravity_manifest" ] || [ -L "$antigravity_manifest" ]; then
    command -v python3 >/dev/null || { echo "Python 3 is required to inspect Antigravity's skills.json" >&2; exit 1; }
    python3 "$repo_root/scripts/sync-antigravity-skills.py" refresh "$antigravity_manifest" <<< "$inventory" || errors=$((errors + 1))
  else
    echo "Antigravity: no manifest; not registered"
  fi
  [ "$errors" -eq 0 ] || { echo "refresh requires manual review; no links or manifest were changed" >&2; exit 1; }
  echo "refresh complete: existing selections preserved; runtime loading is not verified"
  exit 0
fi

if [ "$#" -gt 0 ]; then
  for name in "$@"; do
    if [[ ! "$name" =~ ^[a-z0-9][a-z0-9-]*$ ]] || ! grep -Fxq -- "$name" <<< "$inventory"; then
      echo "not a public top-level skill in this checkout: $name" >&2; exit 2
    fi
    skill_dirs+=("$repo_root/$name")
  done
else
  while IFS= read -r name; do skill_dirs+=("$repo_root/$name"); done <<< "$inventory"
fi

sync_antigravity() {
  if [ "$antigravity" = auto ] && [ ! -e "$antigravity_manifest" ] && [ ! -L "$antigravity_manifest" ]; then return; fi
  assert_no_symlink_components "$antigravity_manifest"
  command -v python3 >/dev/null || { echo "Python 3 is required to read or sync Antigravity's skills.json" >&2; return 1; }
  python3 "$repo_root/scripts/sync-antigravity-skills.py" "$antigravity" "$antigravity_manifest" "$@" <<< "$inventory"
}

preflight_antigravity() {
  if [ "$antigravity" = auto ] && [ ! -e "$antigravity_manifest" ] && [ ! -L "$antigravity_manifest" ]; then return; fi
  preflight_directory "$(dirname "$antigravity_manifest")"
  assert_no_symlink_components "$antigravity_manifest"
  command -v python3 >/dev/null || { echo "Python 3 is required to read or sync Antigravity's skills.json" >&2; return 1; }
  python3 "$repo_root/scripts/sync-antigravity-skills.py" "preflight-$antigravity" "$antigravity_manifest" "$@" <<< "$inventory"
}

if [ "$antigravity" = check ]; then
  sync_antigravity "$@"
  exit 0
fi

# Validate all target parents before the first mkdir/symlink operation.
preflight_directory "$codex_skills_dir"
preflight_directory "$claude_skills_dir"
for source in shared templates; do
  [ -d "$repo_root/$source" ] && [ ! -L "$repo_root/$source" ] || { echo "missing or unsafe dependency source: $repo_root/$source" >&2; exit 1; }
done
if [ "$design_defaults" -eq 1 ]; then
  [ -f "$design_policy" ] || { echo "missing design policy: $design_policy" >&2; exit 1; }
  preflight_directory "$(dirname "$design_agents_file")"
fi
for root in "$codex_skills_dir" "$claude_skills_dir"; do
  for name in "${skill_dirs[@]##*/}" shared templates; do
    target="$root/$name"
    if [ -L "$target" ] && [ "$force" -ne 1 ]; then
      current="$(readlink "$target")"
      expected="$repo_root/$name"
      if [ "$current" != "$expected" ]; then
        echo "incorrect symlink, skipped: $target -> $current (use --force to repoint)" >&2
        exit 1
      fi
    elif [ -e "$target" ] && [ ! -L "$target" ]; then
      echo "exists and is not a symlink, preserved: $target" >&2
      exit 1
    fi
  done
done

preflight_antigravity "$@"
if [ "$force" -eq 1 ]; then
  command -v python3 >/dev/null || { echo "Python 3 is required for atomic --force link replacement" >&2; exit 1; }
fi

echo "repo root: $repo_root"
echo "codex skills: $codex_skills_dir"
echo "claude skills: $claude_skills_dir"

echo
echo "== Validation =="
for skill_dir in "${skill_dirs[@]}"; do
  validate_skill "$skill_dir"
  echo "valid: $(basename "$skill_dir")"
done

install_stage=Antigravity
completed_stages=none
report_install_failure() {
  local status="$?"
  if [ "$status" -ne 0 ]; then
    printf 'Install stopped during %s; completed stages: %s. Partial changes may remain. Fix the reported error and rerun the same command.\n' "$install_stage" "$completed_stages" >&2
  fi
}
trap report_install_failure EXIT
sync_antigravity "$@"
completed_stages=Antigravity
install_stage=Codex

echo
echo "== Symlink Codex =="
for skill_dir in "${skill_dirs[@]}"; do
  ensure_link "$codex_skills_dir" "$skill_dir"
done

echo
completed_stages="Antigravity, Codex"
install_stage=Claude
echo "== Symlink Claude =="
for skill_dir in "${skill_dirs[@]}"; do
  ensure_link "$claude_skills_dir" "$skill_dir"
done

echo
completed_stages="Antigravity, Codex, Claude"
install_stage=dependencies
echo "== Symlink Shared References =="
ensure_named_link "$codex_skills_dir" "shared" "$repo_root/shared"
ensure_named_link "$claude_skills_dir" "shared" "$repo_root/shared"

echo
echo "== Symlink Product Templates =="
ensure_named_link "$codex_skills_dir" "templates" "$repo_root/templates"
ensure_named_link "$claude_skills_dir" "templates" "$repo_root/templates"

for root in "$codex_skills_dir" "$claude_skills_dir"; do
  for name in "${skill_dirs[@]##*/}" shared templates; do
    target="$root/$name"
    [ -L "$target" ] && [ "$(readlink "$target")" = "$repo_root/$name" ] && [ -d "$target" ] || {
      echo "installed link is not resolvable: $target" >&2; exit 1;
    }
  done
done

completed_stages="Antigravity, Codex, Claude, dependencies"
install_stage="design defaults"
if [ "$design_defaults" -eq 1 ]; then
  echo
  echo "== Activate Global Design Defaults =="
  if [ ! -e "$design_agents_file" ]; then
    mkdir -p "$(dirname "$design_agents_file")"
    : > "$design_agents_file"
  fi
  if ! grep -Fq "$design_marker_start" "$design_agents_file"; then
    original_file="$(mktemp "$(dirname "$design_agents_file")/.AGENTS.md.original.XXXXXX")"
    temp_file="$(mktemp "$(dirname "$design_agents_file")/.AGENTS.md.XXXXXX")"
    cp "$design_agents_file" "$original_file"
    cp -p "$design_agents_file" "$temp_file"
    if [ -s "$temp_file" ] && [ "$(tail -c 1 "$temp_file" | wc -l | tr -d ' ')" = "0" ]; then
      printf '\n' >> "$temp_file"
    fi
    printf '\n%s\n' "$design_marker_start" >> "$temp_file"
    cat "$design_policy" >> "$temp_file"
    printf '\n%s\n' "$design_marker_end" >> "$temp_file"
    if ! cmp -s "$design_agents_file" "$original_file"; then
      rm -f "$temp_file" "$original_file"
      echo "AGENTS.md changed during activation; refusing to overwrite concurrent edits" >&2
      exit 1
    fi
    mv "$temp_file" "$design_agents_file"
    rm -f "$original_file"
    echo "appended marked design defaults to $design_agents_file"
  else
    echo "design defaults already present in $design_agents_file"
  fi
fi

echo
echo "done"
