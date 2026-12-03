# TachBar

Своя глобальная панель для Touch Bar: видна поверх любых приложений. Swift + AppKit.

## Запуск

```bash
scripts/run.sh          # собрать, установить в ~/Applications и перезапустить
scripts/build.sh        # только собрать build/TachBar.app
```

## Настройки

**Окно настроек:** иконка TachBar в строке меню → «Настройки…» (⌘,) или двойной клик по TachBar.app.
Там живой предпросмотр Touch Bar, список кнопок (перетаскивание, вкл/выкл, «+»/«−»)
и инспектор с опциями выбранной кнопки. Всё сохраняется в JSON ниже и применяется сразу.

Файл `~/.config/tachbar/config.json` (создаётся при первом запуске; меню TachBar → «Открыть настройки…»).
Сохранил файл — панель обновилась сама.

```json
{
  "launchAtLogin": true,          // запуск при входе в систему
  "hideControlStrip": false,      // true — панель на всю ширину Touch Bar
  "chargingAnimation": true,      // анимация при подключении зарядки (до касания Touch Bar)
  "lowBatteryAnimation": true,    // красная анимация при низком заряде
  "lowBatteryThreshold": 10,      // порог низкого заряда, %
  "claudeStatus": true,           // «Claude готов / ждёт разрешения / задал вопрос» на Touch Bar
  "claudeSkipWhenFocused": true,  // не показывать «готов», если окно с Claude уже перед глазами
  "widgets": [                    // кнопки слева направо
    { "type": "battery", "fields": ["percent", "time"] },   // что показывать при нажатии
    { "type": "systemMonitor", "metrics": ["cpu", "gpu"] }, // какие графики
    { "type": "claude", "command": "claude" },   // "" — только открыть Terminal
    { "type": "claudeUsage" },                    // лимиты Claude: сессия (5 ч) и неделя
    { "type": "screenshot", "mode": "file" }     // или "clipboard"
  ]
}
```

Выключить кнопку: удалить строку или добавить `"enabled": false`.

### Папки

`{ "type": "group", "id": "…", "title": "Инструменты", "symbol": "folder.fill", "color": "indigo", "showTitle": true, "items": [ …кнопки… ] }`
На Touch Bar папка открывается своей панелью с кнопкой «‹ назад». В окне настроек: «+» → «Папка».

### Свои кнопки

В окне настроек: «+» → «Своя кнопка» (пустая или по шаблону). Таких кнопок может быть сколько угодно.
В JSON это выглядит так:

```json
{ "type": "custom", "id": "любой-уникальный-id",
  "title": "Мой IP", "symbol": "network", "color": "teal", "showTitle": false,
  "action": "output", "value": "ipconfig getifaddr en0" }
```

- `symbol` — имя SF Symbol (`star.fill`, `globe`, …) или эмодзи (`🚀`)
- `color` — gray, blue, indigo, purple, pink, red, orange, yellow, green, teal
- `action`:
  - `shell` — выполнить команду в фоне (zsh, PATH как в Terminal)
  - `terminal` — открыть Terminal с командой (`"inFinderFolder": true` — в папке из Finder)
  - `app` — открыть приложение (`value` — путь к .app)
  - `open` — открыть ссылку, файл или папку
  - `applescript` — выполнить AppleScript
  - `output` — по нажатию показать на кнопке первую строку результата команды
(Комментарии `//` здесь только для пояснения — в самом файле их быть не должно.)

Логи: `log stream --predicate 'process == "TachBar"'`

## Структура

```
Package.swift
Resources/Info.plist                    — настройки бандла (без иконки в Dock)
Sources/TouchBarPrivate/                — Obj-C обёртка над приватным API Touch Bar
Sources/TachBar/
  main.swift                            — точка входа
  AppDelegate.swift                     — загрузка настроек, автозапуск, меню
  Config.swift                          — config.json и WidgetFactory (тип → виджет)
  Settings/                             — окно настроек на SwiftUI
  Claude/                               — хуки, статус на Touch Bar, лимиты (status line)
  TouchBarController.swift              — показ панели и кнопка в Control Strip
  Widgets/
    Widget.swift                        — протокол виджета
    BatteryInfo.swift                   — чтение данных батареи из IOKit
    BatteryWidget.swift                 — батарея: %, Вт батареи, Вт Мака, время
    SystemStats.swift                   — чтение нагрузки CPU, ОЗУ, GPU
    SystemMonitorWidget.swift           — CPU/ОЗУ/GPU, по нажатию графики
    ScreenshotWidget.swift              — скриншот области
    CustomButtonWidget.swift            — своя кнопка (название, иконка, цвет, действие)
    MacActions.swift                    — общие действия: Terminal, Finder, shell, AppleScript
    ChargingAnimationView.swift         — анимация зарядки и низкого заряда на весь Touch Bar
    ClaudeUsageWidget.swift             — лимиты Claude: сессия и неделя
    GroupWidget.swift                   — кнопка-папка
    PowerWatcher.swift                  — событие «зарядку подключили/отключили»
    ClaudeLauncherWidget.swift          — иконка Claude: Terminal + claude в папке из Finder
    GraphView.swift                     — маленький график
    TapCardView.swift                   — «кнопка», внутрь которой можно класть любые view
scripts/                                — сборка и запуск
```

