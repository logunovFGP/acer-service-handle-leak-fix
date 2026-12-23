# Исправление утечки хендлов в службах Acer (ASMSvc, AASSvc)

[English version](README.md)

Бинарный патч для двух фоновых служб Acer. Они открывают хендл каждого запущенного процесса и не закрывают его. За несколько дней работы у каждой службы набирается около миллиона хендлов.

| Служба | Имя в списке служб | Файл |
|---|---|---|
| `ASMSvc` | Acer System Monitor Service | `AcerSystemCentralService.exe` |
| `AASSvc` | Acer Agent Service | `AcerCentralService.exe` |

Эти службы стоят на ноутбуках с NitroSense и PredatorSense. Исправление неофициальное, Acer к нему отношения не имеет. Файлов Acer здесь нет: скрипт меняет копию файла, который уже есть на компьютере.

> **Статус: ранняя версия.** Проверено в эмуляторе и одним живым запуском примерно на 45 секунд на одном ноутбуке. Долгая работа, управление вентиляторами и сон ещё не проверены.

## Поддерживаемые файлы

Патч подходит **только** к этим файлам. Скрипт сверяет SHA-256 и отказывается работать с любым другим файлом, даже если отличается один байт.

| | `AcerSystemCentralService.exe` | `AcerCentralService.exe` |
|---|---|---|
| Версия файла | 1.0.1019.0 | 1.2.2108.0 |
| Пакет драйвера | `SysMonitorService.inf` 1.0.19.0 | `PredatorService.inf` 1.2.108.3 |
| Размер | 328 504 байта | 327 472 байта |
| SHA-256 оригинала | `34A1BCF18E79CE4231248427B1A430B16F4545D4A15368F7A5E0934335A8D7CE` | `5BB16FA594878F7014BC61E2A7B2A6C6B640F0CE0E6A1BF1E18E440C3DD4C9F3` |
| SHA-256 после патча | `1241F5EBFFB38024289037F3A20EE7F3047D022B9BBD7850BA5DEBB81DC4149D` | `165C9FF6CF25C7AC01BC250A36584FF09E5B5D7960E198505AF6DA4DEEE47A3A` |

Написано и проверено на Acer Nitro 16 AN16-41, Windows 11 26H2, сборка 26300.10251, x64.

## Сначала проверь свой компьютер

Ничего не меняет, права администратора не нужны:

```powershell
git clone https://github.com/logunovFGP/acer-service-handle-leak-fix
cd acer-service-handle-leak-fix
powershell -ExecutionPolicy Bypass -File .\Fix-AcerServiceHandleLeak.ps1
```

| Вердикт | Что значит |
|---|---|
| `SUPPORTED, not patched` | Ровно тот файл, для которого написан патч |
| `NOT SUPPORTED, do not patch` | Другая версия. Скрипт завершится с кодом 1 и откажется устанавливать |
| `PATCHED` | Уже работает пропатченная копия |

Поле `Handles` в том же отчёте показывает утечку. У пропатченных служб на тестовом ноутбуке их было около 120, десятки тысяч означают утечку.

## Установка и откат

В PowerShell, запущенном от имени администратора:

```powershell
powershell -ExecutionPolicy Bypass -File .\Fix-AcerServiceHandleLeak.ps1 -Action Install
powershell -ExecutionPolicy Bypass -File .\Fix-AcerServiceHandleLeak.ps1 -Action Uninstall
```

Что делает `Install`:

1. Проверяет оба файла до первого изменения.
2. Копирует службы с соседними файлами в `C:\Program Files\AcerServiceHandleLeakFix` и патчит копию. Оригинал Acer остаётся на месте. Папка выбрана не случайно: службы работают с правами `SYSTEM`, поэтому обычный пользователь не должен иметь права туда писать.
3. Направляет службу на копию и перезапускает её. Если служба не удержалась, прежние путь и описание возвращаются.
4. Помечает службу, чтобы человек или ИИ-агент мог найти источник файла:

```text
PATCHED, not the vendor's original file: handle leak fix v0.1.0. Source and rollback: https://github.com/logunovFGP/acer-service-handle-leak-fix
```

Пометка стоит в описании службы, её видно в `services.msc`. Рядом с файлом лежит `patch-info.json`: хеши, исходный путь и исходное описание. Найти помеченные службы:

