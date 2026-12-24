#!/usr/bin/env bash
# Bumps YQ_VERSION and the pinned SHA-256 values in the Dockerfile when a newer
# mikefarah/yq release exists.
#
# Usage: update-yq.sh   (run from the repository root, needs an authenticated gh)
# Writes "version" to GITHUB_OUTPUT when the Dockerfile was changed.
set -euo pipefail

REPO="mikefarah/yq"
FILE="Dockerfile"

# The latest release excludes drafts and pre-releases
latest=$(gh api "repos/${REPO}/releases/latest" --jq .tag_name)
# The tag ends up in a Dockerfile, a branch name and URLs: accept only the known format
if [[ ! "${latest}" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  echo "::error::Unexpected ${REPO} tag format: ${latest}"
  exit 1
fi

current=$(sed -n 's/^ARG YQ_VERSION=//p' "${FILE}")
if [[ -z "${current}" ]]; then
  echo "::error::No 'ARG YQ_VERSION=' line in ${FILE}"
  exit 1
fi
# Never downgrade
if [[ "${current}" == "${latest}" || "$(printf '%s\n%s\n' "${current}" "${latest}" | sort -V | tail -n1)" != "${latest}" ]]; then
  echo "yq is up to date (latest: ${latest})"
  exit 0
fi
echo "${FILE}: ${current} -> ${latest}"

tmp=$(mktemp -d)
trap 'rm -rf "${tmp}"' EXIT

declare -A sha
for arch in amd64 arm64; do
  curl -fsSL --retry 3 --max-time 300 --max-filesize 50000000 -o "${tmp}/yq-${arch}" \
    "https://github.com/${REPO}/releases/download/${latest}/yq_linux_${arch}"
  sha[${arch}]=$(sha256sum "${tmp}/yq-${arch}" | cut -d' ' -f1)
  # The download must match the digest GitHub recorded when the asset was uploaded
  digest=$(gh api "repos/${REPO}/releases/tags/${latest}" \
    --jq ".assets[] | select(.name == \"yq_linux_${arch}\") | .digest")
  if [[ "${digest}" != "sha256:${sha[${arch}]}" ]]; then
    echo "::error::yq_linux_${arch} checksum mismatch: downloaded ${sha[${arch}]}, release says '${digest}'"
    exit 1
  fi
done

# Each YQ_SHA256 line follows the test of its architecture
sed -i \
  -e "s/^ARG YQ_VERSION=.*/ARG YQ_VERSION=${latest}/" \
  -e "/\"\$YQ_ARCH\" = \"amd64\"/{n;s/YQ_SHA256=\"[0-9a-f]*\"/YQ_SHA256=\"${sha[amd64]}\"/}" \
  -e "/\"\$YQ_ARCH\" = \"arm64\"/{n;s/YQ_SHA256=\"[0-9a-f]*\"/YQ_SHA256=\"${sha[arm64]}\"/}" \
  "${FILE}"
# Fail rather than open a PR with a new version and a stale or missing checksum
for arch in amd64 arm64; do
  if ! grep -A1 "\"\$YQ_ARCH\" = \"${arch}\"" "${FILE}" | grep -q "YQ_SHA256=\"${sha[${arch}]}\""; then
    echo "::error::Could not set the ${arch} checksum in ${FILE}"
    exit 1
  fi
done

if [[ -n "${GITHUB_OUTPUT:-}" ]]; then
  echo "version=${latest}" >> "${GITHUB_OUTPUT}"
fi
