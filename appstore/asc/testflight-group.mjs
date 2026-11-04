/* Internal TestFlight group for speedwidget with every ASC user (Franz) and access to all builds. Idempotent. */
import { must, api } from './ascClient.mjs';
const APP = '6830636998';
const NAME = 'Team (Internal)';
let [group] = (await must('GET', `/v1/apps/${APP}/betaGroups`)).filter((g) => g.attributes.name === NAME);
if (!group) {
  group = await must('POST', '/v1/betaGroups', { data: { type: 'betaGroups',
    attributes: { name: NAME, isInternalGroup: true, hasAccessToAllBuilds: true },
    relationships: { app: { data: { type: 'apps', id: APP } } } } });
}
console.log('group', group.id, group.attributes.name, 'internal', group.attributes.isInternalGroup);
const TESTER = 'f.enzenhofer@gmail.com'; // Franz's ASC account (ACCOUNT_HOLDER)
const r = await api('POST', '/v1/betaTesters', { data: { type: 'betaTesters',
  attributes: { email: TESTER, firstName: 'Franz', lastName: 'Enzenhofer' },
  relationships: { betaGroups: { data: [{ type: 'betaGroups', id: group.id }] } } } });
console.log('tester', TESTER, r.status, r.status >= 300 ? JSON.stringify(r.json.errors?.[0]?.detail) : 'added');
