#!/usr/bin/env bash
#
# Updates the [czak] pacman repository stored as assets of the "latest" release.
#
#   publish.sh <dir with freshly built *.pkg.tar.zst>
#
# Run from the repository checkout, with GH_TOKEN and GH_REPO set.
#
set -euo pipefail
shopt -s nullglob

repo=czak
tag=latest
checkout=$PWD
new_packages=("$(realpath "$1")"/*.pkg.tar.zst)

work=$(mktemp -d)
cd "$work"

assets() { gh release view "$tag" --json assets --jq '.assets[].name'; }

# 1. Make sure the release exists
if ! gh release view "$tag" >/dev/null 2>&1; then
  gh release create "$tag" --latest --title "[$repo] pacman repository" --notes-file - <<EOF
Add to \`/etc/pacman.conf\`:

\`\`\`ini
[$repo]
SigLevel = Optional TrustAll
Server = https://github.com/$GH_REPO/releases/download/$tag
\`\`\`
EOF
fi

# 2. Fetch the current database (pacman reads it as $repo.db, repo-add wants .db.tar.gz)
if assets | grep -qx "$repo.db"; then
  gh release download "$tag" --pattern "$repo.db" --pattern "$repo.files"
  mv "$repo.db" "$repo.db.tar.gz"
  mv "$repo.files" "$repo.files.tar.gz"
fi

# 3. Add new packages
if (( ${#new_packages[@]} )); then
  repo-add "$repo.db.tar.gz" "${new_packages[@]}"
fi
[[ -f $repo.db.tar.gz ]] || { echo "Nothing to publish yet"; exit 0; }

# 4. Drop packages whose directory is no longer in git
mkdir db && bsdtar -xf "$repo.db.tar.gz" -C db
gone=()
for desc in db/*/desc; do
  base=$(sed -n '/^%BASE%$/{n;p}' "$desc")
  name=$(sed -n '/^%NAME%$/{n;p}' "$desc")
  [[ -f $checkout/$base/PKGBUILD ]] || gone+=("$name")
done
if (( ${#gone[@]} )); then
  repo-remove "$repo.db.tar.gz" "${gone[@]}"
fi

# 5. Upload packages first, then the database that points to them
if (( ${#new_packages[@]} )); then
  gh release upload "$tag" --clobber "${new_packages[@]}"
fi
rm -f "$repo.db" "$repo.files"  # symlinks created by repo-add
cp "$repo.db.tar.gz" "$repo.db"
cp "$repo.files.tar.gz" "$repo.files"
gh release upload "$tag" --clobber "$repo.db" "$repo.files"

# 6. Delete assets the database no longer references (old versions, removed packages)
rm -rf db && mkdir db && bsdtar -xf "$repo.db.tar.gz" -C db
keep=$(printf '%s\n' "$repo.db" "$repo.files"; sed -n '/^%FILENAME%$/{n;p}' /dev/null db/*/desc)
assets | while read -r asset; do
  if ! grep -qxF "$asset" <<<"$keep"; then
    echo "Deleting stale asset: $asset"
    gh release delete-asset "$tag" "$asset" --yes
  fi
done
