import fs from 'node:fs';
import fsp from 'node:fs/promises';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const rootDir = path.resolve(__dirname, '..');
const outDir = path.join(rootDir, 'deploy-bundle');

async function copyDir(src, dest) {
  await fsp.mkdir(dest, { recursive: true });
  for (const entry of await fsp.readdir(src, { withFileTypes: true })) {
    const srcPath = path.join(src, entry.name);
    const destPath = path.join(dest, entry.name);
    if (entry.isDirectory()) {
      await copyDir(srcPath, destPath);
    } else if (!entry.name.endsWith('.test.js') && !entry.name.endsWith('.test.d.ts')) {
      await fsp.copyFile(srcPath, destPath);
    }
  }
}

async function main() {
  const backendDist = path.join(rootDir, 'backend', 'dist');
  const frontendDist = path.join(rootDir, 'frontend', 'dist');
  const sharedDist = path.join(rootDir, 'shared', 'dist');

  for (const dir of [backendDist, frontendDist, sharedDist]) {
    if (!fs.existsSync(dir)) {
      throw new Error(`Build artifact missing: ${dir}. Jalankan "npm run build" terlebih dahulu.`);
    }
  }

  await fsp.rm(outDir, { recursive: true, force: true });
  await fsp.mkdir(outDir, { recursive: true });

  // Salin HANYA hasil build terkompilasi (tanpa menyertakan kode sumber mentah .ts/.tsx)
  await copyDir(backendDist, path.join(outDir, 'backend', 'dist'));
  await copyDir(frontendDist, path.join(outDir, 'frontend', 'dist'));
  await copyDir(sharedDist, path.join(outDir, 'shared', 'dist'));
  await copyDir(path.join(rootDir, 'nginx'), path.join(outDir, 'nginx'));

  const sharedPkg = JSON.parse(
    await fsp.readFile(path.join(rootDir, 'shared', 'package.json'), 'utf8'),
  );
  delete sharedPkg.devDependencies;
  delete sharedPkg.scripts;
  await fsp.writeFile(
    path.join(outDir, 'shared', 'package.json'),
    JSON.stringify(sharedPkg, null, 2),
  );

  const backendPkg = JSON.parse(
    await fsp.readFile(path.join(rootDir, 'backend', 'package.json'), 'utf8'),
  );
  const prodPkg = {
    name: 'jws-portal-production',
    version: backendPkg.version,
    private: true,
    type: 'module',
    scripts: {
      start: 'node backend/dist/server.js',
    },
    dependencies: {
      ...backendPkg.dependencies,
      '@jws/shared': 'file:./shared',
    },
  };
  await fsp.writeFile(path.join(outDir, 'package.json'), JSON.stringify(prodPkg, null, 2));
  await fsp.copyFile(
    path.join(rootDir, 'ecosystem.config.cjs'),
    path.join(outDir, 'ecosystem.config.cjs'),
  );

  console.log(`Build-only deploy bundle created at: ${outDir}`);
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
