import tailwindcss from '@tailwindcss/vite';
import { svelte } from '@sveltejs/vite-plugin-svelte';
import { defineConfig, loadEnv } from 'vite';

export default defineConfig(({ mode }) => {
  const env = loadEnv(mode, '.', '');
  const port = env.LINELET_PORT || '8080';
  const target = env.LINELET_BACKEND_URL || `http://127.0.0.1:${port}`;
  return {
    plugins: [tailwindcss(), svelte()],
    server: {
      proxy: {
        '/api': target,
      },
    },
  };
});
