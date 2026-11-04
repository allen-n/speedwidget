import { api } from './ascClient.mjs';
for (const path of ['/v1/builds?filter[app]=6830636998&limit=5', '/v1/preReleaseVersions?filter[app]=6830636998', '/v1/buildUploads?filter[app]=6830636998']) {
  const r = await api('GET', path);
  console.log(path, r.status, JSON.stringify((r.json.data || r.json.errors || []).map?.((d) => d.attributes ?? d) ?? r.json).slice(0, 600));
}
