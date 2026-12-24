# Ctatyc OWA Bridge (Chrome)

Расширение ходит в `owa.mos.ru` с IP пользователя: логин через форму DDT и
вызовы `service.svc` без прокси на VPS.

Стабильный ID (из поля `key` в manifest): `ccplebnlecmcdfdiidnlndhffjmeepfc`.
Страница Ctatyc пишет в расширение через `chrome.runtime.sendMessage` —
проверка после установки **не требует** перезагрузки вкладки (если открыт
`localhost` / `127.0.0.1` / `https`).

## Установка

Расширение не опубликовано в Chrome Web Store. Варианты:

### Из приложения

На экране входа Ctatyc → «Установить OWA Bridge» скачивает
`web/owa-bridge.zip`. Дальше:

1. Распакуйте архив
2. `chrome://extensions` → «Режим разработчика»
3. Удалите старую версию Ctatyc OWA Bridge, если была
4. «Загрузить распакованное» → папка `chrome_extension`
5. На экране входа нажмите «Проверить»

### Из репозитория

1. Откройте `chrome://extensions`
2. Включите «Режим разработчика»
3. «Загрузить распакованное расширение» → эта папка
   `frontend/chrome_extension`

После правок расширения обновите zip для веб-раздачи:

```bash
cd frontend && zip -r web/owa-bridge.zip chrome_extension -x "*.DS_Store" -x "*.pem"
```

## Как работает

1. На странице Ctatyc content script принимает `postMessage`
2. Background делает forms-login на OWA и хранит cookie / canary
3. Flutter web шлёт JSON actions в расширение вместо `/api/owa/service`
4. Начиная с протокола 2 расширение — универсальный туннель к
   `https://owa.mos.ru/owa/*`: новые `service.svc` actions и GET-методы
   добавляются во frontend и не требуют новой версии расширения

Backend по-прежнему выдаёт session token для задач и аналитики
(`auth_mode=client_owa`), но не проверяет пароль через EWS с VPS.

## Ограничения

- Нужен Chrome (или совместимый Chromium)
- Домен приложения должен попадать под `content_scripts.matches`
  (localhost и любой `https://` по умолчанию)
- Для сессии `client_owa` почта и календарь уведомляют сами себя:
  приложение опрашивает `service.svc` через это расширение. Задачи по-прежнему
  приходят с сервера по WebSocket
