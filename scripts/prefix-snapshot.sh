#!/bin/bash
# prefix-snapshot.sh: list what is installed in brew's prefix, so that CI can
# compare before an install and after the uninstall.
# shellcheck disable=SC2310,SC2311,SC2312
set -euo pipefail

prefix="$(brew --prefix)"
cellar="$(brew --cellar)"
for dir in bin sbin etc include lib opt share var/homebrew/linked var/homebrew/pinned
do
  if [[ -d "${prefix}/${dir}" ]]
  then
    find "${prefix}/${dir}" -print
  fi
done | LC_ALL=C sort
find "${cellar}" -maxdepth 2 -print | LC_ALL=C sort
