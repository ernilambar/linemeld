<script lang="ts">
  import { onDestroy, onMount } from 'svelte';
  import { loadInput, saveInput, sendInputBeacon } from './lib/persistence';
  import {
    APPEARANCES,
    DEFAULT_APPEARANCE,
    OPEN_SETTINGS_EVENT,
    applyAppearance,
    loadSettings,
    resolveAppearance,
    saveSettings,
    sendSettingsBeacon,
    type Appearance,
  } from './lib/settings';
  import { SEPARATORS, transformInput, type Separator } from './lib/transform';

  type CopyFeedback = 'idle' | 'copied' | 'failed';

  const PLACEHOLDER = 'Paste or type one item per line';
  const separatorNames: Record<Separator, string> = { '|': 'Pipe', ',': 'Comma' };
  const appearanceNames: Record<Appearance, string> = {
    system: 'System',
    light: 'Light',
    dark: 'Dark',
  };
  const darkQuery =
    typeof window !== 'undefined' && typeof window.matchMedia === 'function'
      ? window.matchMedia('(prefers-color-scheme: dark)')
      : undefined;

  let input = $state('');
  let separator = $state<Separator>('|');
  let count = $state(0);
  let output = $state('');
  let unavailable = $state(false);
  let restored = $state(false);
  let dirty = $state(false);
  let feedback = $state<CopyFeedback>('idle');
  let appearance = $state<Appearance>(DEFAULT_APPEARANCE);
  let settingsLoaded = false;
  let settingsDirty = false;
  let pendingSettings: Appearance | undefined;
  let savingSettings = false;
  let systemPrefersDark = $state(darkQuery?.matches ?? false);
  let settingsOpen = $state(false);
  let inputEl: HTMLTextAreaElement | undefined;
  let gutterEl: HTMLDivElement | undefined;
  let settingsDialogEl: HTMLDialogElement | undefined;
  let settingsCloseEl: HTMLButtonElement | undefined;
  let feedbackTimer: ReturnType<typeof setTimeout> | undefined;
  let pendingSave: string | undefined;
  let saving = false;

  const rowCount = $derived(input.split('\n').length);
  const rowNumbers = $derived(Array.from({ length: rowCount }, (_, i) => i + 1).join('\n'));
  const countLabel = $derived(
    unavailable ? 'Unavailable' : `${count} ${count === 1 ? 'item' : 'items'}`,
  );
  const copyLabel = $derived(
    feedback === 'copied' ? 'Copied!' : feedback === 'failed' ? 'Copy failed' : 'Copy',
  );
  const copyButtonClass = $derived(
    feedback === 'copied'
      ? 'bg-emerald-400 text-emerald-950 hover:bg-emerald-300 light:bg-emerald-500 light:text-white light:hover:bg-emerald-600'
      : feedback === 'failed'
        ? 'bg-red-400 text-red-950 hover:bg-red-300 light:bg-red-500 light:text-white light:hover:bg-red-600'
        : 'bg-zinc-100 text-zinc-950 hover:bg-white light:bg-zinc-900 light:text-zinc-50 light:hover:bg-zinc-800',
  );
  const resolvedAppearance = $derived(resolveAppearance(appearance, systemPrefersDark));

  async function drainSaves() {
    if (saving) return;
    saving = true;
    while (pendingSave !== undefined) {
      const value = pendingSave;
      pendingSave = undefined;
      try {
        await saveInput(value);
      } catch {
        // Keep typing responsive; the next edit retries with the latest value.
      }
    }
    saving = false;
  }

  function queueSave(value: string) {
    pendingSave = value;
    void drainSaves();
  }

  function syncGutterScroll() {
    if (gutterEl && inputEl) gutterEl.scrollTop = inputEl.scrollTop;
  }

  function markDirty() {
    dirty = true;
  }

  onMount(() => {
    inputEl?.focus();
    const handleSystemAppearance = (event: MediaQueryListEvent) => {
      systemPrefersDark = event.matches;
    };
    darkQuery?.addEventListener('change', handleSystemAppearance);
    const handleOpenSettings = () => openSettings();
    window.addEventListener(OPEN_SETTINGS_EVENT, handleOpenSettings);
    const handlePageHide = () => {
      if (restored) sendInputBeacon(input);
      if (settingsLoaded) sendSettingsBeacon({ appearance });
    };
    window.addEventListener('pagehide', handlePageHide);
    void (async () => {
      try {
        const saved = await loadInput();
        if (!dirty && input === '') input = saved;
      } catch {
        // Keep the empty editor when persisted input cannot be loaded.
      } finally {
        restored = true;
      }
    })();
    void (async () => {
      try {
        const saved = await loadSettings();
        if (!settingsDirty) appearance = saved.appearance;
      } catch {
        // Keep the default appearance when persisted settings cannot be loaded.
      } finally {
        settingsLoaded = true;
      }
    })();
    return () => {
      window.removeEventListener('pagehide', handlePageHide);
      window.removeEventListener(OPEN_SETTINGS_EVENT, handleOpenSettings);
      darkQuery?.removeEventListener('change', handleSystemAppearance);
    };
  });
  onDestroy(() => clearTimeout(feedbackTimer));

  // Apply the resolved appearance (system/light/dark) to the document root.
  $effect(() => {
    applyAppearance(resolvedAppearance);
  });

  // Keep the native modal dialog in sync with its button and Escape/close events.
  $effect(() => {
    syncDialog(settingsDialogEl, settingsOpen, settingsCloseEl);
  });

  function syncDialog(
    dialog: HTMLDialogElement | undefined,
    open: boolean,
    initialFocus: HTMLElement | undefined,
  ) {
    if (!dialog) return;
    if (open && !dialog.open) {
      dialog.showModal();
      initialFocus?.focus();
    } else if (!open && dialog.open) {
      dialog.close();
    }
  }

  // Persist edits through the backend, serialized so the latest value wins.
  $effect(() => {
    const value = input;
    if (!restored) return;
    queueSave(value);
  });

  // Ask the Blood backend for the transformed output whenever input or separator changes.
  // Cleanup aborts the in-flight request so stale responses never overwrite newer state.
  $effect(() => {
    const currentInput = input;
    const currentSeparator = separator;
    const controller = new AbortController();
    let active = true;

    transformInput(currentInput, currentSeparator, controller.signal)
      .then((result) => {
        if (!active) return;
        count = result.count;
        output = result.output;
        unavailable = false;
      })
      .catch((error: unknown) => {
        if (!active || (error instanceof DOMException && error.name === 'AbortError')) return;
        count = 0;
        output = '';
        unavailable = true;
      });

    return () => {
      active = false;
      controller.abort();
    };
  });

  // Reset feedback whenever the copyable output changes.
  $effect(() => {
    void output;
    clearTimeout(feedbackTimer);
    feedback = 'idle';
  });

  function showFeedback(value: Exclude<CopyFeedback, 'idle'>) {
    feedback = value;
    clearTimeout(feedbackTimer);
    feedbackTimer = setTimeout(() => {
      feedback = 'idle';
    }, 2000);
  }

  async function copyOutput() {
    if (!output) return;
    try {
      await navigator.clipboard.writeText(output);
      showFeedback('copied');
    } catch {
      showFeedback('failed');
    }
  }

  function handleKeydown(event: KeyboardEvent) {
    if ((event.metaKey || event.ctrlKey) && event.key === ',' && !event.isComposing) {
      event.preventDefault();
      openSettings();
      return;
    }
    if (settingsOpen) return;
    if (event.key !== 'Enter' || !(event.metaKey || event.ctrlKey) || event.isComposing) return;
    event.preventDefault();
    void copyOutput();
  }

  function openSettings() {
    settingsOpen = true;
  }

  function closeSettings() {
    settingsOpen = false;
  }

  async function drainSettingsSaves() {
    if (savingSettings) return;
    savingSettings = true;
    while (pendingSettings !== undefined) {
      const value = pendingSettings;
      pendingSettings = undefined;
      try {
        await saveSettings({ appearance: value });
      } catch {
        // Keep UI responsive; the next change or pagehide beacon retries the latest value.
      }
    }
    savingSettings = false;
  }

  function selectAppearance(value: Appearance) {
    appearance = value;
    settingsDirty = true;
    pendingSettings = value;
    void drainSettingsSaves();
  }

  function handleDialogClick(event: MouseEvent) {
    if (event.target !== event.currentTarget) return;
    if (event.currentTarget === settingsDialogEl) settingsOpen = false;
  }

  function clearAll() {
    input = '';
    dirty = true;
    clearTimeout(feedbackTimer);
    feedback = 'idle';
    inputEl?.focus();
  }
