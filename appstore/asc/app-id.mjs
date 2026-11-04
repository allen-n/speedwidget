import { must } from './ascClient.mjs';
const [app] = await must('GET', '/v1/apps?filter[bundleId]=com.franzai.speedwidget');
if (!app) throw new Error('no ASC app for com.franzai.speedwidget');
console.log(app.id, app.attributes.name, app.attributes.sku, app.attributes.primaryLocale);
