# Re:Play releases (in-app updates)

Re:Play is built on Mochy Music by realidkroo (https://github.com/realidkroo/mochy-music, GPL-3.0).
Its in-app updater reads Re:Play's own builds, not Mochy's.

## Where updates come from

- The app reads `https://api.github.com/repositories/1492954898/releases` (the repo's fixed id, so renames don't matter). The constants are
  `ReleasesOwner` and `ReleasesRepo` in `app/src/main/kotlin/com/mochyy/mochymusic/core/updater/GithubUpdates.kt`.
- That repo is public and holds releases only, no code. The app can read it with no token, and
  GitHub hosts the downloads for free.
- `ApkVerifier` only downloads from that repo's releases and GitHub's download hosts. It installs an
  APK only when its package name and signing certificate match the installed app.

## Shipping a release

1. Raise `versionCode` by one and the `build#` number in `versionName` by one in `app/build.gradle.kts`.
   Keep the first part, the Mochy version it's built on. Example: `10.2.0 build#1321` becomes `10.2.0 build#1322`.
2. Build `:app:assembleArm64FossProfileable`. Friends have the `.profileable` app, so the update must be
   that variant.
3. Sign it with the same key as every build so far. That key is the debug keystore with
   SHA-256 `2E:A9:76:68:...:9F:F6`. Anything else fails the updater's signature check, and Android
   refuses to install it over the old app.
4. Make a release on `LowkSyno/replay-releases`:
   - tag `v<versionName with spaces as dashes>`
   - title `Re:Play 10.2.0 build#1322`
   - attach the APK, named with `arm64` in it, like `RePlay-10.2.0-1322-arm64.apk`
   - say in the text that it's built on Mochy Music
   - a "pre-release" only reaches people on the nightly channel

The signing key is not in this repo, on purpose. The owner keeps a backup. If it's lost, friends have
to uninstall and reinstall, and they lose their library.
