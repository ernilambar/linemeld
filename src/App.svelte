<script lang="ts">
  import { onDestroy, onMount } from 'svelte';
  import { loadInput, saveInput, sendInputBeacon } from './lib/persistence';
  import {
    APPEARANCES,
    CLEAR_INPUT_EVENT,
    COPY_RESULT_EVENT,
    DEFAULT_SETTINGS,
    OPEN_SETTINGS_EVENT,
    applyAppearance,
    loadSettings,
    resolveAppearance,
    saveSettings,
    sendSettingsBeacon,
    syncWindowAppearance,
    type Appearance,
    type AppSettings,
  } from './lib/settings';
  import { QUOTES, SEPARATORS, isPresetSeparator, transformInput, type Quote } from './lib/transform';

  type CopyFeedback = 'idle' | 'copied' | 'failed';

  const PLACEHOLDER = 'Paste or type one item per line';
  const CUSTOM = 'custom';
  const MIN_SPLIT = 20;
  const MAX_SPLIT = 80;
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
  let count = $state(0);
  let removed = $state(0);
  let output = $state('');
  let unavailable = $state(false);
  let restored = $state(false);
  let dirty = $state(false);
  let feedback = $state<CopyFeedback>('idle');
  let settings = $state.raw<AppSettings>(DEFAULT_SETTINGS);
  // Kept separate from the value so typing a preset (e.g. ",") does not close the custom field.
  let customSeparator = $state(false);
  let settingsLoaded = $state(false);
  let pendingSettings: AppSettings | undefined;
  let savingSettings = false;
  let systemPrefersDark = $state(darkQuery?.matches ?? false);
  let settingsOpen = $state(false);
  // Share of the text area height given to the input pane, in percent.
  let split = $state(50);
  let inputEl: HTMLTextAreaElement | undefined;
  let gutterEl: HTMLDivElement | undefined;
  let inputPaneEl: HTMLDivElement | undefined;
  let outputEl: HTMLTextAreaElement | undefined;
  let settingsDialogEl: HTMLDialogElement | undefined;
  let settingsCloseEl: HTMLButtonElement | undefined;
  let feedbackTimer: ReturnType<typeof setTimeout> | undefined;
  let pendingSave: string | undefined;
  let saving = false;

  const rowCount = $derived(input.split('\n').length);
  const rowNumbers = $derived(Array.from({ length: rowCount }, (_, i) => i + 1).join('\n'));
  const removedLabel = $derived(
    removed > 0 ? `, ${removed} ${removed === 1 ? 'duplicate' : 'duplicates'} removed` : '',
  );
  const countLabel = $derived(
    unavailable ? 'Unavailable' : `${count} ${count === 1 ? 'item' : 'items'}${removedLabel}`,
  );
  const copyLabel = $derived(
    feedback === 'copied' ? 'Copied' : feedback === 'failed' ? 'Copy failed' : 'Copy',
  );
  const resolvedAppearance = $derived(resolveAppearance(settings.appearance, systemPrefersDark));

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

  function setSplit(value: number) {
    split = Math.min(MAX_SPLIT, Math.max(MIN_SPLIT, value));
  }

  function startSplitDrag(event: PointerEvent & { currentTarget: HTMLElement }) {
    event.preventDefault();
    event.currentTarget.setPointerCapture(event.pointerId);
  }

  function dragSplit(event: PointerEvent & { currentTarget: HTMLElement }) {
    if (!event.currentTarget.hasPointerCapture(event.pointerId) || !inputPaneEl || !outputEl) return;
    const { top, height } = inputPaneEl.getBoundingClientRect();
    setSplit(((event.clientY - top) / (height + outputEl.offsetHeight)) * 100);
  }

  function handleSplitKeydown(event: KeyboardEvent) {
    if (event.key !== 'ArrowUp' && event.key !== 'ArrowDown') return;
    event.preventDefault();
    setSplit(split + (event.key === 'ArrowUp' ? -5 : 5));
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
    const handleCopyResult = () => {
      if (!settingsOpen) void copyOutput();
    };
    window.addEventListener(COPY_RESULT_EVENT, handleCopyResult);
    const handleClearInput = () => {
      if (!settingsOpen) clearAll();
    };
    window.addEventListener(CLEAR_INPUT_EVENT, handleClearInput);
    const handlePageHide = () => {
      if (restored) sendInputBeacon(input);
      if (settingsLoaded) sendSettingsBeacon(settings);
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
        settings = await loadSettings();
        customSeparator = !isPresetSeparator(settings.separator);
      } catch {
        // Keep the defaults when persisted settings cannot be loaded.
      } finally {
        settingsLoaded = true;
      }
    })();
    return () => {
      window.removeEventListener('pagehide', handlePageHide);
      window.removeEventListener(OPEN_SETTINGS_EVENT, handleOpenSettings);
      window.removeEventListener(COPY_RESULT_EVENT, handleCopyResult);
      window.removeEventListener(CLEAR_INPUT_EVENT, handleClearInput);
      darkQuery?.removeEventListener('change', handleSystemAppearance);
    };
  });
  onDestroy(() => clearTimeout(feedbackTimer));

  // Apply the resolved appearance (system/light/dark) to the document root.
  $effect(() => {
    applyAppearance(resolvedAppearance);
  });

  // Match the native window to the saved preference; the first call also reveals the window.
  $effect(() => {
    if (settingsLoaded) syncWindowAppearance(settings.appearance);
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

  // Ask the Blood backend for the transformed output whenever input or join options change.
  // Cleanup aborts the in-flight request so stale responses never overwrite newer state.
  $effect(() => {
    const currentInput = input;
    const { separator, quote, dedupe } = settings;
    const controller = new AbortController();
    let active = true;

    transformInput(currentInput, { separator, quote, dedupe }, controller.signal)
      .then((result) => {
        if (!active) return;
        count = result.count;
        removed = result.removed;
        output = result.output;
        unavailable = false;
      })
      .catch((error: unknown) => {
        if (!active || (error instanceof DOMException && error.name === 'AbortError')) return;
        count = 0;
        removed = 0;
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
        await saveSettings(value);
      } catch {
        // Keep UI responsive; the next change or pagehide beacon retries the latest value.
      }
    }
    savingSettings = false;
  }

  function updateSettings(changes: Partial<AppSettings>) {
    settings = { ...settings, ...changes };
    pendingSettings = settings;
    void drainSettingsSaves();
  }

  function selectSeparator(value: string) {
    customSeparator = value === CUSTOM;
    if (!customSeparator) updateSettings({ separator: value });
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

<main class="flex h-dvh flex-col border-t border-(--separator)" aria-label="Workspace">
  <div
    bind:this={inputPaneEl}
    class="flex min-h-0 basis-0 bg-(--pane) font-mono leading-relaxed"
    style:flex-grow={split}
  >
    <div
      class="relative shrink-0 border-r border-(--separator)"
      style:width="calc({Math.max(2, String(rowCount).length)}ch + 1.25rem)"
      aria-hidden="true"
    >
      <!-- Extra bottom padding keeps the last rows aligned when a horizontal scrollbar shows. -->
      <div
        bind:this={gutterEl}
        class="absolute inset-0 overflow-hidden whitespace-pre px-2 pb-10 pt-2 text-right tabular-nums text-(--tertiary-label)"
      >{rowNumbers}</div>
    </div>
    <textarea
      id="input"
      bind:this={inputEl}
      bind:value={input}
      oninput={markDirty}
      onscroll={syncGutterScroll}
      placeholder={PLACEHOLDER}
      aria-label="Lines"
      spellcheck="false"
      wrap="off"
      class="min-w-0 flex-1 resize-none overscroll-none px-2.5 py-2 outline-none placeholder:text-(--tertiary-label)"
    ></textarea>
  </div>

  <!-- A focusable separator is the ARIA pattern for a window splitter. -->
  <!-- svelte-ignore a11y_no_noninteractive_tabindex, a11y_no_noninteractive_element_interactions -->
  <div
    role="separator"
    tabindex="0"
    aria-label="Resize panes"
    aria-orientation="horizontal"
    aria-valuenow={Math.round(split)}
    aria-valuemin={MIN_SPLIT}
    aria-valuemax={MAX_SPLIT}
    onpointerdown={startSplitDrag}
    onpointermove={dragSplit}
    ondblclick={() => setSplit(50)}
    onkeydown={handleSplitKeydown}
    class="relative z-10 h-px shrink-0 cursor-row-resize touch-none bg-(--separator) outline-none after:absolute after:inset-x-0 after:-inset-y-1 focus-visible:bg-[AccentColor]"
  ></div>

  <div
    class="flex shrink-0 flex-wrap items-center gap-x-4 gap-y-1.5 border-b border-(--separator) px-3 py-2"
  >
    <fieldset disabled={!settingsLoaded} class="flex flex-wrap items-center gap-x-4 gap-y-1.5">
      <legend class="sr-only">Join options</legend>
      <label class="flex items-center gap-1.5">
        Join with
        <select
          value={customSeparator ? CUSTOM : settings.separator}
          onchange={(event) => selectSeparator(event.currentTarget.value)}
        >
          {#each SEPARATORS as { value, label } (value)}
            <option {value}>{label}</option>
          {/each}
          <option value={CUSTOM}>Custom…</option>
        </select>
      </label>
      {#if customSeparator}
        <input
          type="text"
          value={settings.separator}
          oninput={(event) => updateSettings({ separator: event.currentTarget.value })}
          aria-label="Custom separator"
          autocomplete="off"
          spellcheck="false"
          class="w-16"
        />
      {/if}
      <label class="flex items-center gap-1.5">
        Quotes
        <select
          value={settings.quote}
          onchange={(event) => updateSettings({ quote: event.currentTarget.value as Quote })}
        >
          {#each QUOTES as { value, label } (value)}
            <option {value}>{label}</option>
          {/each}
        </select>
      </label>
      <label class="flex items-center gap-1.5">
        <input
          type="checkbox"
          checked={settings.dedupe}
          onchange={(event) => updateSettings({ dedupe: event.currentTarget.checked })}
        />
        Remove duplicates
      </label>
    </fieldset>
    <div class="ml-auto flex items-center gap-2">
      <button type="button" onclick={clearAll} disabled={!input}>Clear</button>
      <button type="button" onclick={copyOutput} disabled={!output} class="min-w-24">
        {copyLabel}
      </button>
    </div>
  </div>

  <textarea
    id="output"
    bind:this={outputEl}
    readonly
    value={output}
    placeholder="Result appears here"
    aria-label="Result"
    spellcheck="false"
    class="min-h-0 w-full basis-0 resize-none overscroll-none bg-(--pane) px-2.5 py-2 font-mono leading-relaxed outline-none placeholder:text-(--tertiary-label)"
    style:flex-grow={100 - split}
  ></textarea>

  <footer
    class="flex h-6 shrink-0 items-center border-t border-(--separator) px-3 text-[11px] tabular-nums text-(--secondary-label)"
  >
    <span aria-live="polite">{countLabel}</span>
  </footer>

  <span class="sr-only" role="status" aria-live="polite">
    {feedback === 'copied'
      ? 'Output copied to clipboard'
      : feedback === 'failed'
        ? 'Copy failed'
        : ''}
  </span>
</main>

<dialog
  bind:this={settingsDialogEl}
  onclose={() => (settingsOpen = false)}
  onclick={handleDialogClick}
  aria-labelledby="settings-title"
  class="m-auto w-80 rounded-xl border border-(--separator) bg-(--dialog) p-0 text-inherit shadow-2xl"
>
  <div class="flex flex-col gap-4 p-5">
    <h2 id="settings-title" class="font-semibold">Settings</h2>
    <fieldset disabled={!settingsLoaded} class="flex items-center gap-3">
      <legend class="sr-only">Appearance</legend>
      <span aria-hidden="true">Appearance:</span>
      {#each APPEARANCES as option (option)}
        <label class="flex items-center gap-1.5">
          <input
            type="radio"
            name="appearance"
            value={option}
            checked={settings.appearance === option}
            onchange={() => updateSettings({ appearance: option })}
          />
          {appearanceNames[option]}
        </label>
      {/each}
    </fieldset>
    <div class="flex justify-end">
      <button type="button" bind:this={settingsCloseEl} onclick={closeSettings}>Done</button>
    </div>
  </div>
</dialog>
