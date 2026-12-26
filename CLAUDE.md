# IPA Copy

Приложение для macOS (SwiftUI): переносит приложения App Store со старого iPhone на новый, в том числе удалённые из магазина.
Репозиторий публичный: никаких почт, имён и UDID телефонов, списков приложений, снимков с настоящими данными, ключей и
идентификаторов команды разработчика. Снимки делать только в режиме `--demo`.

Комментарии, коммиты и исходные тексты интерфейса — по-русски, перевод на английский — в `Resources/Localizable.xcstrings`.

## Сборка

```bash
Scripts/fetch-ipatool.sh          # один раз: ipatool в Vendor/, со сверкой sha256
xcodegen generate                 # IPACopy.xcodeproj не хранится, правится project.yml
xcodebuild -quiet -project IPACopy.xcodeproj -scheme IPACopy -derivedDataPath build/dd build
```

Выпуск: `SIGN_IDENTITY=… NOTARY_PROFILE=… Scripts/release.sh` → `build/IPA-Copy-<версия>.dmg`, затем релиз на GitHub.
Версия — `MARKETING_VERSION` в `project.yml`.

## Устройство

- `Sources/Core` — без интерфейса. `MobileDeviceAPI` (закрытый системный MobileDevice.framework через dlopen), поверх него
  `DeviceConnection`, `AFCClient`, `DeviceManager`; `IPATool` — запуск встроенного ipatool; `IPAPackage`, `StoreLookup`, `IPALibrary`.
- `Sources/App` — `AppModel` (телефоны, список, перенос), `LoginModel` и окна. `Demo` — выдуманные данные.

## Что легко сломать

- **ipatool читает пароль только из терминала**, поэтому `ToolSession` даёт ему псевдотерминал. Приглашения он пишет в stderr.
- **Apple просит код даже при неверном пароле.** Отличить это заранее нельзя, поэтому на экране кода есть подсказка.
- **ipatool держит один вход**, общий с ipatool в терминале. Приложения с разных Apple ID переносятся группами.
- **Подпись ipatool**: без разрешений из `Resources/ipatool.entitlements` он не загрузит libunicorn и вход сломается.
- **Доверие**: `requestTrust` повторяется, пока человек не нажмёт «Доверять», — так устроен протокол.
- **Телефон по Wi‑Fi** отвечает не с первого раза и сначала приходит без модели; порядок «старый → новый» пересматривается,
  пока человек не выбрал сам.
- **Пути сборщика в готовой программе**: Release зачищает отладочные записи (`STRIP_STYLE: all`), `release.sh` это проверяет.
  Проверять двоичный файл через `grep -a`: обычный `strings` таблицу символов не показывает.
- Размеры приложений у телефона не запрашивать: список вместо секунды читается полминуты.

## Проверка

Перенос без изменения телефона: `-treatAsMissing <bundleID>` (только Debug) показывает уже стоящее приложение как недостающее.
