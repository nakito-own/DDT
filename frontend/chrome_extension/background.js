/**
 * OWA bridge for the Ctatyc web app.
 * Login and service.svc calls leave the browser, not the VPS.
 */

const OWA_HOST = 'owa.mos.ru';
const OWA_ORIGIN = `https://${OWA_HOST}`;
const HEADER_PAYLOAD_LIMIT = 6000;
const VERSION = '1.1.0';

const ALLOWED_ACTIONS = new Set([
  'ApplyConversationAction',
  'CreateAttachment',
  'CreateItem',
  'EndSearchSession',
  'ExecuteSearch',
  'FindConversation',
  'FindFolder',
  'FindItem',
  'FindPeople',
  'GetAttachment',
  'GetCalendarFolderConfiguration',
  'GetCalendarFolders',
  'GetCalendarView',
  'GetConversationItems',
  'GetFolder',
  'GetItem',
  'GetSearchSuggestions',
  'GetUserAvailabilityInternal',
  'MoveItem',
  'SendItem',
  'StartSearchSession',
  'UpdateItem',
]);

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

// Content-script bridge (needs injection / page reload).
chrome.runtime.onMessage.addListener((message, _sender, sendResponse) =>
  attachMessageHandler(message, sendResponse),
);

// Direct page → extension (works without reload after install).
chrome.runtime.onMessageExternal.addListener((message, _sender, sendResponse) =>
  attachMessageHandler(message, sendResponse),
);

async function handleMessage(message) {
  switch (message.type) {
    case 'ping':
      return {
        available: true,
        version: VERSION,
        signedIn: Boolean(session?.canary || (await readCanary())),
      };
    case 'login':
      return login(message.payload || {});
    case 'service':
      return callService(message.payload || {});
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
  if (!ALLOWED_ACTIONS.has(action)) {
    throw new Error(`Unsupported OWA action: ${action}`);
  }

  const rawBody =
    typeof payload.body === 'string'
      ? payload.body
      : JSON.stringify(payload.body ?? {});
  const bytes = new TextEncoder().encode(rawBody);

  let canary = session?.canary || (await readCanary());
  let response = await postService(action, rawBody, bytes.length, canary);

  if (response.status === 401 || response.status === 440) {
    canary = await readCanary();
    response = await postService(action, rawBody, bytes.length, canary);
  }

  const text = await response.text();
  if (session) {
    session.canary = (await readCanary()) || session.canary;
  }

  if (response.status === 401 || response.status === 440) {
    throw new Error('OWA не принял сессию. Войдите снова.');
  }
  if (response.status < 200 || response.status >= 300) {
    const detail =
      text && !text.trim().startsWith('<')
        ? text.trim().slice(0, 300)
        : `OWA вернул HTTP ${response.status}`;
    throw new Error(detail);
  }

  return {
    status: response.status,
    contentType: response.headers.get('Content-Type') || 'application/json',
    body: text || '{}',
  };
}

async function postService(action, rawBody, byteLength, canary) {
  const headers = {
    ...browserHeaders(),
    'Content-Type': 'application/json; charset=UTF-8',
    Action: action,
    'X-OWA-ActionName': action,
    'X-Requested-With': 'XMLHttpRequest',
  };
  if (session?.email) {
    headers['X-AnchorMailbox'] = session.email;
  }
  if (canary) {
    headers['X-OWA-CANARY'] = canary;
  }

  let body = rawBody;
  if (action !== 'CreateAttachment' && byteLength <= HEADER_PAYLOAD_LIMIT) {
    headers['X-OWA-UrlPostData'] = encodeURIComponent(rawBody);
    body = '';
  }

  return fetch(
    `${OWA_ORIGIN}/owa/service.svc?action=${encodeURIComponent(action)}`,
    {
      method: 'POST',
      credentials: 'include',
      redirect: 'follow',
      headers,
      body,
    },
  );
}

function browserHeaders() {
  return {
    'User-Agent':
      'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) ' +
      'AppleWebKit/537.36 (KHTML, like Gecko) ' +
      'Chrome/120.0.0.0 Safari/537.36',
  };
}
