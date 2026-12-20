#!/usr/bin/env node
// Generates the Ed25519 key pair used to sign app update manifests.
//
//   node tool/update_keys.mjs [--out .secrets/update-signing-key.pem] [--force]
//
// The private key is written locally (never commit it) and its base64 form
// must be stored as the GitHub Actions secret UPDATE_SIGNING_KEY.
// The public key is embedded in the app (lib/config/app_config.dart).

import { generateKeyPairSync } from 'node:crypto';
import { existsSync, mkdirSync, writeFileSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const args = process.argv.slice(2);
const outIndex = args.indexOf('--out');
const outPath = resolve(
  root,
  outIndex !== -1 && args[outIndex + 1] ? args[outIndex + 1] : '.secrets/update-signing-key.pem',
);

if (existsSync(outPath) && !args.includes('--force')) {
  console.error(`Refusing to overwrite ${outPath}. Pass --force to replace the existing key.`);
  process.exit(1);
}

const { publicKey, privateKey } = generateKeyPairSync('ed25519');
const privatePem = privateKey.export({ type: 'pkcs8', format: 'pem' });
const spki = publicKey.export({ type: 'spki', format: 'der' });
// The raw Ed25519 public key is the trailing 32 bytes of the SPKI structure.
const rawPublic = spki.subarray(spki.length - 32);
const privateBase64 = Buffer.from(privatePem, 'utf8').toString('base64');

mkdirSync(dirname(outPath), { recursive: true });
writeFileSync(outPath, privatePem, { mode: 0o600 });
writeFileSync(`${outPath}.base64.txt`, `${privateBase64}\n`, { mode: 0o600 });

console.log(`Private key written to: ${outPath}`);
console.log(`Base64 copy written to: ${outPath}.base64.txt`);
console.log('Add the base64 copy as the GitHub secret UPDATE_SIGNING_KEY. Never commit either file.\n');
console.log('Public key for lib/config/app_config.dart (UPDATE_PUBLIC_KEY):');
console.log(rawPublic.toString('base64'));
