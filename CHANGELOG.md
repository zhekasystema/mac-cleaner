# Changelog · Журнал изменений

## 2.1.0 (2026-12-26)

**Русский**
- Исправлено: настройки VPN с чужим bundle id (например, список серверов AmneziaVPN) считались остатком удаленной программы и отмечались как «безопасно».
- Защита групп программ: VPN и прокси, менеджеры паролей, Termius (кроме кэша), ключи `~/.ssh`, `~/.gnupg`, `~/.aws`, `~/.kube`, связка ключей. Защищенное видно строкой «не трогать» с причиной.
- Остатки удаленных программ: «безопасно» только кэши и логи. Настройки, cookies и WebKit всегда «проверьте».
- Запущенные программы не отмечаются. Кнопка группы отмечает только безопасное.
- Новый раздел «Куда ушло место»: крупные папки, что выросло с прошлой проверки, сверка с занятым местом. Только просмотр.
- Временные файлы: сборки Remotion, старые временные папки, черновики сессий Claude, которые не менялись 7 дней.
- Кэши внутри программ (`Application Support/*/Cache`, `Code Cache`, `GPUCache`), модели Ollama.
- Poetry: чистятся только `cache` и `artifacts`, окружения `virtualenvs` защищены.
- Интерфейс: поиск и фильтр, компактные строки, полоса диска по разделам, отдельный список «проверьте» в подтверждении, «Открыть Корзину» и «Вернуть последнее удаление».

**English**
- Fixed: VPN settings with a mismatched bundle id (e.g. the AmneziaVPN server list) were treated as leftovers of a removed app and preselected as safe.
- Protected app groups: VPN and proxy clients, password managers, Termius (except its cache), `~/.ssh`, `~/.gnupg`, `~/.aws`, `~/.kube`, the keychain. Protected items are shown as "never touch" with a reason.
- Leftovers: only caches and logs are "safe". Preferences, cookies and WebKit data are always "check".
- Running apps are never preselected. The group button selects safe items only.
- New "Where the space went" section: large folders, growth since the last scan, reconciliation with used space. View only.
- Temporary files: Remotion bundles, old temp folders, Claude session scratchpads untouched for 7 days.
- In-app caches (`Application Support/*/Cache`, `Code Cache`, `GPUCache`), Ollama models.
- Poetry: only `cache` and `artifacts` are cleaned, `virtualenvs` are protected.
- UI: search and filter, compact rows, segmented disk bar, separate "check" list in the confirmation, "Open Trash" and "Undo last removal".

## 2.0.0 — 2026-12-08

**Русский**
- Нативная программа на SwiftUI с разделами: Обзор, Программы, Кэши, Загрузки, Разработка, Большие и старые, Автозапуск.
- Подсказки по программам: что лежит в данных и как почистить, не удаляя программу.
- Забытые данные: старые сборки Telegram (с вариантом «только медиа»), модели ИИ Chromium-браузеров, давно не открывавшиеся профили, скачанные обновления, старые профили Dolphin Anty.
- Карта больших папок `data-map.json` для поиска новых кандидатов.
- Запретный список (криптокошельки, CryptoPro, виртуальные машины Claude) и свой список `never-touch.txt`.
- Удаление только в Корзину; суммы без двойного счета; универсальная сборка (arm64 + x86_64).

**English**
- Native SwiftUI app with sections: Overview, Apps, Caches, Downloads, Developer, Large & old, Login items.
- Per-app tips: what's inside the data and how to clean it without removing the app.
- Forgotten data: old Telegram builds (with a "media only" option), Chromium on-device AI models, long-unused profiles, downloaded updates, old Dolphin Anty profiles.
- Large-folder map `data-map.json` for finding new candidates.
- Protected list (crypto wallets, CryptoPro, Claude VMs) plus your own `never-touch.txt`.
- Trash-only removal; totals without double counting; universal build (arm64 + x86_64).
