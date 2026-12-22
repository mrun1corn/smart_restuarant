import { spawn } from 'node:child_process';
import { existsSync } from 'node:fs';
import { resolve } from 'node:path';

const npmCmd = process.platform === 'win32' ? 'npm.cmd' : 'npm';
const cloudflaredCmd =
  process.platform === 'win32'
    ? ['C:\\Program Files (x86)\\cloudflared\\cloudflared.exe', 'C:\\Program Files\\cloudflared\\cloudflared.exe'].find((p) => existsSync(p)) || 'cloudflared'
    : 'cloudflared';

const children = [];
const shutdown = () => {
  for (const child of children) child.kill();
  process.exit(0);
};
process.on('SIGINT', shutdown);
process.on('SIGTERM', shutdown);

const frontend = spawn(npmCmd, ['run', 'dev:frontend'], { stdio: 'inherit', shell: true });
children.push(frontend);

const tunnel = spawn(cloudflaredCmd, ['tunnel', '--url', 'http://localhost:5173'], { stdio: ['ignore', 'pipe', 'pipe'], shell: false });
children.push(tunnel);

let backendStarted = false;
const enginePath = resolve('backend/node_modules/@prisma/engines/query_engine-windows.dll.node');
const startBackend = (frontendUrl) => {
  if (backendStarted) return;
  backendStarted = true;
  const env = {
    ...process.env,
    ...(frontendUrl ? { FRONTEND_URL: frontendUrl } : {}),
    ...(existsSync(enginePath) ? { PRISMA_QUERY_ENGINE_LIBRARY: enginePath } : {}),
  };
  console.log(`\n==> Starting backend${frontendUrl ? ` with FRONTEND_URL=${frontendUrl}` : ''}\n`);
  const backend = spawn(npmCmd, ['run', 'dev:backend'], { stdio: 'inherit', shell: true, env });
  children.push(backend);
};

const fallbackTimer = setTimeout(() => startBackend(null), 5000);

const handleTunnelOutput = (chunk) => {
  const text = chunk.toString();
  process.stdout.write(text);
  const match = text.match(/https:\/\/[a-z0-9-]+\.trycloudflare\.com/i);
  if (match) {
    clearTimeout(fallbackTimer);
    startBackend(match[0].trim());
  }
};
tunnel.stdout.on('data', handleTunnelOutput);
tunnel.stderr.on('data', handleTunnelOutput);
