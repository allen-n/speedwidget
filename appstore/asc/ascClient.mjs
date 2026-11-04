/* App Store Connect API client for the speedwidget release tools (copied from bitbop scripts/aso): ES256 JWT auth (key handling as in
   scripts/asc-distribute.mjs), a JSON fetch helper and the reserve -> PUT -> commit upload that
   screenshots and app previews share. */
import { readFileSync, existsSync } from 'node:fs';
import { createSign, createHash } from 'node:crypto';
import { homedir } from 'node:os';
import { join, basename } from 'node:path';

export const APP_ID = process.env.ASC_APP_ID || '';
const KID = 'FJW7WA846Q';
const ISS = '69a6de8b-d55a-47e3-e053-5b8c7c11a4d1';

export const keyPath = [
  join(homedir(), '.appstoreconnect/private_keys', `AuthKey_${KID}.p8`),
  join(homedir(), '.claude/keys', `AuthKey_${KID}.p8`)
].find(existsSync);
if (!keyPath) throw new Error(`ASC API key AuthKey_${KID}.p8 not found`);
const key = readFileSync(keyPath, 'utf8');

const b64u = (o) => Buffer.from(typeof o === 'string' ? o : JSON.stringify(o)).toString('base64url');
function jwt() {
  const now = Math.floor(Date.now() / 1000);
  const h = b64u({ alg: 'ES256', kid: KID, typ: 'JWT' });
  const p = b64u({ iss: ISS, iat: now, exp: now + 600, aud: 'appstoreconnect-v1' });
  const s = createSign('SHA256').update(`${h}.${p}`).sign({ key, dsaEncoding: 'ieee-p1363' }).toString('base64url');
  return `${h}.${p}.${s}`;
}

export async function api(method, path, body) {
  const r = await fetch(`https://api.appstoreconnect.apple.com${path}`, {
    method,
    headers: { Authorization: `Bearer ${jwt()}`, 'Content-Type': 'application/json' },
    body: body ? JSON.stringify(body) : undefined
  });
  const text = await r.text();
  let json;
  try { json = text ? JSON.parse(text) : {}; } catch { json = { raw: text }; }
  return { status: r.status, json };
}

export const ok = (s) => s >= 200 && s < 300;
export const errStr = (r) => JSON.stringify(r.json?.errors || r.json);
export const sleep = (ms) => new Promise((res) => setTimeout(res, ms));

/** Fail loud unless the response is 2xx; returns its JSON data. */
export async function must(method, path, body) {
  const r = await api(method, path, body);
  if (!ok(r.status)) throw new Error(`${method} ${path} -> ${r.status} ${errStr(r)}`);
  return r.json.data;
}

/** Reserve an asset of `type` (appScreenshots / appPreviews) in `setRel`, PUT its bytes, commit it. */
export async function uploadAsset(type, setRel, filePath, commitAttrs = {}) {
  const bytes = readFileSync(filePath);
  const fileName = basename(filePath);
  const reserved = await must('POST', `/v1/${type}`, {
    data: { type, attributes: { fileName, fileSize: bytes.length }, relationships: setRel }
  });
  for (const op of reserved.attributes.uploadOperations || []) {
    const headers = Object.fromEntries((op.requestHeaders || []).map((h) => [h.name, h.value]));
    const put = await fetch(op.url, { method: op.method || 'PUT', headers, body: bytes.subarray(op.offset, op.offset + op.length) });
    if (!put.ok) throw new Error(`PUT ${fileName} chunk -> HTTP ${put.status}`);
  }
  const md5 = createHash('md5').update(bytes).digest('hex');
  await must('PATCH', `/v1/${type}/${reserved.id}`, {
    data: { type, id: reserved.id, attributes: { uploaded: true, sourceFileChecksum: md5, ...commitAttrs } }
  });
  return reserved.id;
}
