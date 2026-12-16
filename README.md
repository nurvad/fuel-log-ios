# Топливо (FuelLog) для iOS

Журнал заправок и учёта расхода топлива. iOS-версия приложения
[fuel-log-apk](https://github.com/nurvad/fuel-log-apk): тот же веб-слой
(`index.html`, `styles.css`, `js/*`) в оболочке `WKWebView`.

## Статус

- Этап 1 — настройка репозитория: `.gitignore`, защита `main`, описание, темы.
- Этап 2 — скелет проекта: WKWebView-оболочка, сборка без подписи в CI на
  `macos-latest`.
- Этап 3 — JS-адаптер и iOS-мосты: файлы, шаринг, печать, тема, уведомления,
  голос, снимок виджета.
- Этап 4 — расширение WidgetKit (`systemSmall`, `systemMedium`): сводка по
  топливу, бак, запас хода, тренд, второй вид топлива, deep link в приложение.
  **Текущий этап.**
- Далее: подпись Apple, TestFlight / App Store.

## Структура

```
project.yml                 спецификация XcodeGen (FuelLog.xcodeproj генерируется в CI)
version.txt                 версия iOS-сборки для проверки обновлений
Shared/WidgetShared.swift   App Group, Codable-модель снимка для виджета
FuelLog/
  App/                      AppDelegate, SceneDelegate, Info.plist, entitlements
  Controllers/              WebViewController (WKWebView)
  Bridges/                  JSBridge, WebBridge, FilesBridge, NotifyBridge,
                            VoiceBridge, WidgetBridge, PendingActions
  Support/Assets.xcassets/  иконка приложения, акцентный цвет
  Web/                      веб-слой из fuel-log-apk (копия) + iOS-адаптер
FuelLogWidget/              расширение WidgetKit (Info.plist, entitlements)
.github/workflows/
  build-ios.yml             xcodegen + xcodebuild под симулятор (без подписи)
```

## Виджет

`FuelLogWidget` — расширение WidgetKit с виджетами `systemSmall` и
`systemMedium`. Данные берёт из снимка `FL.widget.build()` (его кладёт в
`UserDefaults` App Group `group.ru.multitool.fuellog.ios` объект
`AndroidWidget.pushState`). Виджет показывает средний расход, дельту, шкалу
бака, запас хода, тренд последних отрезков и второй вид топлива. Тап по
виджету открывает мастер заправки (`fuellog://add?fuel=…`), кнопка «Голос» —
голосовой ввод (`fuellog://voice`).

App Group `group.ru.multitool.fuellog.ios` нужно зарегистрировать в Apple
Developer Program и включить в профилях подписи обоих таргетов (этап 5).

## iOS-мосты

Веб-слой обращается к нативным возможностям через объекты `AndroidFiles`,
`AndroidNotify`, `AndroidTheme`, `AndroidVoice`, `AndroidWidget`. На iOS их
предоставляет `FuelLog/Web/js/ios-bridge.js`, который загружается первым и
передаёт вызовы в WKWebView через `window.webkit.messageHandlers`:

| JS-объект | Swift-мост | Возможности |
|---|---|---|
| `AndroidFiles` | `FilesBridge` | сохранение в «Файлы» (document picker), резервная копия/восстановление, share sheet, почта, печать HTML, `fetchText` (белый список хостов), ссылки, журнал |
| `AndroidNotify` | `NotifyBridge` | локальные уведомления `UNUserNotificationCenter`, действия «Выполнено» / «Отложить» |
| `AndroidVoice` | `VoiceBridge` | распознавание речи `SFSpeechRecognizer` (ru-RU) |
| `AndroidWidget` | `WidgetBridge` | снимок состояния для будущего WidgetKit + deep link `fuellog://` |
| `AndroidTheme` | — | не нужен: используется `prefers-color-scheme` и `matchMedia` |

Намеренно отсутствуют на iOS: `saveToDownloads` (автосохранение в «Downloads»)
и `downloadAndInstall` (установка APK). JS корректно переходит на ручной выбор
папки и не предлагает установку Android-обновлений.

## Отличия iOS-копии веб-слоя от Android-репозитория

Кроме добавленных `js/ios-bridge.js` и `js/ios-config.js` (подключены в
`index.html`), изменены два текста:

- `js/notify.js` — «Уведомления запрещены в настройках устройства» вместо
  «…в настройках Android»;
- `js/saf.js` — «Выбор файла недоступен в этом окне» вместо
  «…доступен в Android-приложении».

Остальные файлы — копия веб-слоя версии 2.3.5. Правки логики сначала вносятся
в Android-репозиторий, затем переносятся сюда.

## Сборка

Статус сборок: [GitHub Actions](https://github.com/nurvad/fuel-log-ios/actions).

Локально нужен macOS + Xcode, но для CI достаточно GitHub Actions:

```bash
xcodegen generate
xcodebuild -project FuelLog.xcodeproj -scheme FuelLog \
  -destination 'generic/platform=iOS Simulator' \
  CODE_SIGNING_ALLOWED=NO build
```

Bundle ID: `ru.multitool.fuellog.ios`. Минимальная версия iOS: 16.0.
URL-схема: `fuellog://` (виджет: `fuellog://add?fuel=…`, `fuellog://voice`).

## План переноса

1. ~~Настройка репозитория~~ (`.gitignore`, защита `main`, описание, темы)
2. ~~Скелет Xcode-проекта и сборка в CI~~
3. ~~JS-мосты iOS вместо `Android*` (файлы, тема, уведомления, голос)~~
4. ~~Виджеты WidgetKit~~
5. Подпись Apple и распространение (TestFlight / App Store)
