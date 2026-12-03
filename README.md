# TachBar

Своя глобальная панель для Touch Bar: видна поверх любых приложений. Swift + AppKit.

## Запуск

```bash
scripts/run.sh          # собрать debug-версию и перезапустить
scripts/build.sh        # собрать release в build/TachBar.app
```

Логи: `log stream --predicate 'process == "TachBar"'`

## Структура

```
Package.swift
Resources/Info.plist                    — настройки бандла (без иконки в Dock)
Sources/TouchBarPrivate/                — Obj-C обёртка над приватным API Touch Bar
Sources/TachBar/
  main.swift                            — точка входа
  AppDelegate.swift                     — список виджетов и меню в строке меню
  TouchBarController.swift              — показ панели и кнопка в Control Strip
  Widgets/
    Widget.swift                        — протокол виджета
    BatteryInfo.swift                   — чтение данных батареи из IOKit
    BatteryWidget.swift                 — батарея: %, Вт батареи, Вт Мака, время
    SystemStats.swift                   — чтение нагрузки CPU, ОЗУ, GPU
    SystemMonitorWidget.swift           — CPU/ОЗУ/GPU, по нажатию графики
    ClaudeLauncherWidget.swift          — иконка Claude: Terminal + claude в папке из Finder
    GraphView.swift                     — маленький график
    TapCardView.swift                   — «кнопка», внутрь которой можно класть любые view
scripts/                                — сборка и запуск
```

## Как добавить виджет

1. Создай класс в `Sources/TachBar/Widgets/`, реализуй протокол `Widget`
   (`identifier` + `makeItem()`).
2. Добавь его в массив `widgets` в `AppDelegate.swift`.
3. `scripts/run.sh`.

Панель на всю ширину Touch Bar: `hideControlStrip: true` в `AppDelegate.swift`.
