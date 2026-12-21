# Платежи

Простое iOS-приложение (SwiftUI + SwiftData, iOS 26+ (работает и на iOS 27), Liquid Glass) для учёта кредитов, платежей и расходов. Все данные хранятся только на телефоне.

## Сборка через GitHub Actions

1. Создай **публичный** репозиторий на GitHub (из приватного SideStore не сможет скачивать обновления) и залей туда эту папку.
2. Workflow `.github/workflows/build.yml` запустится сам (или вручную: Actions → Build IPA → Run workflow).
3. Когда сборка закончится, скачай артефакт **Platezhi-ipa** и распакуй его: внутри лежит `Platezhi.ipa`.

## Установка на iPhone с Linux (USB)

```bash
sudo apt install usbmuxd libimobiledevice-utils
```

1. Подключи iPhone по USB и нажми на нём «Доверять».
2. Через **Plume Impactor** или **xtool** войди в Apple ID, затем выбери `Platezhi.ipa` и установи.
3. На iPhone:
   - включи «Настройки → Конфиденциальность и безопасность → Режим разработчика»;
   - доверься сертификату в «Настройки → Основные → VPN и управление устройством».
4. С бесплатным Apple ID подпись действует 7 дней. После этого переустанови приложение тем же способом, данные сохранятся.

## Обновления через SideStore

Каждая сборка `main` публикуется в Releases вместе с файлом источника. В SideStore: Sources → «+» → вставь ссылку:

```
https://github.com/mavlitov98/platezhi/releases/latest/download/apps.json
```

После этого новые версии появляются в SideStore сами, IPA переносить не нужно.

## Логотипы банков

В `Resources/BankLogos/` лежат логотипы 28 банков (из github.com/melpnz/rblp). Чтобы добавить банк, положи туда `bank_<id>.png` и добавь строку в `Banks.all` в `Sources/Icons.swift`.
Для любого платежа можно также выбрать свою картинку из Фото.
