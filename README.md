# pkgbuilds

My own PKGBUILDs, built by GitHub Actions and published as the `[czak]` pacman repository.

## Using the repository

Add to `/etc/pacman.conf`:

```ini
[czak]
SigLevel = Optional TrustAll
Server = https://github.com/czak/pkgbuilds/releases/download/latest
```

Packages are not signed; they are trusted because they come from this repository over HTTPS.

## How it works

- Every top-level directory with a `PKGBUILD` is a package.
- On push to `master`, `.github/workflows/build.yml` builds the packages whose directories changed,
  each in a clean `archlinux:base-devel` container.
- `.github/scripts/publish.sh` adds them to `czak.db` and uploads everything as assets of the
  `latest` release. Old versions, and packages whose directory was deleted, are removed.
- To rebuild by hand: Actions → Build packages → Run workflow (empty input = all packages),
  or `gh workflow run build.yml -f packages=yaru`.

Version strings must not contain an epoch (`1:`), because GitHub renames `:` in asset names.
