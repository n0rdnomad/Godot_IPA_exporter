# Project icon support v0.3.2

Date: 6 December 2026. Host: macOS, official Godot 4.7.2. The full `python3 tests/run_tests.py` suite completed with **ALL_CHECKS_PASSED**.

An empty App Icon field now reads `application/config/icon` on every export. A manually selected icon remains an override; clearing the field or tapping **Use Project Icon** restores automatic mode. Automatic mode stays empty in saved exporter options, and neither the caller's options nor the project setting is overwritten. The log identifies the icon source and resolved path. Paths inherited from project settings pass through the same iOS sandbox validation as manual paths.

The 2D fixture uses an orange SVG project icon with no exporter override; the 3D fixture has the same project icon but explicitly chooses a blue PNG. Both fixtures were exported through `native_ios` and `portable_pck`. Independent PNG inspection of all four finished IPAs confirmed the expected RGB color, 180x180 dimensions, and opaque RGB output. ZIP, ARM64 executable, plist, PCK resources, and PCK loading checks also passed under the no-process export sandbox.

Additional checks cover changes to project settings without restarting, resource UID resolution, invalid/missing icons, the built-in fallback, and mobile reset-button behavior. There were **454 UI checks** and **48 swipe-input checks**. The runtime ZIP and executable are byte-identical to v0.3.1; PCK backends and IPA archive code were not changed. This revision was not tested on a physical Xogot device here.

Published reports: `reports/v0.3.2/project-icon-report.json`, `verification.json`, `verification-portable.json`, `test-summary.json`, `mobile-ui-report.json`, `swipe-input-report.json`, and `runtime-privacy-report.json` in the same directory. Earlier results below describe their original versions.

---

# Прокрутка пальцем v0.3.1

Дата: 4 декабря 2026. Проверено в официальном Godot 4.7.2 на macOS. Физический Xogot для этого исправления здесь не запускался; пользователь ранее подтвердил успешный экспорт на iPhone.

## Изменения интерфейса

Добавлен мобильный UI-компонент `ui/swipe_scroll.gd`, подключённый только в `mobile_view.gd`. Он принимает ScreenTouch/ScreenDrag, передаваемые события MouseButton/MouseMotion и PanGesture через `_input` перед обработкой дочерних Control. Штатный ScrollContainer опирается на эмуляцию мыши и определение touchscreen; дочерние поля/кнопки могут поглотить события. Обработчик ограничен областью мобильной формы, не меняет ProjectSettings/Input и не подключается к форме macOS.

Вертикальный свайп после порога 10 масштабируемых единиц отменяет нажатие кнопки через стандартный NOTIFICATION_SCROLL_BEGIN. Отпускание передаётся обычному GUI для сброса состояния; короткие касания и горизонтальное редактирование остаются доступными. Есть затухание скорости, остановка новым касанием и ограничение границ. Для списка файлов и журнала сначала прокручивается вложенная область, затем оставшееся движение передаётся основной форме. Повторный поток mouse-событий во время касания не удваивает прокрутку. Полосы прокрутки и закреплённая кнопка экспорта сохраняют обычную обработку.

## Проверка свайпов

`tests/check_swipe_scroll.gd` подаёт InputEvent через `Viewport.push_input`, проходя `_input` и GUI-маршрутизацию. Пройдено **48 проверок** при масштабе 1× и 2×: движение вверх/вниз, drag поверх Button/LineEdit, отсутствие случайной смены ориентации, последующее обычное касание, дублирующий mouse-поток, горизонтальный жест, сохранение текста, PanGesture, доступность нижней панели, вложенный log/file scroll, передача движения на границе, инерция/остановка/границы. Отчёт: `build/swipe-input-report.json`; лог: `build/test-logs/swipe-input.log`.

## Сохранение экспорта и интерфейса macOS

Все 10 файлов экспортного ядра и runtime побайтно совпадают с началом исправления. Отчёт: `build/swipe-core-integrity.json`. Пройдены прежние **451 UI-проверка** мобильной/настольной формы, ориентации, настроек, встроенного браузера, поворота и масштабирования. Полный `python3 tests/run_tests.py` завершился **ALL_CHECKS_PASSED**: повторно созданы четыре настоящих IPA для двух проектов через native и portable пути, проверены Mach-O/plist/ZIP/PCK и запрет внешних процессов в sandbox.

---

# Мобильный интерфейс v0.3.0

## Область изменений

