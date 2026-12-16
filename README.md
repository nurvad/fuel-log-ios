# Топливо (FuelLog) для iOS

Журнал заправок и учёта расхода топлива. iOS-версия приложения
[fuel-log-apk](https://github.com/nurvad/fuel-log-apk): тот же веб-слой
(`index.html`, `styles.css`, `js/*`) в оболочке `WKWebView`.

## Статус

Этап 2 — скелет проекта: WKWebView-оболочка, сборка без подписи в CI на
`macos-latest`. iOS-мосты (файлы, уведомления, тема, голос, виджеты),
подпись и распространение — следующие этапы.

## Структура

```
project.yml                 спецификация XcodeGen (FuelLog.xcodeproj генерируется в CI)
FuelLog/
  App/                      AppDelegate, SceneDelegate, Info.plist
  Controllers/              WebViewController (WKWebView)
  Support/Assets.xcassets/  иконка приложения, акцентный цвет
  Web/                      веб-слой из fuel-log-apk (копия)
.github/workflows/
  build-ios.yml             xcodegen + xcodebuild под симулятор (без подписи)
```

## Сборка

Локально нужен macOS + Xcode, но для CI достаточно GitHub Actions:

```bash
xcodegen generate
xcodebuild -project FuelLog.xcodeproj -scheme FuelLog \
  -destination 'generic/platform=iOS Simulator' \
  CODE_SIGNING_ALLOWED=NO build
```

Bundle ID: `ru.multitool.fuellog.ios`. Минимальная версия iOS: 16.0.

## Веб-слой

`FuelLog/Web` — копия веб-слоя из `nurvad/fuel-log-apk` (версия 2.3.5).
Правки логики сначала вносятся в Android-репозиторий, затем переносятся
сюда. На iOS JS использует feature-detection: отсутствующие объекты
`AndroidFiles`, `AndroidNotify`, `AndroidTheme`, `AndroidVoice`,
`AndroidWidget` не ломают приложение.

## План переноса

1. ~~Настройка репозитория~~ (`.gitignore`, защита `main`, описание, темы)
2. Скелет Xcode-проекта и сборка в CI
3. JS-мосты iOS вместо `Android*` (файлы, тема, уведомления, голос)
4. Виджеты WidgetKit
5. Подпись Apple и распространение (TestFlight / App Store)
