import { must } from './ascClient.mjs';
const builds = await must('GET', '/v1/builds?filter[app]=6830636998&sort=-uploadedDate&limit=5');
for (const b of builds) console.log(b.id, 'build', b.attributes.version, b.attributes.processingState, b.attributes.uploadedDate);
