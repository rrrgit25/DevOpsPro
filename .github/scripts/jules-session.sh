#!/usr/bin/env bash
# Create a Jules session that opens a PR automatically. Prints the session URL.
#   jules-session.sh <title> <prompt>
# Env: JULES_API_KEY (required), JULES_API, JULES_SOURCE, JULES_BRANCH (default main)
# API reference: https://developers.google.com/jules/api (v1alpha)
set -euo pipefail

title="${1:?title}"
prompt="${2:?prompt}"
: "${JULES_API_KEY:?JULES_API_KEY is not set}"
api="${JULES_API:-https://jules.googleapis.com/v1alpha}"
source="${JULES_SOURCE:?JULES_SOURCE, e.g. sources/github/owner/repo}"

body=$(jq -n \
  --arg title "$title" --arg prompt "$prompt" --arg source "$source" \
  --arg branch "${JULES_BRANCH:-main}" \
  '{title: $title, prompt: $prompt,
    sourceContext: {source: $source, githubRepoContext: {startingBranch: $branch}},
    automationMode: "AUTO_CREATE_PR"}')

# Key goes in a header read from stdin-free curl config so it never hits the process list.
resp=$(curl -fsS --retry 3 --retry-all-errors -X POST "${api}/sessions" \
  -H "Content-Type: application/json" \
  -K - --data-binary "$body" <<<"header = \"X-Goog-Api-Key: ${JULES_API_KEY}\"")

url=$(jq -r '.url // empty' <<<"$resp")
name=$(jq -r '.name // empty' <<<"$resp")
[ -n "$name" ] || { echo "Unexpected Jules response: $resp" >&2; exit 1; }
echo "${url:-https://jules.google.com/session/${name#sessions/}}"
