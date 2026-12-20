# Releasing Lyr & signed in-app updates

This guide covers the one-time setup, cutting a release, and how the Android updater trusts what it downloads.

## TL;DR release checklist

```bash
node tool/bump_version.mjs 1.1.0     # bumps pubspec.yaml version+build and creates docs/releases/1.1.0.md
# edit docs/releases/1.1.0.md
git add . && git commit -m "Release 1.1.0"
git tag v1.1.0
git push --follow-tags               # -> Release workflow builds, signs and publishes
```

Pushing a `v*` tag (or running **Actions → Release → Run workflow** from `main`) triggers `.github/workflows/release.yml`.

## Current configuration (flynn0707/Lyr)

The update channel is already configured in this repository:

- **Manifest URL baked into the APK:** `https://github.com/flynn0707/Lyr/releases/latest/download/update-manifest.json` — the default of `AppConfig.updateManifestUrl`; `--dart-define=UPDATE_MANIFEST_URL=...` overrides it.
- **GitHub secrets set:** `UPDATE_SIGNING_KEY`, `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`.
- **Update-signing key (Ed25519):** private key in `.secrets/update-signing-key.pem` (base64 copy `.secrets/update-signing-key.pem.base64.txt`); the matching public key `pEDWODcckW/pn/DeBVWOl+4gTfY57bBe9/Wq+TG5ep8=` is embedded in `lib/config/app_config.dart`.
- **Android release keystore:** `.secrets/lyr-release.jks`, alias `lyr`; base64 copy `.secrets/lyr-release.jks.base64.txt`; passwords in `.secrets/android-signing.txt`. `android/key.properties` points local builds at it (`storeFile=../../.secrets/lyr-release.jks`).
- **Workflows:** `ci.yml`, `release.yml` and `pages.yml` pin Flutter **3.41.9** so CI matches local builds.

All of `.secrets/` and `android/key.properties` are git-ignored. **Back them up somewhere safe** — losing the keystore or its passwords means existing installs can no longer update in place, and losing the update-signing key means you cannot sign manifests that existing installs accept.

## One-time setup

### 1. Push the repo to GitHub

```bash
git init && git add . && git commit -m "Initial commit"
git branch -M main
git remote add origin https://github.com/<you>/<repo>.git
git push -u origin main
```

The release workflow builds with:

```
--dart-define=UPDATE_MANIFEST_URL=https://github.com/<owner>/<repo>/releases/latest/download/update-manifest.json
```

so the update endpoint follows your repository automatically. You can also override it manually with `--dart-define=UPDATE_MANIFEST_URL=...`.

### 2. Update-signing keys (Ed25519)

A key pair was generated for this workspace with `node tool/update_keys.mjs`:

- `.secrets/update-signing-key.pem` — **private key, never commit** (`.secrets/` is git-ignored).
- `.secrets/update-signing-key.pem.base64.txt` — the same key base64-encoded, ready for the GitHub secret.
- Public key `pEDWODcckW/pn/DeBVWOl+4gTfY57bBe9/Wq+TG5ep8=` — already embedded in `lib/config/app_config.dart` (`AppConfig.updatePublicKey`).

Add the GitHub secret **`UPDATE_SIGNING_KEY`** with the contents of `.secrets/update-signing-key.pem.base64.txt`.

To generate a different key pair:

```bash
node tool/update_keys.mjs --force        # writes .secrets/... and prints the new public key
```

Then either paste the new public key into `AppConfig.updatePublicKey` (and commit), or add a repository **variable** `UPDATE_PUBLIC_KEY` (the release workflow passes it with `--dart-define=UPDATE_PUBLIC_KEY=...`). **If the public key in the app and the key that signs manifests don't match, every update will be rejected as "failed its security check".**

Back up the private key somewhere safe. If you lose it, you cannot sign updates that existing installs will accept.

### 3. Android APK signing keystore

Every APK update must be signed with the **same key** as the installed app; otherwise Android refuses to install it. For this repo the keystore has already been created at `.secrets/lyr-release.jks` (alias `lyr`, valid 10000 days) and the four signing secrets are set; the generic steps below are kept for reference or a fresh fork.

Create a keystore once:

```bash
keytool -genkeypair -v -keystore lyr-release.jks -keyalg RSA -keysize 2048 -validity 10000 -alias lyr
```

Base64-encode it for the secret.

PowerShell:

```powershell
[Convert]::ToBase64String([IO.File]::ReadAllBytes("C:\path\to\lyr-release.jks")) | Set-Content lyr-release.jks.base64.txt
```

bash/macOS:

```bash
base64 -w0 lyr-release.jks > lyr-release.jks.base64.txt
```

Add these **repository secrets** (Settings → Secrets and variables → Actions):

| Secret | Value |
| --- | --- |
| `ANDROID_KEYSTORE_BASE64` | entire contents of `lyr-release.jks.base64.txt` |
| `ANDROID_KEYSTORE_PASSWORD` | keystore password |
| `ANDROID_KEY_ALIAS` | `lyr` (or your alias) |
| `ANDROID_KEY_PASSWORD` | key password |
| `UPDATE_SIGNING_KEY` | base64 of the Ed25519 private key |

Optional repository **variable**:

| Variable | Value |
| --- | --- |
| `UPDATE_PUBLIC_KEY` | base64 raw Ed25519 public key, if you don't want to edit `app_config.dart` |

Keep `lyr-release.jks` and its passwords backed up. The workflow **fails** if any signing secret is missing and cleans up temporary signing material in an `always()` step.

### 4. Optional: web player on GitHub Pages

Enable **Settings → Pages → Source: GitHub Actions**. `.github/workflows/pages.yml` then deploys `build/web` to `https://<owner>.github.io/<repo>/` on every push to `main` and every tag. Remove the workflow if you don't want a public web build.

## Cutting a release

1. **Bump the version.**

   ```bash
   node tool/bump_version.mjs 1.1.0        # -> "version: 1.1.0+2" in pubspec.yaml
   ```

   The build number (`+2`) must always increase: it is the Android `versionCode` the updater compares. The script refuses to reuse or lower it and creates `docs/releases/1.1.0.md`.

2. **Write release notes** in `docs/releases/<version>.md`. These become the GitHub Release body **and** the "What's new" text in the in-app update dialog (embedded in the signed manifest).

3. **Commit and tag.**

   ```bash
   git add pubspec.yaml docs/releases/1.1.0.md
   git commit -m "Release 1.1.0"
   git tag v1.1.0
   git push --follow-tags
   ```

4. **Watch the Release workflow.** It will:
   - check that the tag matches `pubspec.yaml` and that the notes file exists;
   - run `flutter pub get`, `flutter analyze`, `flutter test`;
   - build signed APKs: `arm64-v8a`, `armeabi-v7a`, `x86_64` (each with `flutter build apk --release --target-platform …` so every APK keeps the same pubspec `versionCode`) and a `universal` fallback;
   - verify every APK with `apksigner`, check that its `versionCode` equals the pubspec build number, and confirm each per-ABI APK contains only its own Flutter engine;
   - build the web app and zip it;
   - run `tool/make_manifest.mjs`, which copies + renames the APKs into `dist/`, hashes them, writes **`update-manifest.json`**, signs its exact bytes into **`update-manifest.sig`**, and writes `SHA256SUMS.txt`;
   - create the GitHub Release `v1.1.0` with all assets (`gh release create`), or upload/replace them if the release already exists.

Running the workflow manually from `main` does the same using the version currently in `pubspec.yaml` — handy for re-publishing assets after a failed upload.

## What the app does

1. **When it checks.** On launch (after a short silent check) and whenever you tap **Check** in Settings → Updates. Automatic checks are rate-limited to once every 24 hours (`AppConfig.updateCheckInterval`). The web build reports "Updates are delivered automatically on the web."
2. **How it checks.** `GET <manifestUrl>` and `GET <signatureUrl>` with `Cache-Control: no-cache`. The manifest URL is the `latest` release asset, so no GitHub API call is made and rate limits don't apply. The signature URL replaces a trailing `.json` with `.sig` (`update-manifest.json` → `update-manifest.sig`); for backwards compatibility with 1.0.0/1.0.1 installs, releases also publish the same signature as `update-manifest.json.sig`.
3. **Verification.** `verifyManifestSignature` (Ed25519, `package:cryptography`) runs over the raw manifest bytes **before** the JSON is parsed. Invalid/missing/malformed signatures, wrong keys, or any edited byte → the update is ignored with an error.
4. **Decision.** If `versionCode > currentVersionCode`, the update is offered in a dialog showing the version, notes and an install button; "Skip this version" is remembered locally.
5. **Download.** `deviceAbis()` (from `Build.SUPPORTED_ABIS`) picks the matching asset: exact ABI first, then `universal`, otherwise an error. Progress is streamed to `.../updates/lyr-<version>-<abi>.apk.part`, then the SHA-256 of the file is compared to the signed manifest. A mismatch deletes the file and aborts.
6. **Install.** The path is sent over `MethodChannel('app.lyr/updater')` to `MainActivity.installApk(...)`:
   - if "Install unknown apps" isn't granted, Dart opens the system settings page for Lyr and asks you to tap Install again;
   - otherwise Kotlin opens a `PackageInstaller` session (`MODE_FULL_INSTALL`), streams the APK into it, and commits it with a `PendingIntent` targeting `ApkInstallReceiver`. The system sends `STATUS_PENDING_USER_ACTION` with the confirmation activity in `Intent.EXTRA_INTENT`; `ApkInstallReceiver` launches it with `FLAG_ACTIVITY_NEW_TASK` (Android does not open that screen on its own).