```powershell
Get-CimInstance Win32_Service | Where-Object Description -like 'PATCHED*' | Format-List Name, Description, PathName
```

## В чём ошибка

Обе службы проверяют, запущен ли их вспомогательный процесс. Для этого они перебирают все процессы и открывают каждый, чтобы прочитать имя:

```c
K32EnumProcesses(pids, sizeof pids, &bytes);
for (i = 0; i < count; i++) {
    HANDLE process = OpenProcess(PROCESS_QUERY_INFORMATION | PROCESS_VM_READ, FALSE, pids[i]);
    if (process && K32EnumProcessModules(process, &module, sizeof module, &needed))
        K32GetModuleBaseNameW(process, module, name, MAX_PATH);
    // здесь не хватает CloseHandle(process)
    if (wcscmp(name, L"AcerSysMonitorService.exe") == 0) ...
}
```

Это восстановлено по машинному коду, а не взято из исходников Acer. Один проход теряет по хендлу на каждый процесс, который служба смогла открыть. Пока вспомогательный процесс запускается, проход повторяется, в `AASSvc` до 20 раз.

Замеры на тестовом ноутбуке:

| | `ASMSvc` | `AASSvc` |
|---|---|---|
| Оригинал, 77 часов после загрузки | 1 075 000 | 872 000 |
| Оригинал, 46 секунд после перезапуска | 1 832 | 975 |
| С патчем, около 45 секунд после перезапуска | 116 | 118 |

## Что меняет патч

В каждом таком цикле инструкция сразу после `K32GetModuleBaseNameW` заменена вызовом маленькой вставки. Вставка закрывает хендл и выполняет заменённую инструкцию:

```asm
sub  rsp, 28h
mov  rcx, rbx          ; хендл процесса (в одном из циклов rdi)
call [CloseHandle]
mov  ebx, [...]        ; заменённая инструкция
add  rsp, 28h
ret
```

| Файл | Циклы, виртуальный адрес | Вставки, смещение в файле |
|---|---|---|
| `AcerSystemCentralService.exe` | `140007514`, `1400079C1` | `0x30780`, `0x307A0` |
| `AcerCentralService.exe` | `140007274`, `1400075A1`, `1400079B4` | `0x30970`, `0x30990`, `0x309B0` |

Вставки лежат в пустом месте в конце секции кода. Ещё одна правка увеличивает размер секции в заголовке файла, чтобы он их охватывал. Все правки со старыми и новыми байтами собраны в таблице в начале скрипта.

## Как проверить самому

`Build` складывает пропатченные файлы в папку и не трогает службы:

```powershell
powershell -ExecutionPolicy Bypass -File .\Fix-AcerServiceHandleLeak.ps1 -Action Build -OutputFolder .\patched
Get-FileHash .\patched\*.exe
```

- **Хеши:** сравни с таблицей выше.
- **Байты:** `fc.exe /b original.exe patched.exe` должен показать только правки из скрипта.
- **Поведение:** [`verify/emulate.py`](verify/emulate.py) выполняет каждое изменённое место в эмуляторе. Оригинал ничего не закрывает, пропатченный файл закрывает нужный хендл ровно один раз, регистры и стек остаются прежними.

```powershell
uv run --with pefile --with unicorn verify/emulate.py <original.exe> .\patched\AcerCentralService.exe
```

## Ограничения

- Патч ломает цифровую подпись файла. По умолчанию Windows его запускает, но Smart App Control, политика контроля приложений или защитная программа могут заблокировать.
- Обновление драйвера Acer может вернуть службу на новый оригинал. После обновлений запусти проверку ещё раз.
- Гарантий нет. Не распространяй пропатченные `.exe`: это файлы Acer.

## Связанное

- [PreySense, issue 148](https://github.com/hammadzaigham/PreySense/issues/148): утечка `AcerCentralService.exe` на Predator PHN16-71 с Windows 10. Там её обходят, выключая службу.
- [mtkbtsvc-handle-leak-fix](https://github.com/logunovFGP/mtkbtsvc-handle-leak-fix): похожая утечка в службе MediaTek Bluetooth, найдена на том же ноутбуке.

## Лицензия

[MIT](LICENSE) на скрипт и документацию.