</script>

<svelte:window onkeydown={handleKeydown} />

<main class="mx-auto flex min-h-dvh w-full max-w-6xl flex-col gap-6 px-4 py-8 sm:px-6">
  <section class="grid flex-1 grid-cols-1 gap-4" aria-label="Workspace">
    <div class="flex flex-col gap-2">
      <div class="flex items-center justify-between gap-2">
        <label
          for="input"
          class="text-sm font-medium text-zinc-300 light:text-zinc-700"
        >
          Lines
        </label>
        <span
          class="rounded-md border border-zinc-800 bg-zinc-900/60 px-2.5 py-1 font-mono text-xs tabular-nums text-zinc-400 light:border-zinc-200 light:bg-white light:text-zinc-600"
          aria-live="polite"
        >
          {countLabel}
        </span>
      </div>
      <div
        class="flex min-h-48 w-full flex-1 resize-y overflow-hidden rounded-lg border border-zinc-800 bg-zinc-900/60 font-mono text-sm leading-relaxed focus-within:border-zinc-500 focus-within:ring-2 focus-within:ring-zinc-700 md:min-h-64 light:border-zinc-300 light:bg-white light:focus-within:border-zinc-400 light:focus-within:ring-zinc-200"
      >
        <div
          class="relative shrink-0 border-r border-zinc-800 light:border-zinc-200"
          style:width="calc({Math.max(2, String(rowCount).length)}ch + 1.25rem)"
          aria-hidden="true"
        >
          <!-- Extra bottom padding keeps the last rows aligned when a horizontal scrollbar shows. -->
          <div
            bind:this={gutterEl}
            class="absolute inset-0 select-none overflow-hidden whitespace-pre px-2 pb-10 pt-3 text-right tabular-nums text-zinc-600 light:text-zinc-400"
          >{rowNumbers}</div>
        </div>
        <textarea
          id="input"
          bind:this={inputEl}
          bind:value={input}
          oninput={markDirty}
          onscroll={syncGutterScroll}
          placeholder={PLACEHOLDER}
          spellcheck="false"
          wrap="off"
          class="min-w-0 flex-1 resize-none overscroll-none bg-transparent p-3 text-zinc-100 placeholder:text-zinc-600 focus:outline-none light:text-zinc-900 light:placeholder:text-zinc-400"
        ></textarea>
      </div>
      <div class="flex items-center justify-end gap-2">
        <button
          type="button"
          onclick={clearAll}
          class="rounded-md border border-zinc-700 px-2.5 py-1 text-sm text-zinc-300 transition-colors hover:border-zinc-500 hover:text-zinc-100 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-zinc-500 light:border-zinc-300 light:text-zinc-700 light:hover:border-zinc-400 light:hover:text-zinc-900 light:focus-visible:ring-zinc-400"
        >
          Clear
        </button>
      </div>
    </div>

    <div class="flex flex-col gap-2">
      <div class="flex flex-wrap items-center justify-between gap-2">
        <label
          for="output"
          class="text-sm font-medium text-zinc-300 light:text-zinc-700"
        >
          Result
        </label>
        <div class="flex flex-wrap items-center gap-3">
          <span id="separator-label" class="text-sm text-zinc-400 light:text-zinc-600">Join with</span>
          <fieldset
            aria-labelledby="separator-label"
            class="flex items-center gap-1 rounded-lg border border-zinc-800 bg-zinc-900/60 p-1 light:border-zinc-200 light:bg-white"
          >
            {#each SEPARATORS as sep (sep)}
              <label class="relative cursor-pointer select-none">
                <input
                  type="radio"
                  name="separator"
                  value={sep}
                  bind:group={separator}
                  class="peer sr-only"
                />
                <span
                  class="block rounded-md px-3 py-1 text-sm font-medium text-zinc-400 transition-colors peer-checked:bg-zinc-100 peer-checked:text-zinc-950 peer-focus-visible:outline-none peer-focus-visible:ring-2 peer-focus-visible:ring-zinc-400 light:text-zinc-600 light:peer-checked:bg-zinc-900 light:peer-checked:text-zinc-50 light:peer-focus-visible:ring-zinc-500"
                >
                  <span class="font-mono">{sep}</span> {separatorNames[sep]}
                </span>
              </label>
            {/each}
          </fieldset>
          <button
            type="button"
            onclick={copyOutput}
            disabled={!output}
            class="inline-flex min-w-32 items-center justify-center gap-1.5 rounded-md px-3 py-1.5 text-sm font-medium transition-colors focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-zinc-400 disabled:cursor-not-allowed disabled:bg-zinc-800 disabled:text-zinc-500 light:focus-visible:ring-zinc-500 light:disabled:bg-zinc-200 light:disabled:text-zinc-400 {copyButtonClass}"
          >
            {#if feedback === 'copied'}
              <svg
                viewBox="0 0 24 24"
                class="size-4"
                fill="none"
                stroke="currentColor"
                stroke-width="2"
                aria-hidden="true"
              >
                <path d="m5 13 4 4 10-10" />
              </svg>
              {copyLabel}
            {:else if feedback === 'failed'}
              <svg
                viewBox="0 0 24 24"
                class="size-4"
                fill="none"
                stroke="currentColor"
                stroke-width="2"
                aria-hidden="true"
              >
                <path d="M6 6l12 12M18 6 6 18" />
              </svg>
              {copyLabel}
            {:else}
              <svg
                viewBox="0 0 24 24"
                class="size-4"
                fill="none"
                stroke="currentColor"
                stroke-width="2"
                aria-hidden="true"
              >
                <rect x="9" y="9" width="11" height="11" rx="2" />
                <path d="M5 15V6a2 2 0 0 1 2-2h9" />
              </svg>
              {copyLabel}
            {/if}
          </button>
        </div>
      </div>
      <textarea
        id="output"
        readonly
        value={output}
        placeholder="Result appears here"
        spellcheck="false"
        class="min-h-48 w-full flex-1 resize-y rounded-lg border border-zinc-800 bg-zinc-950/60 p-3 font-mono text-sm leading-relaxed text-zinc-200 placeholder:text-zinc-600 focus:border-zinc-500 focus:outline-none focus:ring-2 focus:ring-zinc-700 md:min-h-64 light:border-zinc-300 light:bg-zinc-50 light:text-zinc-800 light:placeholder:text-zinc-400 light:focus:border-zinc-400 light:focus:ring-zinc-200"
      ></textarea>
      <span class="sr-only" role="status" aria-live="polite">
        {feedback === 'copied'
          ? 'Output copied to clipboard'
          : feedback === 'failed'
            ? 'Copy failed'
            : ''}
      </span>
    </div>
  </section>
</main>

<dialog
  bind:this={settingsDialogEl}
  onclose={() => (settingsOpen = false)}
  onclick={handleDialogClick}
  aria-labelledby="settings-title"
  class="m-auto w-[min(27rem,calc(100vw-2rem))] rounded-2xl border border-zinc-800 bg-zinc-900 p-0 text-zinc-100 shadow-2xl shadow-black/60 light:border-zinc-200 light:bg-white light:text-zinc-900 light:shadow-black/20"
>
  <div class="px-6 pb-2 pt-6">
    <h2 id="settings-title" class="text-xl font-semibold tracking-tight text-zinc-50 light:text-zinc-900">
      Settings
    </h2>
  </div>

  <div class="flex flex-col gap-3 px-6 py-4">
    <fieldset class="flex flex-col gap-2">
      <legend
        class="mb-2 text-xs font-medium uppercase tracking-wider text-zinc-400 light:text-zinc-600"
      >
        Appearance
      </legend>
      <div
        class="grid grid-cols-3 gap-1 rounded-lg border border-zinc-800 bg-zinc-900/60 p-1 light:border-zinc-200 light:bg-zinc-50"
      >
        {#each APPEARANCES as option (option)}
          <label class="relative cursor-pointer select-none">
            <input
              type="radio"
              name="appearance"
              value={option}
              checked={appearance === option}
              onchange={() => selectAppearance(option)}
              class="peer sr-only"
            />
            <span
              class="flex items-center justify-center rounded-md px-3 py-1.5 text-sm font-medium text-zinc-400 transition-colors peer-checked:bg-zinc-100 peer-checked:text-zinc-950 peer-focus-visible:outline-none peer-focus-visible:ring-2 peer-focus-visible:ring-zinc-400 light:text-zinc-600 light:peer-checked:bg-zinc-900 light:peer-checked:text-zinc-50 light:peer-focus-visible:ring-zinc-500"
            >
              {appearanceNames[option]}
            </span>
          </label>
        {/each}
      </div>
      <p class="text-sm text-zinc-400 light:text-zinc-600">
        System follows your Mac's light or dark appearance.
      </p>
    </fieldset>
  </div>

  <div class="flex items-center justify-end border-t border-zinc-800 px-6 py-4 light:border-zinc-200">
    <button
      type="button"
      bind:this={settingsCloseEl}
      onclick={closeSettings}
      class="rounded-md bg-zinc-100 px-3 py-1.5 text-sm font-medium text-zinc-950 transition-colors hover:bg-white focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-zinc-400 light:bg-zinc-900 light:text-zinc-50 light:hover:bg-zinc-800 light:focus-visible:ring-zinc-500"
    >
      Close
    </button>
  </div>
</dialog>