## Как добавить виджет

1. Создай класс в `Sources/TachBar/Widgets/`, реализуй протокол `Widget`
   (`identifier` + `makeItem()`).
2. Добавь его тип в `WidgetFactory` в `Config.swift`.
3. `scripts/run.sh`, потом добавь `{ "type": "…" }` в config.json.

## Claude Code

**Статус на Touch Bar.** Хуки Claude Code вызывают `TachBar --claude-hook done|permission|question|clear`.
Хук передаёт событие запущенному TachBar (DistributedNotificationCenter) и сразу выходит (~10 мс).
- «Claude готов» — коралловая полоса; «ждёт разрешения» — янтарная (показывается всегда); «задал вопрос» — синяя.
- Нажал на полосу — открылась вкладка Terminal с этой сессией (по tty); «Скрыть» — просто убрать.
- Ответил Claude — полоса уходит сама.

**Лимиты.** Claude Code передаёт `rate_limits` (окна 5 часов и 7 дней) только в status line.
TachBar ставит обёртку `~/.config/tachbar/claude-statusline.sh`: она сохраняет проценты и время сброса
в `~/.config/tachbar/claude-usage.json` и передаёт status line дальше прежней команде
(сохранена в `~/.config/tachbar/statusline-original.sh`).

Подключение и отключение — в настройках («Общие» → «Claude Code») или из терминала:

```bash
~/Applications/TachBar.app/Contents/MacOS/TachBar --install-claude-hooks
~/Applications/TachBar.app/Contents/MacOS/TachBar --uninstall-claude-hooks
~/Applications/TachBar.app/Contents/MacOS/TachBar --install-claude-statusline
~/Applications/TachBar.app/Contents/MacOS/TachBar --uninstall-claude-statusline   # вернуть прежнюю status line
```

Чужие хуки и настройки не трогаются. Перед первым изменением сохраняется копия `~/.claude/settings.json.tachbar-backup`.

## Отладка

Логи: `/usr/bin/log show --last 5m --predicate 'subsystem == "local.tachbar"'`
(именно `/usr/bin/log` — в zsh `log` это встроенная команда).

Debug-сборка (`scripts/build.sh debug`) умеет делать снимки: `--snapshot`, `--snapshot-charging`,
`--snapshot-overlays`, `--snapshot-usage`, `--snapshot-group`, `--snapshot-inspector`,
и демо на настоящем Touch Bar: `--charging-demo`, `--group-demo`.

## VS Code

Действие `"action": "vscode"` выполняет **встроенную команду VS Code** по названию из палитры (⌘⇧P):
`"Git: Pull"`, `"Git: Push"`, `"Git: Commit"`, `"View: Show Source Control"`…
Кнопки с действием `terminal` (и кнопка Claude), нажатые когда впереди VS Code, выполняются
во **встроенном терминале VS Code** («Terminal: Create New Terminal» + команда), а не в отдельном Terminal.
TachBar нажимает ⌘⇧P / вставку / Enter за тебя, поэтому нужен «Универсальный доступ» (macOS спросит один раз).
Текст вставляется через буфер обмена (не зависит от раскладки), потом буфер восстанавливается.

## Кнопки только для некоторых приложений

У любой кнопки или папки можно задать `"apps": ["com.microsoft.VSCode"]` (или в настройках —
«Показывать только в приложениях»). Пример: папка **Git** видна только когда впереди VS Code.
Команды с `"inFinderFolder": true` выполняются в папке проекта: если впереди VS Code — в его проекте,
иначе — в папке из Finder.