7. **Confirmation.** Android's installer confirmation screen (started by `ApkInstallReceiver`) appears and updates the app in place (same application id + same signing key). The user's data stays intact.

### Manifest format

`update-manifest.json` (the exact bytes that are signed):

```json
{
  "schema": 1,
  "versionName": "1.1.0",
  "versionCode": 2,
  "publishedAt": "2026-12-19T10:00:00.000Z",
  "releaseNotes": "# Lyr 1.1.0\n\n...",
  "releaseUrl": "https://github.com/owner/repo/releases/tag/v1.1.0",
  "assets": [
    {
      "abi": "arm64-v8a",
      "url": "https://github.com/owner/repo/releases/download/v1.1.0/lyr-1.1.0-arm64-v8a.apk",
      "size": 24117248,
      "sha256": "<64 hex chars>"
    }
  ]
}
```

`update-manifest.sig` is the base64 Ed25519 signature of those bytes plus a newline. Releases also include `update-manifest.json.sig` with identical contents for 1.0.0/1.0.1 builds that appended `.sig` to the full manifest URL.

## Security notes & key rotation

- **Two independent trust layers:** the Ed25519 manifest signature (proves the update metadata and APK hashes come from you) and Android's APK signature (proves the APK comes from the same developer as the installed app). Both must pass.
- **Rotating the manifest signing key** only requires shipping a new app build with the new public key configured; existing installs keep checking the manifest as long as the old key signs it. To switch safely: sign the release that introduces the new public key with the old key, then start using the new key from the following release.
- **Losing the Android keystore** means existing users cannot update in place; they would have to uninstall and reinstall. Never commit `*.jks` / `android/key.properties` (both are git-ignored).
- **Version codes** must strictly increase for the updater to offer an update. `tool/bump_version.mjs` enforces this. Never build release APKs with `flutter build apk --split-per-abi`: Flutter adds ABI offsets (armeabi-v7a `+1000`, arm64-v8a `+2000`, x86_64 `+4000`) to each split APK's `versionCode`, so an installed arm64 build reports e.g. `2001` while the next manifest says `2` and no update is ever offered. The release workflow builds each ABI with `--target-platform` and fails if any APK's `versionCode` differs from the pubspec build number.
- **Manual dry-run of the manifest step** (no publishing):

  ```bash
  # per-ABI builds (same versionCode) plus universal
  for entry in arm64-v8a:android-arm64 armeabi-v7a:android-arm x86_64:android-x64; do
    flutter build apk --release --target-platform "${entry##*:}"
    mv build/app/outputs/flutter-apk/app-release.apk "build/app/outputs/flutter-apk/app-${entry%%:*}-release.apk"
  done
  flutter build apk --release
  node tool/make_manifest.mjs --tag v1.0.0 --repo owner/repo --notes docs/releases/1.0.0.md --key .secrets/update-signing-key.pem --out dist
  cat dist/update-manifest.json
  dart run tool/verify_manifest.dart dist     # checks the signature with the key embedded in the app
  ```

## Workflows overview

| Workflow | Trigger | What it does |
| --- | --- | --- |
| `ci.yml` | push to `main`, PRs, manual | analyze, tests, smoke-tests the release tooling (generates a throwaway key + manifest), builds web + debug APK, uploads artifacts. |
| `release.yml` | tag `v*`, manual | signed release APKs, web zip, signed manifest + checksums, GitHub Release. |
| `pages.yml` | push to `main`/tags | optional GitHub Pages deployment of the web build. |
