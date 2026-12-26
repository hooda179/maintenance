// Cloudflare Worker: رفع وعرض صور الصيانة من R2
// المطلوب: R2 binding باسم PHOTOS و Secret باسم UPLOAD_TOKEN
export default {
  async fetch(req, env) {
    const url = new URL(req.url);
    if (req.method === 'PUT' && url.pathname === '/upload') {
      if (!env.UPLOAD_TOKEN || req.headers.get('Authorization') !== `Bearer ${env.UPLOAD_TOKEN}`)
        return new Response('unauthorized', { status: 401 });
      const type = req.headers.get('Content-Type');
      if (!['image/jpeg', 'image/png'].includes(type)) return new Response('bad type', { status: 415 });
      if (Number(req.headers.get('Content-Length')) > 10_000_000) return new Response('too large', { status: 413 });
      const key = `${crypto.randomUUID()}.${type === 'image/png' ? 'png' : 'jpg'}`;
      await env.PHOTOS.put(key, req.body, { httpMetadata: { contentType: type } });
      return new Response(`${url.origin}/${key}`);
    }
    if (req.method === 'GET') {
      const file = await env.PHOTOS.get(url.pathname.slice(1));
      if (file) return new Response(file.body, { headers: { 'Content-Type': file.httpMetadata.contentType } });
    }
    return new Response('not found', { status: 404 });
  },
};
