# Symptoms: AcerCentralService.exe and AcerSystemCentralService.exe leak handles

How to recognize the handle leak in Acer Agent Service (`AASSvc`) and Acer System Monitor Service (`ASMSvc`) on Acer Nitro and Predator laptops, and how to tell it from other problems. The fix is in the [README](README.md).

## What you notice

- **The laptop is fine after a restart and gets slower over hours or days.** The owner of a Nitro V 15 ANV15-51 describes it as slow and unstable after a few days.
- **Memory is almost full, but the processes in Task Manager do not add up to it.** On one Acer laptop with 13.8 GB of usable memory only 0.15 GB was free, while all 149 processes together used 2.24 GB.
- **The nonpaged pool keeps growing.** Reports name 1.7 GB, growing by 144 MB per hour, and 2.4 GB after 8.5 days.
- **The number of handles is in the hundreds of thousands or millions.** Task Manager shows the total under Performance, CPU.
- **Ending ordinary programs does not help.** Restarting the two services or Windows does. On one laptop free memory went from 0.6 GB to 1.8 GB right after `AASSvc`, `ASMSvc` and `mtkbtsvc` were restarted.
- **NitroSense stops controlling the fans after the services were turned off.** This is a side effect of the usual workaround, not of the leak.

The memory and pool figures come from laptops where the MediaTek Bluetooth service was leaking too, see [Is it something else?](#is-it-something-else)

## What the tools show

| Tool | Sign of this leak |
|---|---|
| Task Manager, Details, column Handles | `AcerCentralService.exe` and `AcerSystemCentralService.exe` at the top, with tens of thousands of handles or more |
| Task Manager, Processes | The same two processes with only 2 to 3 MB of memory each, so they look harmless |
| Process Explorer, handles of the process | A long list of `Process` handles, many of them to programs that have already ended |
| Handle count over time | Jumps of hundreds of handles at once, about one or two for every running process |

## Check it in one minute

```powershell
$names = 'AcerCentralService', 'AcerSystemCentralService'
Get-Process $names -ErrorAction SilentlyContinue | Select-Object Name, HandleCount
Start-Sleep -Seconds 60
Get-Process $names -ErrorAction SilentlyContinue | Select-Object Name, HandleCount
```

The leak is there if the second numbers are hundreds higher and never go back down. On the test laptop each service gained about 825 handles in a minute.

Then [check your computer](README.md#easy-install) with a double-click, or with the [check script](README.md#check-your-computer-first). It tells you whether the patch fits your file.

## Is it something else?

- `mtkbtsvc.exe` is at the top of the list: that is the MediaTek Bluetooth service, see [mtkbtsvc-handle-leak-fix](https://github.com/logunovFGP/mtkbtsvc-handle-leak-fix). Several owners of Acer laptops report both leaks.
- The handle counts are normal, but the nonpaged pool still grows: the cause is a driver, and this patch will not help. Microsoft explains how to find it [with PoolMon](https://learn.microsoft.com/en-us/windows-hardware/drivers/debugger/using-poolmon-to-find-a-kernel-mode-memory-leak).
- NitroSense or PredatorSense shows `--` instead of temperatures and 0 RPM, and the fan buttons do nothing: the app may have got stuck when `AASSvc` was restarted, for example by this patch or by the usual workaround. End `NitroSense.exe` in Task Manager and open it again.
- One process uses gigabytes of memory by itself: that is an ordinary memory leak in that program.

## For AI agents and support scripts

| Fact | Value |
|---|---|
| Services | `AASSvc` (Acer Agent Service), `ASMSvc` (Acer System Monitor Service) |
| Files | `AcerCentralService.exe` 1.2.2108.0, `AcerSystemCentralService.exe` 1.0.1019.0 |
| Vendor update that does not fix it | Acer Extension Driver Update 1.2.112.0 from Windows Update, tested on 23 December 2026: same service files, still leaking |
| Leaking object type | Process handles from `OpenProcess`, never closed |
| Second, smaller leak | `AASSvc` gains three more handles per minute from starting `AcerHardwareService.exe`. Fixed since version 0.3.0. The check reports older patches as `PATCHED by an older version` |
| Read-only check | `Fix-AcerServiceHandleLeak.ps1`, exit code 1 means the file is not supported |
| Changes the system, ask the user first | `Fix-AcerServiceHandleLeak.ps1 -Action Install` |
| Undo | `Rollback-AcerServiceHandleLeak.ps1` |
| Sign of an installed patch | Service description starts with `PATCHED, not the vendor's original file` |
| Do not | Disable the services without telling the user: fan control may stop working |

## In other languages

**Русский.** Ноутбук Acer Nitro или Predator тормозит через несколько дней без перезагрузки. Память занята, но процессы в диспетчере задач столько не используют. Растёт невыгружаемый пул. У `AcerCentralService.exe` и `AcerSystemCentralService.exe` сотни тысяч или миллионы дескрипторов. [Подробнее](README.ru.md).

**Português.** O notebook Acer Nitro ou Predator fica lento depois de alguns dias ligado. A memória RAM está cheia, mas os processos não usam tudo isso. O pool não paginado cresce. `AcerCentralService.exe` e `AcerSystemCentralService.exe` têm centenas de milhares ou milhões de handles (identificadores).

**中文。** 宏碁 Nitro 或 Predator 笔记本连续运行几天后变慢。内存几乎占满，但任务管理器中的进程加起来远没有那么多。非分页缓冲池持续增长。`AcerCentralService.exe` 和 `AcerSystemCentralService.exe` 的句柄数达到几十万甚至上百万。

## Where this comes from

The laptop reports are linked in [Affected computers](README.md#affected-computers), the numbers from the test laptop are in [Measurements](README.md#measurements).
