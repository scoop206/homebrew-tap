#!/bin/bash
# release.sh VERSION NOTES_FILE: release frame, then bump the formula.
#
#   FRAME_REPO=~/git_repos/frame scripts/release.sh 0.2.0 notes.md
#
# Tags FRAME_REPO's main (which must be clean, pushed and green in CI) as
# vVERSION, pushes that tag, makes the GitHub release, and hands over to
# bump-formula.sh. Never moves or replaces a tag or a release. Nothing is
# created until you type the version at the prompt; there is no way around it.
# --check runs the checks only.
# shellcheck disable=SC2310,SC2311,SC2312
set -euo pipefail

repo="scoop206/frame"
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

die()
{
  echo "release.sh: $*" >&2
  exit 1
}

check_only=0
if [[ "${1:-}" == "--check" ]]
then
  check_only=1
  shift
fi
version="${1:-}"
notes="${2:-}"
[[ "${version}" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "usage: release.sh [--check] X.Y.Z NOTES_FILE"
[[ -s "${notes}" ]] || die "the notes file is missing or empty: ${notes:-(none given)}"
: "${FRAME_REPO:?set FRAME_REPO to your frame checkout}"
tag="v${version}"

git_frame() { git --no-pager -C "${FRAME_REPO}" "$@"; }

for tool in git gh curl shasum ruby
do
  command -v "${tool}" >/dev/null || die "needs ${tool}"
done

# ── checks ───────────────────────────────────────────────────────────────────
origin="$(git_frame remote get-url origin)"
[[ "${origin}" =~ github\.com[:/]scoop206/frame(\.git)?$ ]] || die "${FRAME_REPO}'s origin is not ${repo}: ${origin}"
branch="$(git_frame symbolic-ref --short HEAD)"
[[ "${branch}" == "main" ]] || die "${FRAME_REPO} is on ${branch}, not main"
# Untracked .DS_Store files are Finder's, and can't reach the tag.
status="$(git_frame status --porcelain --untracked-files=all)"
status="$(grep -vE '^\?\? "?(.*/)?\.DS_Store"?$' <<<"${status}" || true)"
[[ -z "${status}" ]] || die "${FRAME_REPO} has uncommitted changes"
git_frame fetch --quiet --no-tags origin main
commit="$(git_frame rev-parse HEAD)"
upstream="$(git_frame rev-parse FETCH_HEAD)"
[[ "${commit}" == "${upstream}" ]] || die "main is not the same as origin/main"

if git_frame rev-parse --quiet --verify "refs/tags/${tag}" >/dev/null
then
  die "tag ${tag} already exists locally; it will not be replaced"
fi
# Not in a pipe or a test: a network error must not look like "no such tag".
remote_tag="$(git_frame ls-remote --tags origin "refs/tags/${tag}")"
[[ -z "${remote_tag}" ]] || die "tag ${tag} already exists on GitHub; it will not be replaced"
releases="$(gh release list --repo "${repo}" --limit 1000 --json tagName --jq '.[].tagName')"
if grep -qxF "${tag}" <<<"${releases}"
then
  die "a release for ${tag} already exists"
fi

runs="$(gh run list --repo "${repo}" --commit "${commit}" --json workflowName,conclusion --jq '.[] | .workflowName + " " + .conclusion')"
for workflow in macos linux
do
  grep -qxF "${workflow} success" <<<"${runs}" || die "the ${workflow} workflow has not passed on ${commit}"
done

# The archive must not carry what .gitattributes leaves out.
listing="$(git_frame archive "${commit}" | tar -tf -)"
if grep -qE '^(site|tests|\.github)/' <<<"${listing}"
then
  die "the source archive still has site/, tests/ or .github/"
fi
grep -qxF "bin/frame" <<<"${listing}" || die "the source archive has no bin/frame"

previous="$(git_frame tag --list 'v*' --sort=-v:refname | head -1)"
echo "Release ${tag} of ${repo}"
echo "  commit    ${commit}"
echo "  previous  ${previous:-none}"
echo "  notes     ${notes}"
if [[ -n "${previous}" ]]
then
  git_frame log --oneline --no-merges "${previous}..${commit}"
fi
if [[ "${check_only}" == 1 ]]
then
  echo "Checks passed. Nothing was created."
  exit 0
fi

# ── confirm ──────────────────────────────────────────────────────────────────
# From the terminal, not stdin, so that nothing can be piped in.
# shellcheck disable=SC2188
if ! { : </dev/tty; } 2>/dev/null
then
  die "needs a terminal to confirm on"
fi
read -r -p "Type ${version} to tag, push the tag and publish the release: " answer </dev/tty
[[ "${answer}" == "${version}" ]] || die "not confirmed; nothing was created"

# ── release ──────────────────────────────────────────────────────────────────
git_frame tag -a "${tag}" -m "frame ${tag}" "${commit}"
# Without --force, git refuses to update a tag that exists on the remote.
if ! git_frame push origin "refs/tags/${tag}:refs/tags/${tag}"
then
  git_frame tag -d "${tag}"
  die "the push failed; the local tag was removed again"
fi
gh release create "${tag}" --repo "${repo}" --verify-tag --title "frame ${tag}" --notes-file "${notes}" ||
  die "the tag is pushed but the release failed. Finish by hand:
  gh release create ${tag} --repo ${repo} --verify-tag --title 'frame ${tag}' --notes-file ${notes}
  ${here}/bump-formula.sh ${version}"

exec "${here}/bump-formula.sh" "${version}"
