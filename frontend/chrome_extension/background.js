/**
 * OWA bridge for the Ctatyc web app.
 * Login and OWA HTTP leave the browser, not the VPS.
 *
 * Protocol 2 is a generic tunnel to https://owa.mos.ru/owa/*.
 * New frontend releases add service.svc actions and GET endpoints
 * without changing this extension.
 */

const OWA_HOST = 'owa.mos.ru';
const OWA_ORIGIN = `https://${OWA_HOST}`;
const HEADER_PAYLOAD_LIMIT = 6000;
const VERSION = '2.0.0';
const PROTOCOL = 2;
const ACTION_NAME = /^[A-Za-z][A-Za-z0-9]{0,63}$/;
const MAX_BODY_CHARS = 40 * 1024 * 1024;

/** @type {{ email: string, username: string, canary: string | null } | null} */
let session = null;

chrome.runtime.onInstalled.addListener(() => {
  injectContentScripts();
});

chrome.runtime.onStartup.addListener(() => {
  injectContentScripts();
});

async function injectContentScripts() {
  let tabs = [];
  try {
    tabs = await chrome.tabs.query({});
  } catch (_) {
    return;
  }
  await Promise.all(
    tabs.map(async (tab) => {
      if (!tab.id || !tab.url) return;
      if (!/^https?:\/\//i.test(tab.url)) return;
      try {
        await chrome.scripting.executeScript({
          target: { tabId: tab.id },
          files: ['content.js'],
        });
      } catch (_) {
        // Restricted pages (chrome://, Web Store, etc.) cannot be injected.
      }
    }),
  );
}

function attachMessageHandler(message, sendResponse) {
  if (!message || message.channel !== 'ddt-owa-ext') {
    return false;
  }
  handleMessage(message)
    .then((payload) => sendResponse({ ok: true, payload }))
    .catch((error) =>
      sendResponse({
        ok: false,
        error: error instanceof Error ? error.message : String(error),
      }),
    );
  return true;
}

chrome.runtime.onMessage.addListener((message, _sender, sendResponse) =>
  attachMessageHandler(message, sendResponse),
);

chrome.runtime.onMessageExternal.addListener((message, _sender, sendResponse) =>
  attachMessageHandler(message, sendResponse),
);

async function handleMessage(message) {
  switch (message.type) {
    case 'ping':
      return {
        available: true,
        version: VERSION,
        protocol: PROTOCOL,
        capabilities: ['login', 'logout', 'service', 'http', 'photo'],
        signedIn: Boolean(session?.canary || (await readCanary())),
      };
    case 'login':
      return login(message.payload || {});
    case 'service':
      return callService(message.payload || {});
    case 'http':
      return owaHttp(message.payload || {});
    case 'photo':
      return fetchPersonaPhoto(message.payload || {});
    case 'logout':
      session = null;
      return { signedIn: false };
    default:
      throw new Error(`Unknown bridge type: ${message.type}`);
  }
}

async function login(payload) {
  const username = String(payload.username || '').trim();
  const password = String(payload.password || '');
  const email = String(payload.email || '').trim();
  if (!username || !password) {
    throw new Error('Нужны логин и пароль');
  }

  let signedIn = await formsLogin(username, password);
  if (!signedIn && email && email !== username) {
    signedIn = await formsLogin(email, password);
  }
  if (!signedIn) {
    throw new Error('OWA не принял учётные данные');
  }

  let canary = await readCanary();
  if (!canary) {
    await fetch(`${OWA_ORIGIN}/owa/`, {
      method: 'GET',
      credentials: 'include',
      redirect: 'follow',
    });
    canary = await readCanary();
  }

  session = {
    email: email || username,
    username,
    canary,
  };

  return {
    signedIn: true,
    hasCanary: Boolean(canary),
    email: session.email,
  };
}

async function formsLogin(username, password) {
  const logonUrl =
    `${OWA_ORIGIN}/owa/auth/logon.aspx` +
    `?replaceCurrent=1&url=${encodeURIComponent(`${OWA_ORIGIN}/owa/`)}`;

  await fetch(logonUrl, {
    method: 'GET',
    credentials: 'include',
    redirect: 'follow',
    headers: browserHeaders(),
  });

  const body = new URLSearchParams({
    destination: `${OWA_ORIGIN}/owa/`,
    flags: '4',
    forcedownlevel: '0',
    username,
    password,
    passwordText: '',
    isUtf8: '1',
  });

  const response = await fetch(`${OWA_ORIGIN}/owa/auth.owa`, {
    method: 'POST',
    credentials: 'include',
    redirect: 'follow',
    headers: {
      ...browserHeaders(),
      'Content-Type': 'application/x-www-form-urlencoded',
    },
    body: body.toString(),
  });

  return owaSignedIn(response);
}

async function owaSignedIn(response) {
  const canary = await readCanary();
  if (canary) return true;

  const names = await cookieNames();
  if (
    names.has('cadata') ||
    names.has('x-backendcookie') ||
    names.has('x-owa-canary')
  ) {
    return true;
  }

  const url = (response.url || '').toLowerCase();
  return !url.includes('logon.aspx') && response.status < 400;
}

async function cookieNames() {
  const cookies = await chrome.cookies.getAll({ domain: OWA_HOST });
  return new Set(cookies.map((item) => item.name.toLowerCase()));
}

async function readCanary() {
  const direct = await chrome.cookies.get({
    url: `${OWA_ORIGIN}/owa/`,
    name: 'X-OWA-CANARY',
  });
  if (direct?.value) return direct.value;

  const cookies = await chrome.cookies.getAll({ domain: OWA_HOST });
  const match = cookies.find(
    (item) => item.name.toLowerCase() === 'x-owa-canary',
  );
  return match?.value || null;
}

async function callService(payload) {
  const action = String(payload.action || '').trim();
  if (!ACTION_NAME.test(action)) {
    throw new Error(`Unsupported OWA action: ${action}`);
  }

  const rawBody =
    typeof payload.body === 'string'
      ? payload.body
      : JSON.stringify(payload.body ?? {});
  if (rawBody.length > MAX_BODY_CHARS) {
    throw new Error('OWA request is too large');
  }

  const result = await owaHttp({
    method: 'POST',
    path: `/owa/service.svc?action=${encodeURIComponent(action)}`,
    action,
    body: rawBody,
    responseType: 'text',
  });

  if (result.status === 401 || result.status === 440) {
    throw new Error('OWA не принял сессию. Войдите снова.');
  }
  if (result.status < 200 || result.status >= 300) {
    const text = String(result.body || '');
    const detail =
      text && !text.trim().startsWith('<')
        ? text.trim().slice(0, 300)
        : `OWA вернул HTTP ${result.status}`;
    throw new Error(detail);
  }

  return {
    status: result.status,
    contentType: result.contentType || 'application/json',
    body: result.body || '{}',
  };
}

async function fetchPersonaPhoto(payload) {
  const email = String(payload.email || '').trim();
  const personId = String(payload.personId || '').trim();
  const adObjectId = String(payload.adObjectId || '').trim();
  const size = String(payload.size || 'HR96x96').trim() || 'HR96x96';
  if (!email && !personId) {
    throw new Error('Нужен email или идентификатор контакта');
  }

  const params = new URLSearchParams({ UA: '0', size });
  if (email) params.set('email', email);
  if (personId) params.set('personId', personId);
  if (adObjectId) params.set('adObjectId', adObjectId);

  const result = await owaHttp({
    method: 'GET',
    path: `/owa/service.svc/s/GetPersonaPhoto?${params.toString()}`,
    responseType: 'base64',
  });
  const raw = String(result.base64 || '');
  if (!raw) {
    return { contentType: '', base64: '', empty: true };
  }
  const bytes = Uint8Array.from(atob(raw), (char) => char.charCodeAt(0));
  if (bytes.length <= 64) {
    return { contentType: '', base64: '', empty: true };
  }
  return {
    contentType: result.contentType || 'image/jpeg',
    base64: raw,
    empty: false,
  };
}

async function owaHttp(payload) {
  const method = String(payload.method || 'GET').toUpperCase();
  if (method !== 'GET' && method !== 'POST') {
    throw new Error('OWA Bridge принимает только GET и POST');
  }

  const path = normalizeOwaPath(payload.path);
  const action = String(payload.action || '').trim();
  if (action && !ACTION_NAME.test(action)) {
    throw new Error(`Unsupported OWA action: ${action}`);
  }

  const rawBody =
    typeof payload.body === 'string'
      ? payload.body
      : payload.body == null
        ? ''
        : JSON.stringify(payload.body);
  if (rawBody.length > MAX_BODY_CHARS) {
    throw new Error('OWA request is too large');
  }

  let canary = session?.canary || (await readCanary());
  let response = await sendOwa(method, path, action, rawBody, canary);
  if (response.status === 401 || response.status === 440) {
    canary = await readCanary();
    response = await sendOwa(method, path, action, rawBody, canary);
  }

  if (session) {
    session.canary = (await readCanary()) || session.canary;
  }

  const contentType = response.headers.get('Content-Type') || '';
  const responseType = String(payload.responseType || 'text');
  if (responseType === 'base64') {
    const buffer = await response.arrayBuffer();
    const bytes = new Uint8Array(buffer);
    return {
      status: response.status,
      contentType,
      base64: bytesToBase64(bytes),
      empty: bytes.length === 0,
    };
  }

  return {
    status: response.status,
    contentType: contentType || 'application/json',
    body: (await response.text()) || '',
  };
}

async function sendOwa(method, path, action, rawBody, canary) {
  const headers = {
    ...browserHeaders(),
    'X-Requested-With': 'XMLHttpRequest',
  };
  if (session?.email) {
    headers['X-AnchorMailbox'] = session.email;
  }
  if (canary) {
    headers['X-OWA-CANARY'] = canary;
  }

  let body;
  if (method === 'POST') {
    headers['Content-Type'] = 'application/json; charset=UTF-8';
    if (action) {
      headers.Action = action;
      headers['X-OWA-ActionName'] = action;
    }
    const bytes = new TextEncoder().encode(rawBody);
    body = rawBody;
    if (
      action &&
      action !== 'CreateAttachment' &&
      bytes.length <= HEADER_PAYLOAD_LIMIT
    ) {
      headers['X-OWA-UrlPostData'] = encodeURIComponent(rawBody);
      body = '';
    }
  }

  return fetch(`${OWA_ORIGIN}${path}`, {
    method,
    credentials: 'include',
    redirect: 'follow',
    headers,
    body: method === 'POST' ? body : undefined,
  });
}

function normalizeOwaPath(path) {
  const raw = String(path || '').trim();
  if (!raw.startsWith('/owa/')) {
    throw new Error('OWA Bridge ходит только в /owa/');
  }
  if (raw.includes('://') || raw.includes('\\') || raw.includes('..')) {
    throw new Error('Некорректный путь OWA');
  }
  return raw;
}

function bytesToBase64(bytes) {
  let binary = '';
  const chunk = 0x8000;
  for (let i = 0; i < bytes.length; i += chunk) {
    binary += String.fromCharCode(...bytes.subarray(i, i + chunk));
  }
  return btoa(binary);
}

function browserHeaders() {
  return {
    'User-Agent':
      'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) ' +
      'AppleWebKit/537.36 (KHTML, like Gecko) ' +
      'Chrome/120.0.0.0 Safari/537.36',
  };
}
