import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { createApp } from './app.js';
import { PortalStore } from './store.js';

const __dirname = path.dirname(fileURLToPath(import.meta.url));

function muatBerkasEnv(candidates: string[]): void {
  for (const p of candidates) {
    if (!fs.existsSync(p)) continue;
    const lines = fs.readFileSync(p, 'utf8').split(/\r?\n/);
    for (const rawLine of lines) {
      const line = rawLine.trim();
      if (!line || line.startsWith('#')) continue;
      const eq = line.indexOf('=');
      if (eq <= 0) continue;
      const key = line.slice(0, eq).trim();
      let val = line.slice(eq + 1).trim();
      if (
        (val.startsWith('"') && val.endsWith('"')) ||
        (val.startsWith("'") && val.endsWith("'"))
      ) {
        val = val.slice(1, -1);
      }
      if (process.env[key] === undefined) {
        process.env[key] = val.replace(/\\n/g, '\n');
      }
    }
    break;
  }
}

function resolveFrontendDist(): string | undefined {
  const candidates = [
    process.env.FRONTEND_DIST,
    path.resolve(__dirname, '../../frontend/dist'),
    path.resolve(__dirname, '../frontend/dist'),
  ].filter((p): p is string => Boolean(p));

  return candidates.find((p) => fs.existsSync(path.join(p, 'index.html')));
}

async function main() {
  muatBerkasEnv([
    path.resolve(process.cwd(), '.env'),
    path.resolve(__dirname, '../../.env'),
    path.resolve(__dirname, '../.env'),
  ]);
  const dataDir = process.env.DATA_DIR || path.resolve(process.cwd(), 'data');
  const port = Number.parseInt(process.env.PORT || '4000', 10) || 4000;
  const host = process.env.HOST || '0.0.0.0';

  const store = new PortalStore(dataDir);
  await store.init();

  const frontendDist = resolveFrontendDist();
  const app = createApp(store, frontendDist);

  const server = app.listen(port, host, () => {
    console.log(`JWS Portal running on http://${host}:${port}`);
    if (frontendDist) console.log(`Serving frontend SPA from ${frontendDist}`);
  });

  const shutdown = async () => {
    await store.flushPendingSave().catch(() => {});
    server.close(() => process.exit(0));
  };
  process.on('SIGINT', () => void shutdown());
  process.on('SIGTERM', () => void shutdown());
}

main().catch((err) => {
  console.error('Failed to start JWS Portal:', err);
  process.exit(1);
});
