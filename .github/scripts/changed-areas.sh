#!/usr/bin/env bash
# Find the areas of the repo that changed, so CI can skip jobs for areas that did not change.
#
# Inputs (environment variables):
#   EVENT_NAME     GitHub event name, e.g. push, pull_request, schedule.
#   BASE_REF       Pull request target branch. Used for pull_request only.
#   BEFORE         Commit before the push. Used for push only.
#   GITHUB_OUTPUT  File that receives client=<true|false> and server=<true|false>.
set -euo pipefail

event_name="${EVENT_NAME:-}"

write_outputs() {
  echo "client=$1" >> "$GITHUB_OUTPUT"
  echo "server=$2" >> "$GITHUB_OUTPUT"
}

# Scheduled and manual runs check everything.
if [[ "$event_name" == "schedule" || "$event_name" == "workflow_dispatch" ]]; then
  write_outputs true true
  exit 0
fi

if [[ "$event_name" == "pull_request" ]]; then
  base="origin/${BASE_REF:-}"
else
  base="${BEFORE:-}"
  # First push to a branch has no previous commit.
  if [[ "$base" =~ ^0+$ ]] || ! git cat-file -e "$base" 2>/dev/null; then
    # A new repo has one commit and no parent. Check everything.
    if ! git rev-parse --verify --quiet HEAD~1 >/dev/null; then
      write_outputs true true
      exit 0
    fi
    base="HEAD~1"
  fi
fi

files=$(git diff --name-only "$base"...HEAD)
echo "$files"

# Changes to CI config re-run everything.
ci=$(grep -qE '^\.github/' <<< "$files" && echo true || echo false)
client=$(grep -qE '^client/' <<< "$files" && echo true || echo "$ci")
server=$(grep -qE '^server/' <<< "$files" && echo true || echo "$ci")
write_outputs "$client" "$server"