Изменены только UI-файлы, номер версии plugin.cfg, документация и тесты. SHA-256 всех девяти GDScript-файлов addons/ipa_exporter/core и готового runtime ZIP совпадают с состоянием до начала работы. Механизм экспорта/пакетирования не менялся. Доказательство: build/ui-core-integrity.json.

Пользователь подтвердил, что экспорт IPA непосредственно в Xogot на iPhone уже работает. Новая форма проверялась на Godot/macOS; на физическом iPhone/iPad именно UI версии 0.3.0 здесь не запускался.

## Сенсорные элементы и отсутствие всплывающих окон

Ориентация на мобильной форме выбирается тремя обычными кнопками ButtonGroup: Portrait, Landscape, Device Orientation. Переключение проверено для всех трёх индексов 0/1/2; выбран ровно один вариант, отключённые элементы не меняют значение во время экспорта. Device Orientation сохраняет прежний индекс 2 и полностью прежний экспортный смысл Sensor.

Выбор runtime, иконки и выходной папки выполняется in-tree PanelContainer-браузером. Проверены фильтры файлов, выбор включённого runtime, выбор иконки, подтверждение каталога res://build и отказ переходить за пределы проекта/хранилища приложения. В пользовательском дереве мобильной формы нет EditorFileDialog, OptionButton или отдельного Window.

## Размеры, поворот и масштаб

Пройдено **451 UI-проверок**. Размеры: 320×568, 390×844, 844×390, 768×1024, 1024×768, 844×260; дополнительно 780×1688 и 1688×780 с масштабом темы 2×. Для каждого макета выполнен поворот того же экземпляра формы с сохранением введённого имени и выбранной ориентации. Проверены отсутствие горизонтального переполнения, размер сенсорных целей не меньше 44 единиц базового масштаба, видимость закреплённой кнопки экспорта и доступность журнала через прокрутку. При низкой доступной высоте нижняя панель становится компактнее.

Проверены ожидаемые одна/две колонки, светлая тема хоста и сохранение состояния при смене темы. В графическом превью Godot на Mac визуально проверены группировка/акцент и успешное переключение Device Orientation без меню.

## Настройки и macOS

Все семь текстовых параметров и три старых индекса ориентации восстановлены через тот же ConfigFile-формат. Сбор параметров передаёт прежние строки и значения. Настольная форма сохраняет OptionButton с прежними тремя пунктами и EditorFileDialog; проверки прежнего контейнерного layout тоже проходят.

## Экспорт без регрессий

Полный tests/run_tests.py завершился ALL_CHECKS_PASSED после добавления мобильной формы. Созданы и проверены настоящие IPA для двух проектов штатным и мобильным механизмами, под запретом процессов, сети и чтения Xcode. Проверены CRC, Mach-O, подпись, plist, права, PCK/MD5 и загрузка сцен/скриптов/импорта. Сохранились проверки старых сборок Xcode и ошибок импорта. После финальной настройки компактной нижней панели отдельно повторён расширенный UI-набор (451 проверок); экспортное ядро не менялось.

Машинные результаты: build/mobile-ui-report.json, build/ui-core-integrity.json, build/test-summary.json. UI-тест: tests/check_mobile_ui.gd; интерактивное превью: tests/preview_mobile_ui.gd. Данные ниже — история предыдущих версий.

# Исключение старых Apple-сборок — v0.2.2

## Воспроизведение ошибки Xogot

Созданы тестовые деревья со структурой из пользовательского скриншота: builds/ios/DerivedData/Build/Intermediates.noindex/AFTERLIGHT.build/Debug-iphoneos/AFTERLIGHT.build/assetcatalog_output/thinned/AppIcon60x60@2x.png. У иконки намеренно задан только несовместимый S3TC remap. Дополнительно созданы старые .app, .xcframework, .xcodeproj, .xcworkspace, .xcarchive, .xcassets и вложенный DerivedData. В них помещены PNG, JSON, GDScript и старые C#-исходники, чтобы проверить и упаковку, и предварительную проверку проекта.

## Исправление и реальные ресурсы

Единый фильтр применяется к обходу файлов, предварительной проверке неподдерживаемых ресурсов и обоим механизмам экспорта. Сборочные деревья отсекаются целиком до чтения import-метаданных. Проверено, что игровые assets/buildings/keep.txt и обычные сцены/скрипты/текстуры продолжают включаться. В журнале есть Skipped directory: res://builds и причина пропуска. Отключение проверки совместимости настоящих игровых текстур не применялось; отрицательные import-тесты по-прежнему проходят.

## Экспорт macOS и мобильным механизмом

