# Releasing

This page explains how continuous integration works and how to publish a release. The decisions behind it are in [ADR-0008](../adr/0008-ci-and-release-distribution.md).

## Continuous Integration

`.github/workflows/ci.yml` runs on every pull request and every push to `main`:

| Job | What it runs |
| :--- | :--- |
| Format, analyze, docs | `dart format --set-exit-if-changed .`, `dart analyze --fatal-infos`, `dart doc --dry-run` (Linux) |
| Test | `dart test` on Linux, macOS and Windows |

To run the same checks locally:

```bash
dart format --output=none --set-exit-if-changed .
dart analyze --fatal-infos
dart doc --dry-run
dart test
```

## Publishing a Release

1. **Pick the version** (semantic versioning, `X.Y.Z`).
2. **Bump it in two places:** `version:` in `pubspec.yaml`, and `packageVersion` in `lib/src/version.dart`. `test/version_test.dart` fails if they differ.
3. **Update `CHANGELOG.md`:** rename `## [Unreleased]` to `## [X.Y.Z] - YYYY-MM-DD` and add a fresh, empty `## [Unreleased]` above it. That section becomes the release notes.
4. **Check locally:** `tool/release/check_version.sh vX.Y.Z` must print `ok`.
5. **Merge** those changes to `main` through a pull request.
6. **Tag and push** from an up-to-date `main`:

   ```bash
   git tag vX.Y.Z
   git push origin vX.Y.Z
   ```

`.github/workflows/release.yml` then verifies the version, builds and smoke-tests binaries for linux-x64, linux-arm64, macos-arm64 and windows-x64, and publishes a GitHub Release with the archives, `SHA256SUMS` and the CHANGELOG section as notes. If the version check fails, nothing is published: fix the files, delete the tag (`git push --delete origin vX.Y.Z`), and tag again.

## API Docs Site

`.github/workflows/docs.yml` runs `dart doc` on every push to `main` and deploys `docs/index.html` plus the generated `api/` folder to GitHub Pages. Generated docs are not committed (`docs/api/` is in `.gitignore`). To preview locally, run `dart doc --output docs/api` and open `docs/api/index.html`.

This requires the repository's Pages source to be **GitHub Actions** (Settings > Pages > Build and deployment > Source).
