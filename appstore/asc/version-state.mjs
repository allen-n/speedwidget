/* Print the macOS App Store version, its localization, review detail and build for speedwidget. */
import { must, api } from './ascClient.mjs';
const [v] = await must('GET', '/v1/apps/6830636998/appStoreVersions?filter[platform]=MAC_OS&limit=1');
console.log('version', v.id, v.attributes.versionString, v.attributes.appStoreState, 'releaseType', v.attributes.releaseType);
const locs = await must('GET', `/v1/appStoreVersions/${v.id}/appStoreVersionLocalizations`);
for (const l of locs) console.log('loc', l.attributes.locale, 'desc', (l.attributes.description || '').length, 'kw', l.attributes.keywords, 'promo', (l.attributes.promotionalText || '').length);
const rd = await api('GET', `/v1/appStoreVersions/${v.id}/appStoreReviewDetail`);
console.log('reviewDetail', rd.status, rd.json.data ? JSON.stringify({ ...rd.json.data.attributes, notes: (rd.json.data.attributes.notes || '').length }) : 'none');
const b = await api('GET', `/v1/appStoreVersions/${v.id}/build`);
console.log('build', b.json.data ? `${b.json.data.attributes.version} ${b.json.data.attributes.processingState}` : 'none attached');
