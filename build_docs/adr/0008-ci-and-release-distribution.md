# ADR-0008: Continuous Integration and Release Distribution

## Status

Accepted

## Context

The project had no CI, no release process and no packaged builds. Formatting, analysis and tests were only run by hand, so nothing stopped a broken change from merging. Users had to install the Dart SDK and build from source. The generated API docs (`docs/api/`, 161 files) were committed so that GitHub Pages could serve them from the branch, and they had already gone stale once.

## Decision

1. **CI on every pull request and every push to `main`** (`.github/workflows/ci.yml`): `dart format` check, `dart analyze --fatal-infos`, a `dart doc --dry-run` docs build, and `dart test` on Linux, macOS and Windows.
2. **Releases come from version tags.** Pushing a tag `vX.Y.Z` runs `.github/workflows/release.yml`, which:
   - checks that the tag, `pubspec.yaml`, `lib/src/version.dart` and a `## [X.Y.Z]` section in `CHANGELOG.md` all agree (`tool/release/check_version.sh`);
   - compiles a native executable for **linux-x64, linux-arm64, macos-arm64 and windows-x64**, smoke-tests each one, and packages it with `LICENSE` and `README.md` (`.tar.gz`, or `.zip` on Windows);
   - publishes a GitHub Release with those archives, a `SHA256SUMS` file, and the CHANGELOG section as release notes.

   Pull requests that change the release setup run the same build and smoke test without publishing.
3. **Distribution channels:** GitHub Release binaries for people without the Dart SDK, and `dart pub global activate --source git` for people with it. The package is **not published to pub.dev** for now, because publishing there is permanent and public.
4. **API docs are built by CI, not committed.** `.github/workflows/docs.yml` runs `dart doc` on every push to `main` and deploys it, together with `docs/index.html`, to GitHub Pages. `docs/api/` is in `.gitignore`.

## Alternatives Considered

- **Publishing to pub.dev.** It is the standard Dart channel, but it cannot be undone. This can be revisited once the API is stable (1.0).
- **macOS x64 (Intel) binaries.** Left out because GitHub's Intel macOS runners are being retired. Intel Mac users can install with `dart pub global activate`.
- **Keeping `docs/api/` committed with a staleness check in CI.** Simpler settings, but it keeps hundreds of generated files and their churn in the repository.
- **Building releases by hand.** Error-prone, and it cannot guarantee that the version in the binary matches the tag.

## Consequences

- A change cannot reach `main` without passing format, analysis and tests on three operating systems, provided branch protection requires the CI checks. Enabling that is a repository setting.
- Releasing means: bump `pubspec.yaml` and `lib/src/version.dart`, move the `Unreleased` CHANGELOG entries under the new version, merge, then tag. A mismatch fails the release before anything is published. See the handbook's [Releasing](../handbook/releasing.md) page.
- **GitHub Pages must be switched to "GitHub Actions" as its source** (Settings > Pages). Until it is, the docs workflow's deploy step fails, and the branch-served site has no `api/` folder.
- Windows CI runs the full test suite. Tests that depend on Unix shells (`test/process/broken_pipe_test.dart`) are marked to run only on Linux and macOS.
