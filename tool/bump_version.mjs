#!/usr/bin/env node
// Bumps the version in pubspec.yaml and prepares a release-notes template.
//
//   node tool/bump_version.mjs 1.1.0            -> 1.1.0+<previous build + 1>
//   node tool/bump_version.mjs 1.1.0 --build 12

import { existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const args = process.argv.slice(2);
const nextVersion = (args[0] || '').replace(/^v/, '');

if (!/^[0-9]+\.[0-9]+\.[0-9]+$/.test(nextVersion)) {
  console.error('Usage: node tool/bump_version.mjs <major.minor.patch> [--build N]');
  process.exit(1);
}

const pubspecPath = resolve(root, 'pubspec.yaml');
const pubspec = readFileSync(pubspecPath, 'utf8');
const match = pubspec.match(/^version:\s*([0-9]+\.[0-9]+\.[0-9]+)\+([0-9]+)\s*$/m);
if (!match) {
  console.error('pubspec.yaml has no "version: x.y.z+n" line');
  process.exit(1);
}
const previousName = match[1];
const previousBuild = Number(match[2]);
const buildIndex = args.indexOf('--build');
const nextBuild =
  buildIndex !== -1 && args[buildIndex + 1] ? Number(args[buildIndex + 1]) : previousBuild + 1;

if (!Number.isInteger(nextBuild) || nextBuild <= previousBuild) {
  console.error(`Build number must be an integer greater than ${previousBuild}`);
  process.exit(1);
}

const updated = pubspec.replace(
  /^version:\s*[0-9]+\.[0-9]+\.[0-9]+\+[0-9]+\s*$/m,
  `version: ${nextVersion}+${nextBuild}`,
);
writeFileSync(pubspecPath, updated);

const notesDir = resolve(root, 'docs/releases');
const notesPath = resolve(notesDir, `${nextVersion}.md`);
if (!existsSync(notesPath)) {
  mkdirSync(notesDir, { recursive: true });
  writeFileSync(
    notesPath,
    `# Lyr ${nextVersion}\n\n## What's new\n\n- \n\n## Fixes\n\n- \n`,
  );
}

console.log(`Version ${previousName}+${previousBuild} -> ${nextVersion}+${nextBuild}`);
console.log(`Release notes: docs/releases/${nextVersion}.md (edit before tagging)`);
console.log('Next: commit, push, then `git tag v' + nextVersion + ' && git push origin v' + nextVersion + '`.');
