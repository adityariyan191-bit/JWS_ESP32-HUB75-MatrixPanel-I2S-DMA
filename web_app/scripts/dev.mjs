import { spawn, spawnSync } from 'node:child_process';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const webRoot = path.resolve(__dirname, '..');
const isWin = process.platform === 'win32';

function npmExecArgs(args) {
  return isWin ? ['cmd.exe', ['/d', '/s', '/c', 'npm', ...args]] : ['npm', args];
}

function runSync(args) {
  const [cmd, cmdArgs] = npmExecArgs(args);
  const res = spawnSync(cmd, cmdArgs, { cwd: webRoot, stdio: 'inherit' });
  if (res.status !== 0) process.exit(res.status ?? 1);
}

// Kompilasi workspace shared & backend terlebih dahulu agar Node menjalankan ESM dist/*.js yang bersih
runSync(['run', 'build', '--workspace=shared']);
runSync(['run', 'build', '--workspace=backend']);

const procs = [];
const spawnBg = (label, cmd, args, extraEnv = {}) => {
  const child = spawn(cmd, args, {
    cwd: webRoot,
    stdio: 'inherit',
    env: { ...process.env, ...extraEnv },
  });
  child.on('exit', (code) => {
    if (code && code !== 0) {
      console.error(`[${label}] exited with code ${code}`);
    }
  });
  procs.push(child);
  return child;
};

console.log('Starting JWS Backend (http://0.0.0.0:4000) & React Frontend (http://0.0.0.0:5173)...');
const [tscCmd, tscArgs] = npmExecArgs([
  'exec',
  '--workspace=backend',
  '--',
  'tsc',
  '-w',
  '--preserveWatchOutput',
]);
spawnBg('backend-tsc', tscCmd, tscArgs);
spawnBg('backend', process.execPath, ['--watch', 'backend/dist/server.js'], {
  HOST: process.env.HOST || '0.0.0.0',
  PORT: process.env.PORT || '4000',
});
const [feCmd, feArgs] = npmExecArgs(['run', 'dev', '--workspace=frontend']);
spawnBg('frontend', feCmd, feArgs);

const shutdown = () => {
  for (const p of procs) {
    try {
      p.kill();
    } catch {}
  }
  process.exit(0);
};
process.on('SIGINT', shutdown);
process.on('SIGTERM', shutdown);
