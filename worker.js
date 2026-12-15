// SkySpotter-Weiterleitung für Cloudflare Workers (kostenlos).
// Holt die Flugdaten serverseitig, damit der Browser sie ohne CORS-Sperre bekommt.
// Erlaubt nur die Pfade, die die App braucht – kein offener Proxy.
const ALLOWED = /^\/v2\/(mil|ladd|pia|type\/[A-Za-z0-9]{2,5}|point\/-?\d{1,2}(\.\d+)?\/-?\d{1,3}(\.\d+)?\/\d{1,3})$/;

function sources(path) {
  const list = ['https://api.adsb.lol' + path];
  const m = path.match(/^\/v2\/point\/([^/]+)\/([^/]+)\/(\d+)$/);
  if (m) list.push(`https://opendata.adsb.fi/api/v2/lat/${m[1]}/lon/${m[2]}/dist/${m[3]}`);
  else if (!path.startsWith('/v2/type/')) list.push('https://opendata.adsb.fi/api' + path);
  return list;
}

const cors = { 'Access-Control-Allow-Origin': '*', 'Content-Type': 'application/json' };

export default {
  async fetch(request) {
    const path = new URL(request.url).searchParams.get('path') || '';
    if (!ALLOWED.test(path)) return new Response('{"error":"Pfad nicht erlaubt"}', { status: 400, headers: cors });
    const errors = [];
    for (const url of sources(path)) {
      try {
        const r = await fetch(url, { headers: { 'User-Agent': 'SkySpotter/1.0' }, cf: { cacheTtl: 10 } });
        const txt = await r.text();
        const j = JSON.parse(txt);
        if (r.ok && Array.isArray(j.ac || j.aircraft)) return new Response(txt, { headers: cors });
        errors.push(new URL(url).host + ': ' + r.status);
      } catch (e) { errors.push(new URL(url).host + ': ' + e.message); }
    }
    return new Response(JSON.stringify({ error: errors.join(' | ') }), { status: 502, headers: cors });
  },
};
