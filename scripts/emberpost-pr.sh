#!/usr/bin/env bash
set -euo pipefail

case "$UPDATE_MODE" in
  pull-request|auto-merge) ;;
  *) echo "::error::DOWNSTREAM_UPDATE_MODE must be pull-request or auto-merge"; exit 1 ;;
esac

branch=automation/update-emberpost
title="fix(deps): update default Emberpost to ${EMBERPOST_VERSION}"
body="Tested ${EMBERPOST_TAG} at ${EMBERPOST_SHA}."
if [[ -n "${SOURCE_REPOSITORY:-}" ]]; then
  body="Tested [${SOURCE_REPOSITORY} ${EMBERPOST_TAG}](${GITHUB_SERVER_URL}/${SOURCE_REPOSITORY}/releases/tag/${EMBERPOST_TAG}) at ${EMBERPOST_SHA}."
fi
bot="${APP_SLUG}[bot]"
git add -- README.md .github/emberpost-compatibility.json
if git diff --cached --quiet; then
  echo "Already tested with Emberpost ${EMBERPOST_VERSION}."
  exit 0
fi
git -c user.name="$bot" -c user.email="$bot@users.noreply.github.com" commit -m "$title"
head=$(git rev-parse HEAD)
files=$(git diff --name-only "$GITHUB_SHA" "$head")
if [[ "$files" != $'.github/emberpost-compatibility.json\nREADME.md' ]]; then
  echo "::error::Unexpected version update files"
  exit 1
fi

# Only reuse a PR from this repository's automation branch.
pulls="repos/$GITHUB_REPOSITORY/pulls"
number=$(gh api "$pulls?state=open&base=main&head=$GITHUB_REPOSITORY_OWNER:$branch" --jq '.[0].number // empty')
if [[ -n "$number" ]]; then
  [[ "$(gh api "$pulls/$number" --jq '.user.login')" == "$bot" ]] || {
    echo "::error::Existing pull request belongs to another author"
    exit 1
  }
  # Clear any queued merge left by the previous workflow before replacing its head.
  if [[ "$(gh api "$pulls/$number" --jq '.auto_merge != null')" == true ]]; then
    gh pr merge "$number" --disable-auto
  fi
fi

git push --force-with-lease origin "HEAD:refs/heads/$branch"
if [[ -n "$number" ]]; then
  gh pr edit "$number" --title "$title" --body "$body"
else
  url=$(gh pr create --base main --head "$branch" --title "$title" --body "$body" --label dependencies)
  number=${url##*/}
fi

if [[ "$UPDATE_MODE" == auto-merge ]]; then
  identity=$(gh api "$pulls/$number" --jq '[.user.login, .head.repo.full_name, .head.ref, .base.ref, .head.sha, .draft] | @tsv')
  expected=$(printf '%s\t%s\t%s\tmain\t%s\tfalse' "$bot" "$GITHUB_REPOSITORY" "$branch" "$head")
  if [[ "$identity" != "$expected" ]]; then
    echo "::error::Refusing to merge an unexpected pull request"
    exit 1
  fi
  gh pr merge "$number" --repo "$GITHUB_REPOSITORY" --merge --admin --match-head-commit "$head" --delete-branch
fi
