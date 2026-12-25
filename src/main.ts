import { mount } from 'svelte';
import './app.css';
import { APP_NAME } from './lib/about';
import App from './App.svelte';

document.title = APP_NAME;

const app = mount(App, {
  target: document.getElementById('app')!,
});

export default app;
