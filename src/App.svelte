<script lang="ts">
  import { onDestroy, onMount } from 'svelte';
  import { readTextFile } from './lib/drop';
  import { loadInput, saveInput, sendInputBeacon } from './lib/persistence';
  import {
    CLEAR_INPUT_EVENT,
    COPY_RESULT_EVENT,
    DEFAULT_SETTINGS,
    SET_APPEARANCE_EVENT,
    applyAppearance,
    isAppearance,
    loadSettings,
    resolveAppearance,
    saveSettings,
    sendSettingsBeacon,
    syncMenuState,
    syncWindowAppearance,
    type AppSettings,
  } from './lib/settings';
  import {
    DEFAULT_STATE,
    MAX_SPLIT,
    MIN_SPLIT,
    MODES,
    loadState,
    saveState,
    sendStateBeacon,
    type AppState,
  } from './lib/state';
  import {
    QUOTES,
    SEPARATORS,
    SORTS,
    isPresetSeparator,
    transformInput,
    type Quote,
    type Sort,
  } from './lib/transform';

  type CopyFeedback = 'idle' | 'copied' | 'failed';

  const CUSTOM = 'custom';
  const darkQuery =
    typeof window !== 'undefined' && typeof window.matchMedia === 'function'
      ? window.matchMedia('(prefers-color-scheme: dark)')
      : undefined;

  let input = $state('');
  let count = $state(0);
  let removed = $state(0);
  let output = $state('');
  let unavailable = $state(false);
  let dropFailed = $state(false);
  let restored = $state(false);
  let dirty = $state(false);
  let feedback = $state<CopyFeedback>('idle');
  let settings = $state.raw<AppSettings>(DEFAULT_SETTINGS);
  let appState = $state.raw<AppState>(DEFAULT_STATE);
  // Kept separate from the value so typing a preset (e.g. ",") does not close the custom field.
  let customSeparator = $state(false);
  let settingsLoaded = $state(false);
  let stateLoaded = $state(false);
  const queueSettingsSave = createSaveQueue(saveSettings);
  const queueStateSave = createSaveQueue(saveState);
  let systemPrefersDark = $state(darkQuery?.matches ?? false);
  // Live divider position; saved to the app state when a drag or key press ends.
  let split = $state(DEFAULT_STATE.split);
  let inputEl: HTMLTextAreaElement | undefined;
  let gutterEl: HTMLDivElement | undefined;
  let inputPaneEl: HTMLDivElement | undefined;
  let outputEl: HTMLTextAreaElement | undefined;
  let feedbackTimer: ReturnType<typeof setTimeout> | undefined;
  let pendingSave: string | undefined;
  let saving = false;

  const rowCount = $derived(input.split('\n').length);
  const rowNumbers = $derived(Array.from({ length: rowCount }, (_, i) => i + 1).join('\n'));
  const placeholder = $derived(
    appState.mode === 'split' ? 'Paste or type text to split' : 'Paste or type one item per line',
  );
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
    saveSplit();
  }

  function resetSplit() {
    setSplit(DEFAULT_STATE.split);
    saveSplit();
  }

  function saveSplit() {
    const value = Math.round(split);
    if (stateLoaded && value !== appState.split) updateState({ split: value });
  }

  function markDirty() {
    dirty = true;
    dropFailed = false;
  }

  onMount(() => {
    inputEl?.focus();
    const handleSystemAppearance = (event: MediaQueryListEvent) => {
      systemPrefersDark = event.matches;
    };
    darkQuery?.addEventListener('change', handleSystemAppearance);
    const handleSetAppearance = (event: Event) => {
      const appearance: unknown = (event as CustomEvent).detail;
      if (settingsLoaded && isAppearance(appearance)) updateSettings({ appearance });
    };
    window.addEventListener(SET_APPEARANCE_EVENT, handleSetAppearance);
    const handleCopyResult = () => void copyOutput();
    window.addEventListener(COPY_RESULT_EVENT, handleCopyResult);
    window.addEventListener(CLEAR_INPUT_EVENT, clearAll);
    const handlePageHide = () => {
      if (restored || dirty) sendInputBeacon(input);
      if (settingsLoaded) sendSettingsBeacon(settings);
      if (stateLoaded) sendStateBeacon(appState);
    };
    window.addEventListener('pagehide', handlePageHide);
    void (async () => {
      try {
        const saved = await loadInput();
        if (!dirty && input === '') input = saved;
        restored = true;
      } catch {
        // Keep the empty editor, and leave the saved input alone until the user edits.
      }
    })();
    void (async () => {
      try {
        settings = await loadSettings();
      } catch {
        // Keep the defaults when persisted settings cannot be loaded.
      } finally {
        settingsLoaded = true;
      }
    })();
    void (async () => {
      try {
        appState = await loadState();
        customSeparator = !isPresetSeparator(appState.separator);
        split = appState.split;
      } catch {
        // Keep the defaults when persisted state cannot be loaded.
      } finally {
        stateLoaded = true;
      }
    })();
    return () => {
      window.removeEventListener('pagehide', handlePageHide);
      window.removeEventListener(SET_APPEARANCE_EVENT, handleSetAppearance);
      window.removeEventListener(COPY_RESULT_EVENT, handleCopyResult);
      window.removeEventListener(CLEAR_INPUT_EVENT, clearAll);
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
    if (settingsLoaded && stateLoaded) syncWindowAppearance(settings.appearance);
  });

  // Enable or gray out the native Copy Result and Clear Lines menu items.
  $effect(() => {
    syncMenuState({ canCopy: output !== '', canClear: input !== '' });
  });

  // Persist edits through the backend, serialized so the latest value wins.
  $effect(() => {
    const value = input;
    if (!restored && !dirty) return;
    queueSave(value);
  });

  // Ask the Blood backend for the transformed output whenever input or join options change.
  // Cleanup aborts the in-flight request so stale responses never overwrite newer state.
  $effect(() => {
    const currentInput = input;
    const { mode, separator, quote, dedupe, sort } = appState;
    const ends =
      mode === 'split'
        ? { delimiter: separator, separator: '\n' }
        : { delimiter: '\n', separator };
    const controller = new AbortController();
    let active = true;

    transformInput(currentInput, { ...ends, quote, dedupe, sort }, controller.signal)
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
    if (event.key !== 'Enter' || !(event.metaKey || event.ctrlKey) || event.isComposing) return;
    event.preventDefault();
    void copyOutput();
  }

  /** Serialize saves so the latest value wins. */
  function createSaveQueue<T>(save: (value: T) => Promise<void>): (value: T) => void {
    let pending: T | undefined;
    let running = false;
    return async (value) => {
      pending = value;
      if (running) return;
      running = true;
      while (pending !== undefined) {
        const next = pending;
        pending = undefined;
        try {
          await save(next);
        } catch {
          // Keep UI responsive; the next change or pagehide beacon retries the latest value.
        }
      }
      running = false;
    };
  }

  function updateSettings(changes: Partial<AppSettings>) {
    settings = { ...settings, ...changes };
    queueSettingsSave(settings);
  }

  function updateState(changes: Partial<AppState>) {
    appState = { ...appState, ...changes };
    queueStateSave(appState);
  }

  function selectSeparator(value: string) {
    customSeparator = value === CUSTOM;
    if (!customSeparator) updateState({ separator: value });
    // The single-line custom field cannot show a line break, so start it empty.
    else if (appState.separator === '\n') updateState({ separator: '' });
  }

  function clearAll() {
    replaceInput('');
  }

  function replaceInput(text: string) {
    if (!inputEl) return;
    inputEl.focus();
    inputEl.select();
    // Deprecated, but the only way to edit a textarea that Cmd+Z can undo.
    document.execCommand(text ? 'insertText' : 'delete', false, text);
  }

  // Only files are intercepted; dragging selected text keeps its native behavior.
  function handleDragOver(event: DragEvent) {
    if (!event.dataTransfer?.types.includes('Files')) return;
    event.preventDefault();
    event.dataTransfer.dropEffect = 'copy';
  }

  async function handleDrop(event: DragEvent) {
    if (!event.dataTransfer?.types.includes('Files')) return;
    event.preventDefault();
    const file = event.dataTransfer.files[0];
    if (!file) return;
    try {
      const text = await readTextFile(file);
      dropFailed = false;
      replaceInput(text);
    } catch {
      dropFailed = true;
    }
  }
</script>

<svelte:window onkeydown={handleKeydown} ondragover={handleDragOver} ondrop={handleDrop} />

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
      {placeholder}
      aria-label="Lines"
      spellcheck="false"
      wrap="off"
      class="min-w-0 flex-1 resize-none overscroll-none px-2.5 py-2 outline-none placeholder:text-(--secondary-label)"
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
    onlostpointercapture={saveSplit}
    ondblclick={resetSplit}
    onkeydown={handleSplitKeydown}
    class="relative z-10 h-px shrink-0 cursor-row-resize touch-none bg-(--separator) outline-none after:absolute after:inset-x-0 after:-inset-y-1 focus-visible:bg-[AccentColor]"
  ></div>

  <div
    class="flex shrink-0 items-start gap-4 border-b border-(--separator) px-3 py-2"
  >
    <fieldset disabled={!stateLoaded} class="flex min-w-0 flex-1 flex-wrap items-center gap-x-4 gap-y-1.5">
      <legend class="sr-only">Join options</legend>
      <div class="flex items-center gap-2">
        <div role="radiogroup" aria-label="Action" class="flex rounded-md bg-(--separator) p-0.5">
          {#each MODES as { value, label } (value)}
            <label
              class="rounded px-2.5 py-px has-checked:bg-(--segment) has-checked:shadow-sm has-focus-visible:outline-2 has-focus-visible:outline-[AccentColor]"
            >
              <input
                type="radio"
                name="mode"
                {value}
                checked={appState.mode === value}
                onchange={() => updateState({ mode: value })}
                class="sr-only"
              />
              {label}
            </label>
          {/each}
        </div>
        <label class="flex items-center gap-1.5">
          <!-- Fixed width so switching modes does not move the controls. -->
          <span class="w-7">{appState.mode === 'split' ? 'at' : 'with'}</span>
          <select
            aria-label={appState.mode === 'split' ? 'Split at' : 'Join with'}
            value={customSeparator ? CUSTOM : appState.separator}
            onchange={(event) => selectSeparator(event.currentTarget.value)}
          >
            {#each SEPARATORS as { value, label } (value)}
              <option {value}>{label}</option>
            {/each}
            <option value={CUSTOM}>Custom…</option>
          </select>
        </label>
      </div>
      {#if customSeparator}
        <input
          type="text"
          value={appState.separator}
          oninput={(event) => updateState({ separator: event.currentTarget.value })}
          aria-label="Custom separator"
          autocomplete="off"
          spellcheck="false"
          class="w-16"
        />
      {/if}
      <label class="flex items-center gap-1.5">
        Quotes
        <select
          value={appState.quote}
          onchange={(event) => updateState({ quote: event.currentTarget.value as Quote })}
        >
          {#each QUOTES as { value, label } (value)}
            <option {value}>{label}</option>
          {/each}
        </select>
      </label>
      <label class="flex items-center gap-1.5">
        <input
          type="checkbox"
          checked={appState.dedupe}
          onchange={(event) => updateState({ dedupe: event.currentTarget.checked })}
        />
        Remove duplicates
      </label>
      <label class="flex items-center gap-1.5">
        Sort
        <select
          value={appState.sort}
          onchange={(event) => updateState({ sort: event.currentTarget.value as Sort })}
        >
          {#each SORTS as { value, label } (value)}
            <option {value}>{label}</option>
          {/each}
        </select>
      </label>
    </fieldset>
    <div class="flex min-h-6 shrink-0 items-center">
      <button type="button" onclick={copyOutput} disabled={!output} class="primary min-w-24">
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
    class="min-h-0 w-full basis-0 resize-none overscroll-none bg-(--pane) px-2.5 py-2 font-mono leading-relaxed outline-none placeholder:text-(--secondary-label)"
    style:flex-grow={100 - split}
  ></textarea>

  <footer
    class="flex h-6 shrink-0 items-center border-t border-(--separator) px-3 text-[11px] tabular-nums text-(--secondary-label)"
  >
    <span aria-live="polite">{dropFailed ? 'File is too large or not UTF-8 text' : countLabel}</span>
  </footer>

  <span class="sr-only" role="status" aria-live="polite">
    {feedback === 'copied'
      ? 'Output copied to clipboard'
      : feedback === 'failed'
        ? 'Copy failed'
        : ''}
  </span>
</main>