Полный tests/run_tests.py завершился ALL_CHECKS_PASSED на Godot 4.7.2/macOS: два реальных IPA штатным механизмом и два мобильным PCKPacker-механизмом, с запретом дочерних процессов, сети и чтения Xcode. Независимо проверены CRC ZIP, ARM64 Mach-O, plist, права 0755, MD5 PCK, отсутствие сборочных файлов и сохранение игровых ресурсов. Все четыре PCK загружены Godot без исходных проектов. Также проходят проверки мобильной разметки и ошибок импортированных ресурсов.

Непосредственно на физическом Xogot эта версия здесь не запускалась. Пользовательский скриншот подтвердил работу интерфейса и достижение ресурсного этапа; исправлена указанная причина отказа.

Воспроизводящие файлы: tests/create_old_builds.py, tests/check_project_filters.gd. Актуальные машинные результаты: build/test-summary.json, build/verification.json, build/verification-portable.json. Ниже сохранена история предыдущих исправлений.

# Исправление интерфейса v0.2.1

## Отображение панели

Пустая вкладка воспроизведена автоматически и в обычном редакторе на Mac. До исправления панель имела высоту 40 px, а ScrollContainer — 0 px. Причина: контейнер редактора не распределял свободную высоту дочерней панели без SIZE_EXPAND_FILL; anchors не заменяют эти флаги.

После исправления реальный VBoxContainer распределяет 1100×800 для панели и 1060×760 для прокрутки. Для узкого мобильного макета — 390×720 и 350×680 соответственно. Проверены наличие полей, видимость первого ввода, размер кнопки и возможность прокрутить к журналу. Тест: tests/check_panel_layout.gd; результат PANEL_LAYOUT_CHECKS_OK. На Mac все поля, кнопки и журнал также проверены визуально после перезагрузки проекта.

## Экспорт IPA через интерфейс на Mac

В графическом Godot 4.7.2 активирована кнопка Export Unsigned IPA у версии 0.2.1. Установлены Output Directory = res://build, Build Number = 21, ориентация Sensor. Наблюдались 100% и SUCCESS. Получен настоящий tests/hello_2d/build/hello_2d-1.0.0-21-unsigned.ipa (24 426 565 байт).

Независимая проверка подтвердила CRC архива, ARM64 MH_EXECUTE для iOS device, отсутствие подписи, UNIX-права 0755, корректный Info.plist, MD5 всех 13 записей PCK и прежний SHA-256 runtime. Из готового IPA извлечён PCK; Godot загрузил сцены, GDScript, глобальный класс, текстуру и аудио. Проверена выбранная ориентация Sensor (6).

Машинный отчёт: build/ui-verification-v0.2.1.json. Логи: build/test-logs/panel-layout-v0.2.1.log и build/test-logs/ui-pck-v0.2.1.log. Проверка интерфейса на физическом Xogot-устройстве не выполнялась.

Ниже сохранены результаты проверки экспортных механизмов версии 0.2; в 0.2.1 их реализация не менялась, кроме строки номера версии в журнале.

# Проверка IPA Exporter v0.2

Дата: 4 декабря 2026. Тестовый хост: macOS, официальный Godot 4.7.2. Запуск: `python3 tests/run_tests.py`. Итог: **ALL_CHECKS_PASSED**.

Пользователь сообщил Xogot 1.7.17 / Godot 4.7.2. Физический Xogot в этой среде не запускался; проверка на iPhone/iPad остаётся за пользователем. Результаты ниже не считаются подтверждением device-экспорта.

## Причина ограничения платформы

В 0.1 стоял безусловный отказ для ОС, отличной от macOS, и прямая зависимость от создаваемого EditorExportPlatformIOS. Во внешней открытой ветке Xogot этот класс зарегистрирован как virtual, поэтому одной отмены OS-проверки недостаточно. В 0.2 на iOS/iPadOS выбирается самостоятельный core-PCK путь; на обычном macOS сохраняется прежний экспортный API. Наличие/создаваемость классов проверяются динамически.

## Отсутствие macOS-утилит

Проверены GDScript-файлы addon: нет вызовов запуска процессов, shell, codesign, xcodebuild, сторонних архиваторов и full project export. Настоящие экспорты выполнялись под профилем `tests/no_processes.sb`: запрещены дочерние процессы, исполнение других программ, сеть, чтение Xcode/Command Line Tools. Контрольный `/usr/bin/true` под тем же профилем заблокирован.

Инструменты однократной подготовки runtime находятся вне addon. Runtime для мобильного пути не пересобирался и не менялся.

## Работоспособность существующего механизма macOS

