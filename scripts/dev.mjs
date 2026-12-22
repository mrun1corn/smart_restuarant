import { spawn } from 'node:child_process';

const npmCmd = process.platform === 'win32' ? 'npm.cmd' : 'npm';
const npxCmd = process.platform === 'win32' ? 'npx.cmd' : 'npx';

const children = [];
const shutdown = () => {
  for (const child of children) child.kill();
  process.exit(0);
};
process.on('SIGINT', shutdown);
process.on('SIGTERM', shutdown);

const frontend = spawn(npmCmd, ['run', 'dev:frontend'], { stdio: 'inherit', shell: true });
children.push(frontend);

const tunnel = spawn(npxCmd, ['--no-install', 'localtunnel', '--port', '5173'], { stdio: ['ignore', 'pipe', 'inherit'], shell: true });
children.push(tunnel);

let backendStarted = false;
const startBackend = (frontendUrl) => {
  if (backendStarted) return;
  backendStarted = true;
  const env = frontendUrl ? { ...process.env, FRONTEND_URL: frontendUrl } : process.env;
  console.log(`\n==> Starting backend${frontendUrl ? ` with FRONTEND_URL=${frontendUrl}` : ''}\n`);
  const backend = spawn(npmCmd, ['run', 'dev:backend'], { stdio: 'inherit', shell: true, env });
  children.push(backend);
};

const fallbackTimer = setTimeout(() => startBackend(null), 5000);

tunnel.stdout.on('data', (chunk) => {
  const text = chunk.toString();
  process.stdout.write(text);
  const match = text.match(/https:\/\/\S+/);
  if (match) {
    clearTimeout(fallbackTimer);
    startBackend(match[0].trim());
  }
});
