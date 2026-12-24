#!/usr/bin/env bash
# Cherry-picks the commits a merged PR added to its base branch and pushes them to
# TARGET. On a conflict, comments on the merged PR and fails.
#
# Needs a full checkout that can push, GH_TOKEN, TARGET, PR_NUMBER and MERGE_SHA.
set -euo pipefail

# A squash merge adds one commit, a rebase merge one per commit of the PR: walk
# back from the last one while the commits belong to this PR
commits=()
sha=${MERGE_SHA}
while [[ -n $(gh api "repos/${GITHUB_REPOSITORY}/commits/${sha}/pulls" \
  --jq ".[] | select(.number == ${PR_NUMBER}) | .number") ]]; do
  commits=("${sha}" "${commits[@]}")
  sha=$(git rev-parse "${sha}^")
done
if [[ ${#commits[@]} -eq 0 ]]; then
  echo "::error::No commit of PR #${PR_NUMBER} found at ${MERGE_SHA}"
  exit 1
fi

git config user.name "github-actions[bot]"
git config user.email "41898282+github-actions[bot]@users.noreply.github.com"

# Retried: TARGET also moves with the continuous releases
for attempt in 1 2 3; do
  git fetch origin "refs/heads/${TARGET}"
  git checkout --detach FETCH_HEAD
  base=$(git rev-parse HEAD)

  # --empty=drop: commits already carried to TARGET are skipped
  if ! git cherry-pick -x --empty=drop "${commits[@]}"; then
    git cherry-pick --abort
    gh pr comment "${PR_NUMBER}" --body "The cherry-pick to \`${TARGET}\` conflicts, do it by hand: \`git cherry-pick -x ${commits[*]}\`"
    echo "::error::Conflict while cherry-picking to ${TARGET}"
    exit 1
  fi
  if [[ $(git rev-parse HEAD) == "${base}" ]]; then
    echo "::notice::${TARGET} already has these changes, nothing to do"
    exit 0
  fi
  if git push origin "HEAD:refs/heads/${TARGET}"; then
    echo "Pushed to ${TARGET}"
    exit 0
  fi
  echo "::warning::Push to ${TARGET} rejected (attempt ${attempt})"
done
echo "::error::Could not push to ${TARGET}"
exit 1
