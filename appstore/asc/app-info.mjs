/* Age rating (4+, nothing applies), content rights and primary category (Utilities) for speedwidget. Idempotent. */
import { must, api } from './ascClient.mjs';
const APP = '6830636998';
const BOOL = ['advertising', 'gambling', 'healthOrWellnessTopics', 'lootBox', 'messagingAndChat', 'parentalControls',
  'ageAssurance', 'socialMedia', 'unrestrictedWebAccess', 'userGeneratedContent'];
const LEVEL = ['alcoholTobaccoOrDrugUseOrReferences', 'contests', 'gamblingSimulated', 'gunsOrOtherWeapons',
  'horrorOrFearThemes', 'matureOrSuggestiveThemes', 'medicalOrTreatmentInformation', 'profanityOrCrudeHumor',
  'sexualContentGraphicAndNudity', 'sexualContentOrNudity', 'violenceCartoonOrFantasy',
  'violenceRealisticProlongedGraphicOrSadistic', 'violenceRealistic'];
const [info] = await must('GET', `/v1/apps/${APP}/appInfos`);
const decl = await must('GET', `/v1/appInfos/${info.id}/ageRatingDeclaration`);
const attributes = Object.fromEntries([...BOOL.map((k) => [k, false]), ...LEVEL.map((k) => [k, 'NONE'])]);
const r = await api('PATCH', `/v1/ageRatingDeclarations/${decl.id}`, { data: { type: 'ageRatingDeclarations', id: decl.id, attributes } });
console.log('age rating PATCH', r.status, r.status >= 300 ? JSON.stringify(r.json.errors) : 'ok');
const c = await api('PATCH', `/v1/apps/${APP}`, { data: { type: 'apps', id: APP, attributes: { contentRightsDeclaration: 'DOES_NOT_USE_THIRD_PARTY_CONTENT' } } });
console.log('content rights PATCH', c.status, c.status >= 300 ? JSON.stringify(c.json.errors) : 'ok');
const cat = await api('PATCH', `/v1/appInfos/${info.id}`, { data: { type: 'appInfos', id: info.id,
  relationships: { primaryCategory: { data: { type: 'appCategories', id: 'UTILITIES' } } } } });
console.log('primary category PATCH', cat.status, cat.status >= 300 ? JSON.stringify(cat.json.errors) : 'ok');
