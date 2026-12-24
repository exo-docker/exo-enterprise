#!/usr/bin/env bash
# Commits the modified tracked files on PREFIX+VERSION and opens a PR, then closes
# the older bot PRs of the same PREFIX. The PR is labelled so that it gets
# cherry-picked to continuous-release-exo, which the continuous releases are built from.
#
# Usage: open-bump-pr.sh PREFIX VERSION TITLE BODY_FILE
# Needs a checkout that can push, GH_TOKEN and BASE (target branch).
set -euo pipefail

prefix=$1
branch=${prefix}$2
title=$3
body=$4

BOT_EMAIL="41898282+github-actions[bot]@users.noreply.github.com"
LABEL="cherry-pick:continuous-release-exo"

# A closed PR counts too: a rejected version is not proposed again
# Filtered on the owner: a fork PR with the same branch name must not block the update
existing=$(gh api "repos/${GITHUB_REPOSITORY}/pulls?state=all&head=${GITHUB_REPOSITORY_OWNER}:${branch}" \
  --jq '.[0] | select(. != null) | "\(.state) \(.html_url)"')
if [[ -n "${existing}" && "${existing%% *}" != "open" ]]; then
  echo "::notice::A PR was already closed for ${branch}, nothing to do"
  exit 0
fi

if [[ -n "${existing}" ]]; then
  # Still close the older PRs: a previous run may have failed doing it
  url=${existing#* }
else
  git config user.name "github-actions[bot]"
  git config user.email "${BOT_EMAIL}"
  git switch -c "${branch}"
  git commit -am "${title}"
  # A bot branch without PR is left over from a failed run: replace it
  if git ls-remote --exit-code origin "refs/heads/${branch}" > /dev/null; then
    git fetch --depth=1 origin "refs/heads/${branch}"
    if [[ "$(git log -1 --format=%ae FETCH_HEAD)" != "${BOT_EMAIL}" ]]; then
      echo "::error::${branch} exists and was not pushed by this workflow: open its PR or delete it"
      exit 1
    fi
    git push origin --delete "${branch}"
  fi
  git push origin "${branch}"
  # --force: creates the label, or updates it when it already exists
  gh label create "${LABEL}" --force --color 5319e7 --description "To cherry-pick to continuous-release-exo"
  url=$(gh pr create --base "${BASE}" --head "${branch}" --title "${title}" --body-file "${body}" --label "${LABEL}")
  echo "Opened ${url}"
fi

# Only bot PRs from this repository whose last commit is the workflow's: never close someone's own work
superseded=$(PREFIX="${prefix}" BRANCH="${branch}" gh api --paginate "repos/${GITHUB_REPOSITORY}/pulls?state=open&per_page=100" \
  --jq '.[] | select(.head.repo.full_name == env.GITHUB_REPOSITORY and .user.type == "Bot"
        and (.head.ref | startswith(env.PREFIX)) and .head.ref != env.BRANCH) | "\(.number):\(.head.sha)"')
for pr in ${superseded}; do
  number=${pr%%:*}
  author=$(gh api "repos/${GITHUB_REPOSITORY}/commits/${pr#*:}" --jq .commit.author.email)
  if [[ "${author}" != "${BOT_EMAIL}" ]]; then
    echo "::warning::PR #${number} has commits from someone else, close it by hand"
    continue
  fi
  gh pr close "${number}" --delete-branch --comment "Superseded by ${url}"
done
