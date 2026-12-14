// AES-256-GCM authenticated encryption/decryption for release IPAs using Node built-in crypto.
// Usage:
//   GYMF1RE_IPA_PASSPHRASE=... node tools/ipa_crypt.mjs encrypt <input.ipa> <output.ipa.enc>
//   GYMF1RE_IPA_PASSPHRASE=... node tools/ipa_crypt.mjs decrypt <input.ipa.enc> <output.ipa>
import crypto from "node:crypto";
import fs from "node:fs";

const MAGIC = Buffer.from("GF1E", "ascii");
const SALT_LEN = 16;
const IV_LEN = 12;
const TAG_LEN = 16;
const PBKDF2_ITERS = 200000;

const [mode, inputPath, outputPath] = process.argv.slice(2);
const passphrase = (process.env.GYMF1RE_IPA_PASSPHRASE || "").trim();

if (!["encrypt", "decrypt"].includes(mode) || !inputPath || !outputPath) {
  console.error("Usage: node tools/ipa_crypt.mjs <encrypt|decrypt> <input> <output>");
  process.exit(2);
}
if (passphrase.length < 16) {
  console.error("ERROR: GYMF1RE_IPA_PASSPHRASE must be at least 16 characters.");
  process.exit(2);
}

const data = fs.readFileSync(inputPath);

if (mode === "encrypt") {
  const salt = crypto.randomBytes(SALT_LEN);
  const iv = crypto.randomBytes(IV_LEN);
  const key = crypto.pbkdf2Sync(passphrase, salt, PBKDF2_ITERS, 32, "sha256");
  const cipher = crypto.createCipheriv("aes-256-gcm", key, iv);
  const encrypted = Buffer.concat([cipher.update(data), cipher.final()]);
  const tag = cipher.getAuthTag();
  const out = Buffer.concat([MAGIC, salt, iv, tag, encrypted]);
  fs.writeFileSync(outputPath, out);
  console.log(`Encrypted ${inputPath} (${data.length} bytes) -> ${outputPath} (${out.length} bytes)`);
} else {
  const headerLen = MAGIC.length + SALT_LEN + IV_LEN + TAG_LEN;
  if (data.length < headerLen || !data.subarray(0, MAGIC.length).equals(MAGIC)) {
    console.error("ERROR: Invalid encrypted IPA header.");
    process.exit(1);
  }
  let offset = MAGIC.length;
  const salt = data.subarray(offset, offset + SALT_LEN);
  offset += SALT_LEN;
  const iv = data.subarray(offset, offset + IV_LEN);
  offset += IV_LEN;
  const tag = data.subarray(offset, offset + TAG_LEN);
  offset += TAG_LEN;
  const ciphertext = data.subarray(offset);
  const key = crypto.pbkdf2Sync(passphrase, salt, PBKDF2_ITERS, 32, "sha256");
  const decipher = crypto.createDecipheriv("aes-256-gcm", key, iv);
  decipher.setAuthTag(tag);
  const decrypted = Buffer.concat([decipher.update(ciphertext), decipher.final()]);
  fs.writeFileSync(outputPath, decrypted);
  console.log(`Decrypted ${inputPath} (${data.length} bytes) -> ${outputPath} (${decrypted.length} bytes)`);
}
