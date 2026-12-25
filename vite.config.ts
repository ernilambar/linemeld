import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import tailwindcss from '@tailwindcss/vite';
import { svelte } from '@sveltejs/vite-plugin-svelte';
import { defineConfig, loadEnv, type Plugin } from 'vite';

const PORT_FILE = resolve(process.cwd(), '.linelet-port');

function readPortFile(): string | undefined {
  try {
    const raw = readFileSync(PORT_FILE, 'utf8').trim();
    return /^[1-9]\d*$/.test(raw) ? raw : undefined;
  } catch {
    return undefined;
  }
}

const watchPortFile: Plugin = {
  name: 'linelet-backend-port',
  configureServer(server) {
    server.watcher.add(PORT_FILE);
    let pending = false;
    const restart = (file: string) => {
      if (file !== PORT_FILE || pending) return;
      pending = true;
      setTimeout(() => {
        void server.restart();
      }, 50);
    };
    server.watcher.on('add', restart);
    server.watcher.on('change', restart);
  },
};

export default defineConfig(({ mode }) => {
  const env = loadEnv(mode, '.', '');
  const envPort = env.LINELET_PORT?.trim();
  const fixedPort = envPort && envPort !== '0' ? envPort : undefined;
  const port = fixedPort ?? readPortFile() ?? '8080';
  const target = env.LINELET_BACKEND_URL || `http://127.0.0.1:${port}`;
  const watchPort = !env.LINELET_BACKEND_URL && !fixedPort;
  return {
    plugins: [tailwindcss(), svelte(), watchPort ? watchPortFile : null],
    server: {
      proxy: {
        '/api': target,
      },
    },
  };
});
