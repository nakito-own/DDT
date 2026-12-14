// Persistent notifications for Ctatyc.
// Scoped to /ddt-notifications/ so it does not replace Flutter's caching worker.
// showNotification() on this registration still reaches the OS notification center
// when the page is in the background.

const MESSAGE_SOURCE = 'ddt-notification';

self.addEventListener('install', (event) => {
  event.waitUntil(self.skipWaiting());
});

self.addEventListener('activate', (event) => {
  event.waitUntil(self.clients.claim());
});

self.addEventListener('notificationclick', (event) => {
  const notification = event.notification;
  const data = notification.data || {};
  notification.close();
  if (event.action === 'dismiss') return;
  event.waitUntil(openFromNotification(data));
});

// The worker is registered under /ddt-notifications/, so matchAll cannot see
// the app window. A broadcast reaches every open tab on this origin; the
// visible tab acknowledges and navigates. A new window is only a fallback.
async function openFromNotification(data) {
  const payload = {
    source: MESSAGE_SOURCE,
    notification: data,
  };
  if (await focusExistingClient(payload)) return;
  if (await deliverToOpenPage(payload)) return;
  if (data.launchUrl && self.clients.openWindow) {
    await self.clients.openWindow(data.launchUrl);
  }
}

async function focusExistingClient(payload) {
  const windows = await self.clients.matchAll({
    type: 'window',
    includeUncontrolled: true,
  });
  const origin = self.location.origin;
  for (const client of windows) {
    if (!client.url || !client.url.startsWith(origin)) continue;
    if (client.url.includes('/ddt-notifications/')) continue;
    client.postMessage(payload);
    if ('focus' in client) {
      await client.focus();
      return true;
    }
  }
  return false;
}

function deliverToOpenPage(payload) {
  return new Promise((resolve) => {
    let channel;
    try {
      channel = new BroadcastChannel(MESSAGE_SOURCE);
    } catch (error) {
      resolve(false);
      return;
    }
    const timer = setTimeout(() => {
      channel.close();
      resolve(false);
    }, 400);
    channel.onmessage = (event) => {
      const message = event.data;
      if (!message || message.source !== MESSAGE_SOURCE || message.ack !== true) {
        return;
      }
      clearTimeout(timer);
      channel.close();
      resolve(true);
    };
    channel.postMessage(payload);
  });
}
