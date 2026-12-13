#!/bin/bash
# bump-formula.sh VERSION                point Formula/frame.rb at a release
# bump-formula.sh --commit SHA VERSION   …or at a commit, as a pre-release
#
# The first form needs the tag vVERSION on GitHub. The second is for running the
# tap's CI before VERSION is tagged: SHA (all 40 digits) must be on frame's main
# on GitHub, and VERSION is written out, since the url doesn't carry it. A later
# run of the first form turns that back into the plain tagged formula.
#
# Downloads the source archive, checks that it is frame, writes the url and
# sha256, and shows the diff. The formula is only changed after you confirm.
# Commits and pushes nothing.
# shellcheck disable=SC2310,SC2311,SC2312
set -euo pipefail

repo="scoop206/frame"
formula="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/Formula/frame.rb"
usage="usage: bump-formula.sh [--commit SHA] X.Y.Z"

die()
{
  echo "bump-formula.sh: $*" >&2
  exit 1
}

commit=""
if [[ "${1:-}" == "--commit" ]]
then
  commit="${2:-}"
  [[ "${commit}" =~ ^[0-9a-f]{40}$ ]] || die "${usage} (SHA in full)"
  shift 2
fi
version="${1:-}"
[[ "$#" == 1 && "${version}" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "${usage}"
tag="v${version}"

remote_tag="$(git ls-remote --tags "https://github.com/${repo}.git" "refs/tags/${tag}")"
if [[ -n "${commit}" ]]
then
  [[ -z "${remote_tag}" ]] || die "${tag} is already tagged; use bump-formula.sh ${version}"
  # GitHub serves archives of commits that exist only in someone's fork.
  relation="$(gh api "repos/${repo}/compare/main...${commit}" --jq .status)" ||
    die "GitHub has no commit ${commit}"
  [[ "${relation}" == "behind" || "${relation}" == "identical" ]] ||
    die "${commit} is not on ${repo}'s main (${relation})"
  url="https://github.com/${repo}/archive/${commit}.tar.gz"
  top="frame-${commit}"
else
  [[ -n "${remote_tag}" ]] || die "there is no tag ${tag} on GitHub"
  url="https://github.com/${repo}/archive/refs/tags/${tag}.tar.gz"
  top="frame-${version}"
fi

tmp="$(mktemp -d)"
trap 'rm -rf "${tmp}"' EXIT
# A fresh tag can take a moment to become downloadable.
curl -fsSL --retry 5 --retry-delay 3 --retry-all-errors -o "${tmp}/frame.tar.gz" "${url}"
listing="$(tar -tzf "${tmp}/frame.tar.gz")"
grep -qxF "${top}/bin/frame" <<<"${listing}" || die "${url} is not a frame source archive"
grep -qxF "${top}/lib/root.sh" <<<"${listing}" ||
  die "${commit:-${tag}} has no lib/root.sh: its frames would not survive a brew upgrade"
sha="$(shasum -a 256 "${tmp}/frame.tar.gz" | cut -d' ' -f1)"
[[ "${sha}" =~ ^[0-9a-f]{64}$ ]] || die "could not compute the sha256"

# Only lines at the top level of the class (two spaces) are touched.
urls=0
shas=0
while IFS= read -r line
do
  case "${line}" in
    "  # PLACEHOLDER:"* | "  # PRE-RELEASE:"* | "  version "* | "  revision "*)
      continue
      ;;
    '  url "'*)
      urls="$((urls + 1))"
      if [[ -n "${commit}" ]]
      then
        echo "  # PRE-RELEASE: an untagged commit. scripts/bump-formula.sh VERSION replaces it."
        line="  url \"${url}\""$'\n'"  version \"${version}\""
      else
        line="  url \"${url}\""
      fi
      ;;
    '  sha256 "'*)
      shas="$((shas + 1))"
      line="  sha256 \"${sha}\""
      ;;
    *) ;;
  esac
  printf '%s\n' "${line}"
done <"${formula}" >"${tmp}/frame.rb"
[[ "${urls}" == 1 && "${shas}" == 1 ]] || die "expected one url line and one sha256 line in ${formula}"
ruby -c "${tmp}/frame.rb" >/dev/null

if cmp -s "${formula}" "${tmp}/frame.rb"
then
  echo "Formula/frame.rb is already there."
  exit 0
fi
diff -u "${formula}" "${tmp}/frame.rb" || true

# From the terminal, not stdin, so that nothing can be piped in.
# shellcheck disable=SC2188
if ! { : </dev/tty; } 2>/dev/null
then
  die "needs a terminal to confirm on; the formula was not changed"
fi
read -r -p "Write this to Formula/frame.rb? [y/N] " answer </dev/tty
[[ "${answer}" == "y" ]] || die "not confirmed; the formula was not changed"
cat "${tmp}/frame.rb" >"${formula}"

if [[ -n "${commit}" ]]
then
  echo "Formula/frame.rb is at ${commit}, as ${version}. Don't announce the tap like this."
  exit 0
fi
echo "Formula/frame.rb is at ${version}. Next, from the tap:"
echo "  git switch -c frame-${version} && git commit -am 'frame ${version}' && git push -u origin HEAD"
echo "  gh pr create --fill   # merge once CI passes"
