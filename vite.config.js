import { defineConfig, loadEnv } from 'vite';
import react from '@vitejs/plugin-react';

// In `npm run dev`, serve the Vercel functions in /api too, so "Add User" works
// locally without the Vercel CLI. On Vercel they run as serverless functions.
function localApi(env) {
  return {
    name: 'local-vercel-api',
    configureServer(server) {
      server.middlewares.use(async (req, res, next) => {
        if (!req.url.startsWith('/api/')) return next();
        let route = req.url.split('?')[0].replace(/\/$/, '');
        // The same rewrite as in vercel.json: /api/v1/items and so on
        const v1 = /^\/api\/v1\/([a-z]+)$/.exec(route);
        if (v1) { route = '/api/inventory'; req.url = `${route}?what=${v1[1]}`; }
        // Only plain paths like /api/admin/create-user (no "..", no dots).
        if (!/^\/api(\/[A-Za-z0-9_-]+)+$/.test(route)) {
          res.statusCode = 404;
          return res.end(JSON.stringify({ error: 'Not found.' }));
        }
        let mod;
        try {
          mod = await server.ssrLoadModule(`${route}.js`);
        } catch {
          res.statusCode = 404;
          return res.end(JSON.stringify({ error: 'Not found.' }));
        }
        let raw = '';
        for await (const chunk of req) raw += chunk;
        try { req.body = raw ? JSON.parse(raw) : {}; } catch { req.body = {}; }
        Object.assign(process.env, env);
        res.status = (code) => { res.statusCode = code; return res; };
        res.json = (obj) => { res.setHeader('Content-Type', 'application/json'); res.end(JSON.stringify(obj)); return res; };
        try {
          await mod.default(req, res);
        } catch (err) {
          console.error(err);
          res.statusCode = 500;
          res.end(JSON.stringify({ error: 'Something went wrong on our side.' }));
        }
      });
    },
  };
}

export default defineConfig(({ mode }) => {
  const env = loadEnv(mode, process.cwd(), '');
  return {
    plugins: [react(), localApi(env)],
    server: { port: 5173 },
    build: {
      outDir: 'dist',
      sourcemap: false,
      rollupOptions: {
        output: {
          manualChunks: {
            react: ['react', 'react-dom', 'react-router-dom'],
            supabase: ['@supabase/supabase-js'],
          },
        },
      },
    },
  };
});
