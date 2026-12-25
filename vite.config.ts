import tailwindcss from '@tailwindcss/vite';
import { svelte } from '@sveltejs/vite-plugin-svelte';
import { defineConfig, loadEnv } from 'vite';
import packageJson from './package.json' with { type: 'json' };

export default defineConfig(({ mode }) => {
  const env = loadEnv(mode, '.', '');
  const port = env.LINELET_PORT || '8080';
  const target = env.LINELET_BACKEND_URL || `http://127.0.0.1:${port}`;
  return {
    plugins: [tailwindcss(), svelte()],
    define: {
      __APP_VERSION__: JSON.stringify(packageJson.version),
    },
    server: {
      proxy: {
        '/api': target,
      },
    },
  };
});
