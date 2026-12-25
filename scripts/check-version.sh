#!/bin/sh
# Verify that a release tag matches the version in package.json.
# Reused by the release workflow and runnable locally.
#
#   scripts/check-version.sh v0.1.0
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
cd "$ROOT"

tag=${1:-}
if [ -z "$tag" ]; then
  echo "usage: check-version.sh TAG" >&2
  exit 2
fi

version=$(sed -n 's/^[[:space:]]*"version":[[:space:]]*"\([^"]*\)".*/\1/p' package.json | head -n1)
if [ -z "$version" ]; then
  echo "check-version: package.json has no version" >&2
  exit 1
fi

if [ "v$version" != "$tag" ]; then
  echo "Tag $tag does not match package.json version $version" >&2
  exit 1
fi

echo "Tag $tag matches package.json version $version"
