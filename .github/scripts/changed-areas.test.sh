#!/usr/bin/env bash
# Tests for changed-areas.sh. Each test makes a temporary git repo, runs the script in it and checks the outputs.
# Run: bash .github/scripts/changed-areas.test.sh
set -euo pipefail

script="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/changed-areas.sh"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

zero_sha="0000000000000000000000000000000000000000"
passed=0
failed=0

# Make an empty repo in a new folder and print its path.
new_repo() {
  local repo
  repo=$(mktemp -d "$work/repo.XXXXXX")
  git -C "$repo" init -q
  git -C "$repo" config user.name "test"
  git -C "$repo" config user.email "test@example.com"
  git -C "$repo" config commit.gpgsign false
  git -C "$repo" config core.autocrlf false
  echo "$repo"
}

# Add or change each file, then commit. Usage: commit_files <repo> <file>...
commit_files() {
  local repo="$1"
  shift
  local file
  for file in "$@"; do
    mkdir -p "$repo/$(dirname "$file")"
    echo "$RANDOM" >> "$repo/$file"
  done
  git -C "$repo" add -A
  git -C "$repo" commit -q -m "change $*"
}

# Run the script in a repo. Usage: run_script <repo> <event> <base_ref> <before>
run_script() {
  local repo="$1"
  output="$work/output"
  : > "$output"
  (
    cd "$repo"
    EVENT_NAME="$2" BASE_REF="$3" BEFORE="$4" GITHUB_OUTPUT="$output" bash "$script" > /dev/null 2>&1
  ) || echo "script-failed" >> "$output"
}

# Check the outputs of the last run. Usage: expect <test name> <client> <server>
expect() {
  local name="$1"
  local want="client=$2 server=$3"
  local got
  got=$(grep -E '^(client|server)=|^script-failed$' "$output" | tr '\n' ' ' | sed 's/ $//' || true)
  if [[ "$got" == "$want" ]]; then
    echo "PASS  $name"
    passed=$((passed + 1))
  else
    echo "FAIL  $name"
    echo "      want: $want"
    echo "      got:  $got"
    failed=$((failed + 1))
  fi
}

test_schedule_checks_everything() {
  local repo
  repo=$(new_repo)
  commit_files "$repo" README.md
  run_script "$repo" schedule "" ""
  expect "schedule checks everything" true true
}

test_manual_run_checks_everything() {
  local repo
  repo=$(new_repo)
  commit_files "$repo" README.md
  run_script "$repo" workflow_dispatch "" ""
  expect "manual run checks everything" true true
}

test_first_push_to_new_repo_checks_everything() {
  local repo
  repo=$(new_repo)
  commit_files "$repo" README.md
  run_script "$repo" push "" "$zero_sha"
  expect "first push to a new repo checks everything" true true
}

test_first_push_with_unknown_before_checks_everything() {
  local repo
  repo=$(new_repo)
  commit_files "$repo" README.md
  run_script "$repo" push "" "1234567890abcdef1234567890abcdef12345678"
  expect "push to a new repo with an unknown before commit checks everything" true true
}

test_push_without_before_uses_parent_commit() {
  local repo
  repo=$(new_repo)
  commit_files "$repo" server/a.cs
  commit_files "$repo" client/a.ts
  run_script "$repo" push "" "$zero_sha"
  expect "push with no before commit compares with the parent commit" true false
}

test_push_client_change() {
  local repo before
  repo=$(new_repo)
  commit_files "$repo" README.md
  before=$(git -C "$repo" rev-parse HEAD)
  commit_files "$repo" client/a.ts
  run_script "$repo" push "" "$before"
  expect "push with a client change checks the client only" true false
}

test_push_server_change() {
  local repo before
  repo=$(new_repo)
  commit_files "$repo" README.md
  before=$(git -C "$repo" rev-parse HEAD)
  commit_files "$repo" server/a.cs
  run_script "$repo" push "" "$before"
  expect "push with a server change checks the server only" false true
}

test_push_ci_change_checks_everything() {
  local repo before
  repo=$(new_repo)
  commit_files "$repo" README.md
  before=$(git -C "$repo" rev-parse HEAD)
  commit_files "$repo" .github/workflows/ci.yml
  run_script "$repo" push "" "$before"
  expect "push with a CI change checks everything" true true
}

test_push_other_change_checks_nothing() {
  local repo before
  repo=$(new_repo)
  commit_files "$repo" README.md
  before=$(git -C "$repo" rev-parse HEAD)
  commit_files "$repo" README.md
  run_script "$repo" push "" "$before"
  expect "push with no client, server or CI change checks nothing" false false
}

test_pull_request_compares_with_base_branch() {
  local repo
  repo=$(new_repo)
  commit_files "$repo" README.md
  git -C "$repo" update-ref refs/remotes/origin/main HEAD
  commit_files "$repo" client/a.ts
  commit_files "$repo" server/a.cs
  run_script "$repo" pull_request main ""
  expect "pull request compares all commits with the base branch" true true
}

test_pull_request_ignores_base_branch_changes() {
  local repo branch
  repo=$(new_repo)
  commit_files "$repo" README.md
  branch=$(git -C "$repo" rev-parse HEAD)
  commit_files "$repo" server/a.cs
  git -C "$repo" update-ref refs/remotes/origin/main HEAD
  git -C "$repo" reset -q --hard "$branch"
  commit_files "$repo" client/a.ts
  run_script "$repo" pull_request main ""
  expect "pull request ignores new commits on the base branch" true false
}

for test in $(declare -F | awk '{print $3}' | grep '^test_'); do
  "$test"
done

echo
echo "$passed passed, $failed failed"
[[ "$failed" -eq 0 ]]
