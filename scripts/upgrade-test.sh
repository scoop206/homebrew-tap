#!/bin/bash
# upgrade-test.sh: upgrade frame under a running frame, and check it survives.
#
# For CI only: it runs brew upgrade and edits the tap's checked-out formula
# (restored on exit). Expects frame to be installed from the tap, and NVIM_BIN
# to be the path of an nvim, which the formula doesn't provide. The "new"
# version is the installed one's own source, repacked as 99.0.0 with a marker.
# Single-quoted $ is for vim and sh to expand.
# shellcheck disable=SC2016,SC2310,SC2311,SC2312
set -euo pipefail

if [[ "${CI:-}" != "true" ]]
then
  echo "upgrade-test.sh changes the local brew install, so it only runs in CI" >&2
  exit 1
fi

nvim="${NVIM_BIN:?set NVIM_BIN to the path of an nvim}"
[[ -x "${nvim}" ]]
formula="${FORMULA:-scoop206/tap/frame}"
tap="${formula%/*}"
new="99.0.0"

prefix="$(brew --prefix)"
cellar="$(brew --cellar)"
tap_dir="$(brew --repository "${tap}")"
formula_file="${tap_dir}/Formula/frame.rb"
# Short, for the socket path limit, and not under $HOME, which brew's build
# sandbox can't read.
work="$(mktemp -d /tmp/frame-up.XXXXXX)"
socket="${work}/run/shell-jam.nvim"

cleanup()
{
  if [[ -S "${socket}" ]]
  then
    "${nvim}" --headless --server "${socket}" --remote-expr 'execute("qa!")' &>/dev/null || true
  fi
  if [[ -f "${work}/frame.rb" ]]
  then
    cp "${work}/frame.rb" "${formula_file}"
  fi
  rm -rf "${work}"
}
trap cleanup EXIT

check()
{
  # check WHAT EXPECTED ACTUAL
  if [[ "$2" != "$3" ]]
  then
    echo "FAIL: $1: expected [$2], got [$3]" >&2
    exit 1
  fi
  echo "ok: $1 ($3)"
}

rpc()
{
  "${nvim}" --headless --server "${socket}" --remote-expr "$1" 2>&1
}

shopt -s nullglob
kegs=("${cellar}"/frame/*)
check "one version installed" 1 "${#kegs[@]}"
old="${kegs[0]##*/}"
check "frame on PATH is the installed one" "frame v${old}" "$("${prefix}/bin/frame" --version)"

# ── a frame, running the old version ─────────────────────────────────────────
mkdir -p "${work}/stubs" "${work}/w" "${work}/home"
printf '#!/bin/sh\nexec cat\n' >"${work}/stubs/claude"
# The window needs a terminal, so it is skipped: the frame is left detached.
printf '#!/bin/sh\n[ "$1" = --remote-ui ] && exit 0\nexec "%s" "$@"\n' "${nvim}" >"${work}/stubs/nvim"
chmod +x "${work}/stubs/claude" "${work}/stubs/nvim"

# frame's own environment: brew keeps the real HOME
frame()
{
  (
    cd "${work}/w"
    unset XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME XDG_RUNTIME_DIR
    HOME="${work}/home" FRAME_RUNDIR="${work}/run" FRAME_HEADLESS=1 \
      PATH="${work}/stubs:${prefix}/bin:${PATH}" "${prefix}/bin/frame" "$@"
  )
}

frame shell -C "${work}/w" jam
[[ -S "${socket}" ]]
root="$(rpc '$FRAME_ROOT')"
check "the session's root" "${prefix}/opt/frame/libexec" "${root}"

# ── the upgrade ──────────────────────────────────────────────────────────────
src="$(brew --cache --build-from-source --formula "${formula}")"
mkdir "${work}/src"
tar -xzf "${src}" -C "${work}/src" --strip-components 1
echo "upgraded" >"${work}/src/UPGRADE_MARKER"
mv "${work}/src" "${work}/frame-${new}"
tar -czf "${work}/frame-${new}.tar.gz" -C "${work}" "frame-${new}"
sha="$(shasum -a 256 "${work}/frame-${new}.tar.gz" | cut -d' ' -f1)"

cp "${formula_file}" "${work}/frame.rb"
# A pre-release formula has a version line, which would beat the url's.
sed -e "/^  version /d" -e "s|^  url \".*\"|  url \"file://${work}/frame-${new}.tar.gz\"|" \
  -e "s|^  sha256 \".*\"|  sha256 \"${sha}\"|" "${work}/frame.rb" >"${formula_file}"
brew upgrade --build-from-source --formula "${formula}"
brew cleanup "${formula}"

kegs=("${cellar}"/frame/*)
check "only the new version is left" "${cellar}/frame/${new}" "${kegs[*]}"

# ── the same frame, still running ────────────────────────────────────────────
[[ -S "${socket}" ]]
check "its root is unchanged" "${root}" "$(rpc '$FRAME_ROOT')"
check "it runs the new CLI" "frame v${new}" "$(rpc 'trim(system([$FRAME_ROOT."/bin/frame", "--version"]))')"
check "it reads the new files" "upgraded" "$(rpc 'readfile($FRAME_ROOT."/UPGRADE_MARKER")[0]')"
check "its data files" 111 \
  "$(rpc 'filereadable($FRAME_ROOT."/kv.defaults") . filereadable($FRAME_ROOT."/buffers.json") . filereadable($FRAME_ROOT."/layouts/session.lua")')"
check "frame on PATH" "frame v${new}" "$(frame --version)"
listing="$(frame ls)"
[[ "${listing}" == *jam* ]]
frame stop -f shell/jam
[[ ! -S "${socket}" ]]
echo "ok: listed and stopped"

# ── a frame booted after it ──────────────────────────────────────────────────
frame shell -C "${work}/w" jam
check "a new session's root" "${root}" "$(rpc '$FRAME_ROOT')"
frame stop -f shell/jam

# ── what it wrote to the home directory ──────────────────────────────────────
# frame's own places, and those of nvim and zsh, which it runs.
stray="$(cd "${work}/home" && find . -type f | grep -vE \
  '^\./(\.config/frame|\.local/(share|state)/frame|\.(config|cache)/nvim|\.local/(share|state)/nvim|\.zcompdump|\.zsh_history)' || true)"
check "files outside frame's own directories" "" "${stray}"

# Back to the released formula, so that the uninstall uses it.
cp "${work}/frame.rb" "${formula_file}"
