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
  "widgets": [                    // кнопки слева направо
    { "type": "battery", "fields": ["percent", "time"] },   // что показывать при нажатии
    { "type": "systemMonitor", "metrics": ["cpu", "gpu"] }, // какие графики
    { "type": "claude", "command": "claude" },   // "" — только открыть Terminal
    { "type": "screenshot", "mode": "file" }     // или "clipboard"
  ]
}
```

Выключить кнопку: удалить строку или добавить `"enabled": false`.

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
    ChargingAnimationView.swift         — анимация зарядки на весь Touch Bar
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
