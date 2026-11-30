#!/usr/bin/env bash
# Print a pull request's review feedback as JSON: review summaries,
# conversation comments, and inline review threads (unresolved only, unless
# --all is given).
#
# usage: pr-feedback.sh [--all] [<number> | <url> | <branch>]
#
# With no argument, the PR for the current branch is used. That lookup needs
# the branch to track its remote (git branch --set-upstream-to=...); pass the
# PR number or URL otherwise.
set -euo pipefail

all=false
if [[ "${1:-}" == "--all" ]]; then
  all=true
  shift
fi

url=$(gh pr view ${1:+"$1"} --json url -q .url)
IFS=/ read -r _ _ _ owner repo _ number <<<"$url"

query='
query($owner: String!, $repo: String!, $number: Int!) {
  repository(owner: $owner, name: $repo) {
    pullRequest(number: $number) {
      number url title headRefName baseRefName
      reviews(first: 100) {
        nodes { author { login } state body url }
      }
      comments(first: 100) {
        nodes { author { login } body url }
      }
      reviewThreads(first: 100) {
        nodes {
          id isResolved isOutdated path line originalLine
          comments(first: 100) {
            nodes { databaseId author { login } body diffHunk url }
          }
        }
      }
    }
  }
}'

filter='
.data.repository.pullRequest
| {
    number, url, title, headRefName, baseRefName,
    reviews: [.reviews.nodes[] | select(.body != "")
      | {author: .author.login, state, body, url}],
    comments: [.comments.nodes[]
      | {author: .author.login, body, url}],
    threads: [.reviewThreads.nodes[] | select('"$all"' or (.isResolved | not))
      | {
          id, isResolved, isOutdated, path,
          line: (.line // .originalLine),
          diffHunk: .comments.nodes[0].diffHunk,
          comments: [.comments.nodes[]
            | {id: .databaseId, author: .author.login, body, url}]
        }]
  }'

gh api graphql \
  -F owner="$owner" -F repo="$repo" -F number="$number" \
  -f query="$query" --jq "$filter"
