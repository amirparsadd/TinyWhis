# Contributing to TinyWhis

Follow the build instructions in README.md. Run `bash tests/run.sh` after preparation and run Ruff using the version in the CI workflow. Add a synthetic regression in tests/ for a behavior change. For desktop changes, include the OS, locale, editor and steps you tried. Use invented speech and dictionary entries. Keep real recordings, personal transcripts, credentials and signing files out of issues and patches.

## Cutting a preview

Update the desktop and Android Cargo manifests and lockfiles, both versions in macos/Info.plist and RELEASE.md. Check clean builds and run the native desktop smoke tests. Push an annotated vX.Y.Z tag matching the package version on the reviewed commit. CI checks the version, runs engine tests and macOS integration tests, verifies the Mac signature, tests the mounted DMG and installed EXE and DEB, verifies the signed APK and publishes a GitHub prerelease with SHA256SUMS. Check the downloaded files against the hashes. After publication, update both Pages downloads in `docs/` to the new tag and `TinyWhis-macOS.dmg`, along with the README download instructions.
