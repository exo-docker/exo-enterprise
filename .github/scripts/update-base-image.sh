#!/usr/bin/env bash
# Bumps the pinned digest of BASE_IMAGE in the Dockerfile when its tag was rebuilt.
#
# Usage: update-base-image.sh   (run from the repository root, needs docker buildx)
# Writes "image" and "digest" to GITHUB_OUTPUT when the Dockerfile was changed.
set -euo pipefail

FILE="Dockerfile"

pinned=$(sed -n 's/^ARG BASE_IMAGE=//p' "${FILE}")
if [[ ! "${pinned}" =~ ^([a-z0-9./_-]+:[A-Za-z0-9._-]+)@(sha256:[0-9a-f]{64})$ ]]; then
  echo "::error::No 'ARG BASE_IMAGE=name:tag@sha256:...' line in ${FILE}"
  exit 1
fi
image=${BASH_REMATCH[1]}
current=${BASH_REMATCH[2]}

latest=$(docker buildx imagetools inspect "${image}" --format '{{.Manifest.Digest}}')
# The digest ends up in a Dockerfile and a branch name
if [[ ! "${latest}" =~ ^sha256:[0-9a-f]{64}$ ]]; then
  echo "::error::Unexpected digest for ${image}: ${latest}"
  exit 1
fi
if [[ "${latest}" == "${current}" ]]; then
  echo "${image} is up to date (${current})"
  exit 0
fi

# Both published platforms must be there
platforms=$(docker buildx imagetools inspect "${image}@${latest}" --raw |
  jq -r '.manifests[].platform | "\(.os)/\(.architecture)"')
for platform in linux/amd64 linux/arm64; do
  if ! grep -qx "${platform}" <<< "${platforms}"; then
    echo "::error::${image}@${latest} has no ${platform} image"
    exit 1
  fi
done

echo "${image}: ${current} -> ${latest}"
sed -i "s|^ARG BASE_IMAGE=.*|ARG BASE_IMAGE=${image}@${latest}|" "${FILE}"

if [[ -n "${GITHUB_OUTPUT:-}" ]]; then
  {
    echo "image=${image}"
    echo "digest=${latest}"
  } >> "${GITHUB_OUTPUT}"
fi
