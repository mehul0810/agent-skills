#!/usr/bin/env bash
set -eu
cd "$(dirname "$0")/.."
# Positional arguments to bash -n are not additional scripts.
find . -type d \( -name .git -o -name node_modules \) -prune -o \
  -type f -name '*.sh' -exec sh -c 'for file do bash -n "$file" || exit 1; done' sh {} +
