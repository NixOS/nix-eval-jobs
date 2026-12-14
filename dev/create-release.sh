#!/usr/bin/env bash
# Usage: dev/create-release.sh [revision]
#
# The version in .version is "<nix major.minor>.<revision>". Without an
# argument the revision is incremented by one, or reset to 0 after a Nix
# major.minor bump.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" >/dev/null && pwd)"
cd "$SCRIPT_DIR/.."

repo=NixOS/nix-eval-jobs

if [[ "$(git symbolic-ref --short HEAD)" != "main" ]]; then
  echo "must be on main branch" >&2
  exit 1
fi

uncommitted_changes=$(git diff --compact-summary)
if [[ -n $uncommitted_changes ]]; then
  echo -e "There are uncommitted changes, exiting:\n${uncommitted_changes}" >&2
  exit 1
fi
git pull "git@github.com:${repo}" main
unpushed_commits=$(git log --format=oneline origin/main..main)
if [[ -n $unpushed_commits ]]; then
  echo -e "\nThere are unpushed changes, exiting:\n$unpushed_commits" >&2
  exit 1
fi

nix_version=$(nix eval --raw .#default.passthru.nixComponents.nix-cli.version)
nix_major_minor=$(echo "$nix_version" | cut -d. -f1-2)
current_version=$(<.version)
current_revision=${current_version##*.}
if [[ ${current_version%.*} != "$nix_major_minor" ]]; then
  default_revision=0
elif git ls-remote --exit-code --tags origin "refs/tags/v${current_version}" >/dev/null; then
  default_revision=$((current_revision + 1))
else
  # A Nix bump already reset .version without releasing it.
  default_revision=$current_revision
fi
revision="${1:-$default_revision}"
if [[ ! $revision =~ ^[0-9]+$ ]]; then
  echo "revision must be a number, got: ${revision}" >&2
  exit 1
fi

version="${nix_major_minor}.${revision}"
tag="v${version}"

if git ls-remote --exit-code --tags origin "refs/tags/${tag}" >/dev/null; then
  echo "Tag ${tag} already exists, exiting" >&2
  exit 1
fi

echo "Releasing ${version}"

if [[ $version != "$current_version" ]]; then
  echo "$version" >.version
  git add .version
  git branch -D "release-${version}" 2>/dev/null || true
  git checkout -b "release-${version}"
  git commit -m "release ${version}"
  git push --force origin "release-${version}"
  pr_url=$(gh pr create \
    --repo "$repo" \
    --base main \
    --head "release-${version}" \
    --title "Release ${version}" \
    --body "Release ${version} of nix-eval-jobs")
  gh pr merge --repo "$repo" "$pr_url" --auto --merge
  git checkout main

  while [[ "$(gh pr view --repo "$repo" "$pr_url" --json state -q .state)" != "MERGED" ]]; do
    echo "Waiting for PR to be merged..."
    sleep 10
  done

  git pull "git@github.com:${repo}" main
fi
git tag "${tag}"
git push origin "refs/tags/${tag}"
gh release create --repo "$repo" "${tag}" --title "${tag}" --generate-notes
