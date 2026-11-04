/* One-time App Store Connect setup for speedwidget: register the bundle ID and create the
   Mac App Store provisioning profile bound to the 3rd Party Mac Developer Application cert.
   Idempotent: reuses what already exists. Writes appstore/embedded.provisionprofile. */
import { writeFileSync } from 'node:fs';
import { must } from './ascClient.mjs';

const BUNDLE = 'com.franzai.speedwidget';
const CERT_ID = 'ZS3ALBUF6L'; // MAC_APP_DISTRIBUTION, serial 0170442F...CC4 = local 3rd Party Mac Developer Application
const PROFILE_NAME = 'speedwidget Mac App Store';

let [bundle] = await must('GET', `/v1/bundleIds?filter[identifier]=${BUNDLE}`);
if (!bundle) {
  bundle = await must('POST', '/v1/bundleIds', {
    data: { type: 'bundleIds', attributes: { identifier: BUNDLE, name: 'speedwidget', platform: 'MAC_OS' } }
  });
}
console.log('bundleId', bundle.id, bundle.attributes.identifier, bundle.attributes.platform);

const existing = await must('GET', `/v1/profiles?filter[name]=${encodeURIComponent(PROFILE_NAME)}`);
let profile = existing.find((p) => p.attributes.profileState === 'ACTIVE');
if (!profile) {
  profile = await must('POST', '/v1/profiles', {
    data: {
      type: 'profiles',
      attributes: { name: PROFILE_NAME, profileType: 'MAC_APP_STORE' },
      relationships: {
        bundleId: { data: { type: 'bundleIds', id: bundle.id } },
        certificates: { data: [{ type: 'certificates', id: CERT_ID }] }
      }
    }
  });
}
const out = new URL('../embedded.provisionprofile', import.meta.url);
writeFileSync(out, Buffer.from(profile.attributes.profileContent, 'base64'));
console.log('profile', profile.id, profile.attributes.name, profile.attributes.profileState, 'expires', profile.attributes.expirationDate, '->', out.pathname);
