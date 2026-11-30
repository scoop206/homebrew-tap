#!/bin/bash
# no-nvim-test.sh: installing frame must not install Neovim or fzf, and without
# an nvim on PATH frame must say so.
#
# Expects frame to be installed from the tap, on a machine that had neither.
# Changes nothing.
set -euo pipefail

formula="${FORMULA:-scoop206/tap/frame}"
prefix="$(brew --prefix)"
work="$(mktemp -d /tmp/frame-nonvim.XXXXXX)"
trap 'rm -rf "${work}"' EXIT

fail() {
  echo "FAIL: $*" >&2
  exit 1
}

installed="$(brew list --formula -1)"
deps="$(brew deps --formula "${formula}")"
for name in neovim fzf
do
  if grep -qxF "${name}" <<<"${installed}"
  then
    fail "${name} is installed"
  fi
  if grep -qxF "${name}" <<<"${deps}"
  then
    fail "${name} is a dependency of ${formula}"
  fi
  echo "ok: ${name} is neither installed nor a dependency"
done

mkdir -p "${work}/stubs" "${work}/home" "${work}/w"
printf '#!/bin/sh\nexec cat\n' >"${work}/stubs/claude"
chmod +x "${work}/stubs/claude"
path="${work}/stubs:${prefix}/bin:/usr/bin:/bin:/usr/sbin:/sbin"
if PATH="${path}" command -v nvim
then
  fail "there is an nvim on PATH"
fi

code=0
output="$(
  unset XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME XDG_RUNTIME_DIR
  HOME="${work}/home" FRAME_RUNDIR="${work}/run" PATH="${path}" \
    "${prefix}/bin/frame" shell -C "${work}/w" jam 2>&1
)" || code="$?"
echo "${output}"
[[ "${code}" == 127 ]] || fail "expected exit 127, got ${code}"
grep -qF "missing required dependency" <<<"${output}" || fail "no missing dependency message"
grep -qE "nvim .*brew install neovim" <<<"${output}" || fail "the message doesn't say how to get nvim"
if grep -qF "claude —" <<<"${output}"
then
  fail "claude was reported missing too"
fi
echo "ok: frame shell refuses without nvim"