`native_ios` создал два IPA штатным `export_pack()`. Подтверждены структура ZIP, CRC, plist, ARM64 device executable, отсутствие подписи, права 0755, ресурсы и загрузка PCK.

## Новый мобильный механизм

`portable_pck` создал два настоящих IPA в `tests/<имя проекта>/build/`. Копии сохранены в `build/portable-test-output/`. В тестовом harness метод определения хоста возвращает профиль iOS с недоступным EditorExportPlatformIOS; само создание PCK, обработка ресурсов и упаковка IPA выполняются реальным production-кодом. Это проверка мобильного механизма на macOS, а не эмуляция фактической iOS Sandbox.

| Механизм | Проект / IPA | Размер | Записи PCK |
|---|---|---:|---:|
| native_ios | `Hello & _2D_-1.2.3-7-unsigned.ipa` | 24,422,828 байт | 13 |
| native_ios | `Orbit 3D-1.2.3-7-unsigned.ipa` | 24,425,790 байт | 15 |
| portable_pck | `Hello & _2D_-1.2.3-7-unsigned.ipa` | 24,421,707 байт | 10 |
| portable_pck | `Orbit 3D-1.2.3-7-unsigned.ipa` | 24,423,857 байт | 12 |

## Структура IPA, Mach-O и Info.plist

У всех четырёх IPA проверены CRC каждого файла ZIP, структура `Payload/Game.app`, `MH_EXECUTE`, ARM64, `LC_MAIN`, `LC_BUILD_VERSION` для iOS device и minimum OS 16.0. Нет LC_CODE_SIGNATURE, provisioning profile или `_CodeSignature`. Все 49 динамических зависимостей системные. Исполняемые файлы побайтно совпадают с подготовленным runtime.

Общий SHA-256 executable:

```
172a615c845fbac4a9be6f6f940a0451c4819d8a37ab78d044c608856658bbec
```

Info.plist независимо разобран Python plistlib. Проверены display name с XML escaping (`Hello & <2D>`), bundle identifier, версия/номер сборки, iPhone/iPad family и обе ориентации. Проверены PNG-иконки 180×180 без alpha, а также UNIX-права 0755 для executable.

## Игровые ресурсы и PCK

Независимый Python-код разобрал PCK v4 и проверил MD5 всех записей. Из готовых IPA извлечены PCK; Godot загрузил их без исходных проектов. Проверены сцены, текстуры, аудио, GDScript, а для 3D — импортированная glTF-модель, материал с текстурой и анимация Bounce.

В 2D проверено создание объекта глобального GDScript-класса IPAExportTestCounter из упакованного source/bytecode. Мобильный механизм создал список из одного игрового класса и восстановил UID-cache. В 3D реально импортирована VRAM-текстура с двумя вариантами S3TC и ETC2; мобильный механизм выбрал `.etc2.ctex`, удалил настольный remap и успешно загрузил результат при независимой проверке.

## Ошибки и sandbox-пути

Проверено определение macOS, iOS и iPadOS, резервный мобильный путь при недоступном desktop exporter и понятный отказ при отсутствии core-PCK API. Проверены границы `res://`/`user://`, отклонение `/Users/...`, выхода через `..` и совпадения только по префиксу соседнего каталога.

Отдельно проверены реальные отказы мобильного упаковщика при отсутствующем импортированном файле, наличии только desktop-версии текстуры и ссылке сцены на отключённый импорт. Никакой завершённый PCK в этих случаях не создаётся. Также проходят проверки повреждённого runtime, x86_64/simulator, подписи, SHA-256, метаданных, ZIP, запрета перезаписи и восстановления настроек проекта.

## Непроверенное на этом этапе

Прямой запуск плагина в установленном Xogot 1.7.17, ограничения памяти конкретного iPhone/iPad, доступ конкретного Files provider, подпись через SideStore и запуск подписанного приложения не проверялись. Для unsigned IPA отсутствует системный запрет на запись архива как данных; установка и исполнение требуют отдельной подписи. Проект должен быть доступен Xogot для записи в его папку build. Если внешний провайдер не даёт доступ, техническое решение — локальная копия проекта в Xogot либо мост приложения к UIDocumentPicker/security-scoped URL.

На headless-завершении `--editor --script` Godot печатает native RID/ObjectDB shutdown-диагностику; ошибок GDScript в проверенном наборе нет. Проверки загрузки PCK вне редактора проходят чисто.

Машинные отчёты: `build/test-summary.json`, `build/verification.json`, `build/verification-portable.json`. Полные логи: `build/test-logs/`; мобильные журналы самого плагина: `tests/<проект>/build/ipa-export-*.log`.
