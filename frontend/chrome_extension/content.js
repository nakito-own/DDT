/**
 * Page ↔ extension bridge via window.postMessage.
 * Flutter web cannot call chrome.runtime directly.
 */

(() => {
  const CHANNEL = 'ddt-owa-ext';
  if (globalThis.__ddtOwaExtBridgeInstalled) {
    window.postMessage(
      {
        channel: CHANNEL,
        direction: 'event',
        type: 'ready',
        payload: { available: true },
      },
      '*',
    );
    return;
  }
  globalThis.__ddtOwaExtBridgeInstalled = true;

  window.addEventListener('message', (event) => {
    if (event.source !== window) return;
    const data = event.data;
    if (!data || data.channel !== CHANNEL || data.direction !== 'request') {
      return;
    }
    if (typeof data.id !== 'string' || typeof data.type !== 'string') {
      return;
    }

    chrome.runtime.sendMessage(
      {
        channel: CHANNEL,
        type: data.type,
        payload: data.payload || {},
      },
      (response) => {
        const runtimeError = chrome.runtime.lastError;
        if (runtimeError) {
          window.postMessage(
            {
              channel: CHANNEL,
              direction: 'response',
              id: data.id,
              ok: false,
              error: runtimeError.message || 'Расширение недоступно',
            },
            '*',
          );
          return;
        }
        window.postMessage(
          {
            channel: CHANNEL,
            direction: 'response',
            id: data.id,
            ok: Boolean(response && response.ok),
            payload: response && response.payload,
            error: response && response.error,
          },
          '*',
        );
      },
    );
  });

  window.postMessage(
    {
      channel: CHANNEL,
      direction: 'event',
      type: 'ready',
      payload: { available: true },
    },
    '*',
  );
})();
