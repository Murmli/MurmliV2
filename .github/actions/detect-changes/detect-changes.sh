#!/usr/bin/env bash
set -euo pipefail

areas=(app auth website admin backend)

# The only mapping from paths to areas, for the diff and for the fingerprints.
set_areas_of_path() {
  case "$1" in
    src/app/* | src/widgetbook/*)
      areas_of_path=(app)
      ;;
    src/backend/*)
      areas_of_path=(backend)
      ;;
    src/auth/*)
      areas_of_path=(auth backend)
      ;;
    src/website/*)
      areas_of_path=(website backend)
      ;;
    src/admin/*)
      areas_of_path=(admin backend)
      ;;
    src/sync-cases/*)
      areas_of_path=(app backend)
      ;;
    docs/* | .agents/* | .claude/* | .vscode/* | AGENTS.md | CLAUDE.md | README.md)
      areas_of_path=()
      ;;
    *)
      areas_of_path=("${areas[@]}")
      ;;
  esac
}

declare -A affected
for area in "${areas[@]}"; do
  affected[$area]=true
done

if [ "$GITHUB_EVENT_NAME" = pull_request ]; then
  # Files instead of process substitution, which would hide a failing git command.
  work_directory=$(mktemp -d)
  trap 'rm -rf "$work_directory"' EXIT

  # HEAD is the merge commit of the pull request, its first parent already contains the lower layers of a stack.
  # A rename must also report its old path, hence --no-renames.
  git diff -z --name-only --no-renames HEAD^1 HEAD > "$work_directory/changed-paths"
  if [ -s "$work_directory/changed-paths" ]; then
    for area in "${areas[@]}"; do
      affected[$area]=false
    done
    while IFS= read -r -d '' changed_path; do
      set_areas_of_path "$changed_path"
      for area in "${areas_of_path[@]}"; do
        affected[$area]=true
      done
    done < "$work_directory/changed-paths"
  fi

  git ls-tree -r -z --full-tree HEAD > "$work_directory/tree"
  while IFS= read -r -d '' entry; do
    # An entry is "<mode> <type> <object>", a tab and the path.
    set_areas_of_path "${entry#*$'\t'}"
    for area in "${areas_of_path[@]}"; do
      printf '%s\0' "$entry" >> "$work_directory/$area"
    done
  done < "$work_directory/tree"

  # The week in the key lets a marker expire, so that changes to the runners and their tools show up.
  week=$(date -u +%G-W%V)
  for area in "${areas[@]}"; do
    fingerprint=$(sha256sum < "$work_directory/$area")
    echo "$area-marker-key=checked-area-$area-$week-${fingerprint%% *}" >> "$GITHUB_OUTPUT"
  done
fi

for area in "${areas[@]}"; do
  echo "$area=${affected[$area]}" >> "$GITHUB_OUTPUT"
done
