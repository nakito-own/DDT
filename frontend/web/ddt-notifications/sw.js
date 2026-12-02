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

async function openFromNotification(data) {
  const payload = {
    source: MESSAGE_SOURCE,
    notification: data,
  };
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
      return;
    }
  }
  if (data.launchUrl && self.clients.openWindow) {
    await self.clients.openWindow(data.launchUrl);
  }
}
