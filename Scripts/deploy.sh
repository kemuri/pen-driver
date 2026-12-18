#!/bin/zsh
# Default to a local rehearsal. Publishing never replaces the running app.
set -euo pipefail
cd "${0:A:h}/.."
mode=${1:---check}
case "$mode" in
  --check|--publish|--pages-only) ;;
  *) echo "Usage: Scripts/deploy.sh [--check | --publish | --pages-only]" >&2; exit 2 ;;
esac
(( $# <= 1 )) || exit 2
repo=kemuri/wdrive
version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Resources/Info.plist)
tag=v$version
commit=$(git rev-parse HEAD)
app=build/release/wdrive.app
python3 Scripts/site.py

check_source() {
  local remote
  remote=$(git ls-remote origin refs/heads/main)
  [[ "$remote" == "$commit"$'\t'refs/heads/main && "$(git rev-parse HEAD)" == "$commit" ]] || {
    echo "Push the release commit to origin/main first." >&2; exit 1
  }
  local changes
  changes=$(git status --porcelain -- Sources Tests Package.swift Resources Scripts build.sh site/releases.json site/options/16-hello)
  [[ -z "$changes" ]] || { echo "Commit the release inputs first:" >&2; echo "$changes" >&2; exit 1; }
}

if [[ "$mode" != --check ]]; then
  [[ "$(gh repo view --json nameWithOwner -q .nameWithOwner)" == "$repo" ]] || exit 1
  check_source
  pages=$(gh api "repos/$repo" --jq .has_pages)
  if [[ "$pages" == true ]]; then
    source_branch=$(gh api "repos/$repo/pages" --jq '.source.branch + ":" + .source.path')
    [[ "$source_branch" == "gh-pages:/" ]] || { echo "Unexpected Pages source: $source_branch" >&2; exit 1; }
  fi
fi

if [[ "$mode" == --pages-only ]]; then
  [[ "$(gh api "repos/$repo/releases/latest" --jq .tag_name)" == "$tag" ]] || exit 1
else
  flags=(--stage)
  if [[ "$mode" == --check ]]; then
    flags+=(--no-notarize)
  else
    tags=$(git ls-remote --tags origin "refs/tags/$tag")
    [[ -z "$tags" ]] || { echo "$tag exists. Use --pages-only or bump the version." >&2; exit 1; }
    xcrun notarytool history --keychain-profile "${WDRIVE_NOTARY_PROFILE:-wdrive}" >/dev/null
  fi
  swift test
  Scripts/release.sh "${flags[@]}"
  python3 Scripts/site.py --app "$app"
  if [[ "$mode" == --check ]]; then
    echo "Local check only. No installation, notarization or upload."
    exit 0
  fi
  check_source
  # The local filename is versioned. The public asset name must be stable across tags.
  cp "build/release/wdrive-$version.dmg" build/release/wdrive.dmg
  gh release create "$tag" build/release/wdrive.dmg --repo "$repo" --target "$commit" \
    --title "wdrive $version" --notes-file build/release-notes.md --latest
fi

# Publish just the public files. Build a fast-forward commit without checking
# out gh-pages or changing the user's index. Never force-push over a concurrent deploy.
curl -fsSL --retry 3 "https://github.com/$repo/releases/latest/download/wdrive.dmg" -o build/downloaded.dmg
if [[ "$mode" == --publish ]]; then cmp build/release/wdrive.dmg build/downloaded.dmg; fi
xcrun stapler validate build/downloaded.dmg
parent=()
branch=$(git ls-remote origin refs/heads/gh-pages)
if [[ -n "$branch" ]]; then
  git fetch -q origin refs/heads/gh-pages
  parent=(-p "$(git rev-parse FETCH_HEAD)")
fi
tree=$(
  for name in index.html release-notes.html Contact.svg share.png share-notes.png CNAME .nojekyll; do
    blob=$(git hash-object -w "build/site/$name")
    printf '100644 blob %s\t%s\n' "$blob" "$name"
  done | git mktree
)
if [[ -n "$branch" && "$(git rev-parse 'FETCH_HEAD^{tree}')" == "$tree" ]]; then
  page_commit=$(git rev-parse FETCH_HEAD)
else
  page_commit=$(git commit-tree "$tree" "${parent[@]}" -m "Publish wdrive $version from $commit")
  git push origin "${page_commit}:refs/heads/gh-pages"
fi
if [[ "$pages" == false ]]; then
  # GitHub can enable Pages asynchronously on the first gh-pages push.
  if ! gh api "repos/$repo/pages" --silent 2>/dev/null; then
    gh api "repos/$repo/pages" --method POST -f 'source[branch]=gh-pages' -f 'source[path]=/' --silent ||
      gh api "repos/$repo/pages" --silent
  fi
  [[ "$(gh api "repos/$repo/pages" --jq '.source.branch + ":" + .source.path')" == "gh-pages:/" ]] || exit 1
fi
echo "Checking Pages deployment for $page_commit…"
for attempt in {1..48}; do
  url=$(gh api "repos/$repo/pages" --jq .html_url)
  if curl -fsSL "${url}index.html?rev=$page_commit" -o build/live-index.html 2>/dev/null &&
     cmp -s build/site/index.html build/live-index.html &&
     curl -fsSL "${url}release-notes.html?rev=$page_commit" -o build/live-notes.html &&
     cmp -s build/site/release-notes.html build/live-notes.html &&
     curl -fsSL "${url}share.png?rev=$page_commit" -o build/live-share.png &&
     cmp -s build/site/share.png build/live-share.png &&
     curl -fsSL "${url}share-notes.png?rev=$page_commit" -o build/live-share-notes.png &&
     cmp -s build/site/share-notes.png build/live-share-notes.png; then
    echo "Live at $url"
    exit 0
  fi
  sleep 5
done
echo "GitHub Pages has not served both pages and share images yet. Inspect its build status before retrying --pages-only." >&2
exit 1
