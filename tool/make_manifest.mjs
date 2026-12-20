#!/usr/bin/env node
// Collects release APKs into dist/, writes SHA256SUMS.txt and produces a
// signed update manifest (update-manifest.json + update-manifest.sig).
//
//   node tool/make_manifest.mjs --tag v1.2.0 --repo owner/name [--notes docs/releases/1.2.0.md]
//
// The signing key is read from the UPDATE_SIGNING_KEY environment variable
// (base64 of a PKCS#8 PEM file) or from --key <pem file>.

import { createHash, createPrivateKey, sign } from 'node:crypto';
import {
  copyFileSync,
  existsSync,
  mkdirSync,
  readFileSync,
  readdirSync,
  writeFileSync,
} from 'node:fs';
import { basename, dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const args = process.argv.slice(2);

function arg(name, fallback = '') {
  const index = args.indexOf(`--${name}`);
  return index !== -1 && args[index + 1] ? args[index + 1] : fallback;
}

function fail(message) {
  console.error(`make_manifest: ${message}`);
  process.exit(1);
}

const slug = arg('slug', 'lyr');
const apkDir = resolve(root, arg('apk-dir', 'build/app/outputs/flutter-apk'));
const outDir = resolve(root, arg('out', 'dist'));
const pubspecPath = resolve(root, 'pubspec.yaml');
const tag = arg('tag', process.env.GITHUB_REF_NAME || '');
const repo = arg('repo', process.env.GITHUB_REPOSITORY || '');

if (!tag) fail('missing --tag (for example v1.0.0)');
if (!repo) fail('missing --repo (owner/name)');

// ---- Version comes from pubspec.yaml so the tag and the build can be checked.
const pubspec = readFileSync(pubspecPath, 'utf8');
const versionMatch = pubspec.match(/^version:\s*([0-9]+\.[0-9]+\.[0-9]+)\+([0-9]+)\s*$/m);
if (!versionMatch) fail('pubspec.yaml has no "version: x.y.z+n" line');
const versionName = versionMatch[1];
const versionCode = Number(versionMatch[2]);
if (tag.replace(/^v/, '') !== versionName) {
  fail(`tag ${tag} does not match pubspec version ${versionName}`);
}

// ---- Release notes (markdown).
const notesPath = resolve(root, arg('notes', `docs/releases/${versionName}.md`));
const releaseNotes = existsSync(notesPath) ? readFileSync(notesPath, 'utf8').trim() : '';

// ---- Signing key.
let privateKey;
if (process.env.UPDATE_SIGNING_KEY) {
  const env = process.env.UPDATE_SIGNING_KEY.trim();
  const pem = env.includes('BEGIN PRIVATE KEY')
    ? env
    : Buffer.from(env, 'base64').toString('utf8');
  privateKey = createPrivateKey(pem);
} else {
  const keyPath = arg('key', '');
  if (!keyPath) fail('no signing key: set UPDATE_SIGNING_KEY or pass --key');
  const raw = readFileSync(resolve(root, keyPath), 'utf8');
  privateKey = createPrivateKey(
    raw.includes('BEGIN PRIVATE KEY') ? raw : Buffer.from(raw.trim(), 'base64').toString('utf8'),
  );
}

// ---- Locate APKs built per ABI with --target-platform (e.g.
// app-arm64-v8a-release.apk) plus the universal app-release.apk. Do NOT build
// with `--split-per-abi`: Flutter adds ABI offsets (1000/2000/4000) to those
// APKs' versionCodes, which breaks the updater's versionCode comparison.
const abiBySuffix = {
  'arm64-v8a': 'arm64-v8a',
  'armeabi-v7a': 'armeabi-v7a',
  'x86_64': 'x86_64',
  '': 'universal',
};
const abiOrder = ['arm64-v8a', 'armeabi-v7a', 'x86_64', 'universal'];
const apkFiles = existsSync(apkDir)
  ? readdirSync(apkDir).filter((name) => name.endsWith('-release.apk') || name === 'app-release.apk')
  : [];
if (apkFiles.length === 0) fail(`no release APKs found in ${apkDir}`);

mkdirSync(outDir, { recursive: true });
const assets = [];
const checksumLines = [];

for (const file of apkFiles) {
  const match = file.match(/^app(?:-(arm64-v8a|armeabi-v7a|x86_64))?-release\.apk$/);
  if (!match) continue;
  const abi = abiBySuffix[match[1] || ''];
  const destName = `${slug}-${versionName}-${abi}.apk`;
  const source = join(apkDir, file);
  const dest = join(outDir, destName);
  copyFileSync(source, dest);
  const bytes = readFileSync(dest);
  const sha256 = createHash('sha256').update(bytes).digest('hex');
  assets.push({
    abi,
    fileName: destName,
    url: `https://github.com/${repo}/releases/download/${tag}/${destName}`,
    size: bytes.length,
    sha256,
  });
  checksumLines.push(`${sha256}  ${destName}`);
}

assets.sort((a, b) => abiOrder.indexOf(a.abi) - abiOrder.indexOf(b.abi));
if (assets.length === 0) fail('no APK matched the expected release file names');

// ---- Manifest. The exact bytes written here are the bytes that get signed.
const manifest = {
  schema: 1,
  versionName,
  versionCode,
  publishedAt: new Date().toISOString(),
  releaseNotes,
  releaseUrl: `https://github.com/${repo}/releases/tag/${tag}`,
  assets: assets.map((asset) => ({
    abi: asset.abi,
    url: asset.url,
    size: asset.size,
    sha256: asset.sha256,
  })),
};
const manifestBytes = Buffer.from(`${JSON.stringify(manifest, null, 2)}\n`, 'utf8');
const manifestPath = join(outDir, 'update-manifest.json');
const signaturePath = join(outDir, 'update-manifest.sig');
writeFileSync(manifestPath, manifestBytes);
const signature = sign(null, manifestBytes, privateKey).toString('base64');
const signatureText = `${signature}\n`;
writeFileSync(signaturePath, signatureText);
// Compatibility alias: builds up to 1.0.1 requested `<manifestUrl>.sig`
// (update-manifest.json.sig). Keep publishing the same signature under that
// name so those installs can still verify and receive updates.
writeFileSync(join(outDir, 'update-manifest.json.sig'), signatureText);

checksumLines.push(
  `${createHash('sha256').update(manifestBytes).digest('hex')}  update-manifest.json`,
  `${createHash('sha256').update(signatureText).digest('hex')}  update-manifest.sig`,
  `${createHash('sha256').update(signatureText).digest('hex')}  update-manifest.json.sig`,
);
writeFileSync(join(outDir, 'SHA256SUMS.txt'), `${checksumLines.join('\n')}\n`);

console.log(`Manifest for ${slug} ${versionName} (${versionCode}) written to ${manifestPath}`);
for (const asset of assets) {
  console.log(`  ${asset.abi.padEnd(12)} ${basename(asset.fileName)} ${asset.size} bytes ${asset.sha256.slice(0, 12)}...`);
}
