# AcerCentralService.exe and AcerSystemCentralService.exe handle leak fix

**[Download ZIP](https://github.com/logunovFGP/acer-service-handle-leak-fix/archive/refs/heads/main.zip)** · [Easy install](#easy-install) · [Русская версия](README.ru.md)

Binary patch for two Acer background services, Acer Agent Service (`AASSvc`) and Acer System Monitor Service (`ASMSvc`), that open a handle to every running process and never close it. After a few days of uptime each service holds around a million handles.

| Service | Display name | File |
|---|---|---|
| `ASMSvc` | Acer System Monitor Service | `AcerSystemCentralService.exe` |
| `AASSvc` | Acer Agent Service | `AcerCentralService.exe` |

These services come with NitroSense and PredatorSense laptops. This is an unofficial fix, not made or endorsed by Acer. No Acer files are included: the script changes a copy of the file that is already on your computer.

> **Status: early.** Checked in an emulator and installed on one laptop on 23 December 2026, see [the results](#with-the-patch-installed). Fan control works, after [restarting NitroSense](#install-and-roll-back). The patch survives a Windows restart. It also ran for 13 hours, including a night of sleep, without leaking. Several days of uptime have not been tested yet.

> [!WARNING]
> **An update can undo this patch.** Windows Update, NitroSense, PredatorSense or an Acer driver update can replace the files or point the service back at Acer's own file. The leak then comes back without any message. After every such update, [run the check again](#check-your-computer-first).

## Contents

- [Symptoms](#symptoms)
- [Affected computers](#affected-computers)
- [Supported files](#supported-files)
- [Easy install](#easy-install)
- [Check your computer first](#check-your-computer-first)
- [Install and roll back](#install-and-roll-back)
- [The bugs](#the-bugs)
  - [The big leak: checking whether a helper is running](#the-big-leak-checking-whether-a-helper-is-running)
  - [The small leak in `AASSvc`: starting a helper](#the-small-leak-in-aassvc-starting-a-helper)
- [Measurements](#measurements)
  - [With the patch installed](#with-the-patch-installed)
  - [After the Acer update 1.2.112.0: still leaking](#after-the-acer-update-121120-still-leaking)
- [The patch](#the-patch)
  - [The big leak](#the-big-leak)
  - [The small leak](#the-small-leak)
- [Verify it yourself](#verify-it-yourself)
- [Known issues and limits](#known-issues-and-limits)
- [Related](#related)
- [Search terms](#search-terms)
- [License](#license)

## Symptoms

- `AcerCentralService.exe` or `AcerSystemCentralService.exe` holds tens of thousands to millions of handles. To see it, open Task Manager, Details, right-click a column header, Select columns, Handles.
- The total number of handles (Task Manager, Performance, CPU) grows until you restart Windows.
- The laptop gets slow or unstable after a day or more without a restart. Owners report this; it was not measured here.
- Both processes look harmless in the process list, with 2 to 3 MB of memory each.
- Turning the services off stops the leak, but NitroSense may lose fan control. One owner saw the CPU and GPU go above 90 °C.

This shows the five processes with the most handles:

```powershell
Get-Process | Sort-Object HandleCount -Descending | Select-Object -First 5 Name, Id, HandleCount
```

More detail, a one-minute test and how to tell it from other leaks: [SYMPTOMS.md](SYMPTOMS.md).

## Affected computers

| Computer | Windows | What was seen | Source |
|---|---|---|---|
| **Acer Nitro 16 AN16-41** | 11 26H2 | 1,075,353 and 871,910 handles after 77 hours | [Measured here](#measurements), patch written and tested on it |
| **Acer Nitro V 15 ANV15-51** | 11 Pro | The same two file versions. About 33,000 handles per hour in each service | [Complaint to Acer Brazil](https://www.reclameaqui.com.br/acer-brasil/notebook-nitro-anv15-51-servicos-da-acer-com-vazamento-de-handles-e-o-controle-das-ventoinhas-depende-deles_KlyBy8u4Ep7acFNi/) (Portuguese) |
| **Acer Nitro V 17 AI ANV17-61** | not stated | 2,332,520 handles in `AcerCentralService.exe`, 301,206 in `AcerSystemCentralService.exe` | [Acer support page, user reports](https://www.acer.com/au-en/support/product-support/Acer_Nitro_V_17_AI/community) (figures from a search engine excerpt, the page itself was not opened) |
| **Acer Predator Helios Neo 16 PHN16-71** | 10 22H2 | Leak in `AcerCentralService.exe`, no numbers | [PreySense issue 148](https://github.com/hammadzaigham/PreySense/issues/148) |
| Acer, model not stated | not stated | 11.86 million handles in the whole system after 8.5 days, 2.4 GB of nonpaged pool. 190,000 handles after restarting both services and `mtkbtsvc` | [Restart script with notes](https://github.com/presidentoko/bangkokbotoxclinic/blob/main/scripts/reset-leaky-services.ps1) (Korean) |
| Acer with NitroSense, model not stated | not stated | About 55,000 handles per hour in `AcerSystemCentralService` and `mtkbtsvc` together | [Diagnosis notes](https://github.com/rodrigolinss/controle-horas-wifi/blob/main/docs/OTIMIZACOES.md) (Portuguese) |

The patch has been tried only on the first one. The others may have a different file, so let the check decide. If your model is missing, [open an issue](https://github.com/logunovFGP/acer-service-handle-leak-fix/issues) with the output of the check.

## Supported files

The patch works **only** with these exact files. The script compares the SHA-256 and refuses everything else, even if a single byte differs.

| | `AcerSystemCentralService.exe` | `AcerCentralService.exe` |
|---|---|---|
| File version | 1.0.1019.0 | 1.2.2108.0 |
| Driver package | `SysMonitorService.inf` 1.0.19.0 | `PredatorService.inf` 1.2.108.3 |
| Size | 328,504 bytes | 327,472 bytes |
| Original SHA-256 | `34A1BCF18E79CE4231248427B1A430B16F4545D4A15368F7A5E0934335A8D7CE` | `5BB16FA594878F7014BC61E2A7B2A6C6B640F0CE0E6A1BF1E18E440C3DD4C9F3` |
| Patched SHA-256 | `1241F5EBFFB38024289037F3A20EE7F3047D022B9BBD7850BA5DEBB81DC4149D` | `D6C79EB5C0C8D87AAAD4FA0C8BD831818F04C44F8C86A03B5887268EF933BBBE` |

Written and tested on: Acer Nitro 16 AN16-41, Windows 11 26H2 build 26300.10251, x64.

## Easy install

You need no Git, no commands and no knowledge of PowerShell.

1. **[Download the ZIP file](https://github.com/logunovFGP/acer-service-handle-leak-fix/archive/refs/heads/main.zip).**
2. Right-click the ZIP file and choose **Extract All**. Open the new folder until you see the files `Check`, `Install` and `Rollback`.
3. Double-click **Check**. It changes nothing and tells you whether the patch fits your computer.
4. If it fits, double-click **Install**. Type `Y`, press Enter, and choose **Yes** when Windows asks for administrator rights.
5. Restart the computer.

**To undo it,** double-click **Rollback** in the same folder. If you deleted the folder, download the ZIP file again.

**After every driver or Windows update,** run **Check** again, because an update can remove the patch.

**Windows may warn you** about an unknown publisher, because these files are not signed. If you downloaded them from this page, choose **More info**, then **Run anyway**, or just **Run**. Do not run copies from other websites. If Smart App Control blocks the files, the easy way does not work on your computer.

If **Check** or **Install** asks you to restart the computer first, do it: the service then holds so many handles that restarting it could freeze Windows for minutes.

## Check your computer first

This is the same check with commands, for technical users. It changes nothing and does not need administrator rights. Clone the repository, or go to the folder with the extracted ZIP file and run only the last line:

```powershell
git clone https://github.com/logunovFGP/acer-service-handle-leak-fix
cd acer-service-handle-leak-fix
powershell -ExecutionPolicy Bypass -File .\Fix-AcerServiceHandleLeak.ps1
```

| Verdict | Meaning |
|---|---|
| `SUPPORTED, not patched` | Exactly the file this patch was written for |
| `NOT SUPPORTED, do not patch` | Another version. The script exits with code 1 and will refuse to install |
| `PATCHED` | The patched copy is in use |
| `PATCHED by an older version` | A copy patched by version 0.2.0 or older is in use, which still has the smaller leak. Install again to upgrade |
| `PATCH OVERWRITTEN by an update, this file is SUPPORTED` | An update brought back the same Acer file. Install again |
| `PATCH OVERWRITTEN by an update, the new file is NOT SUPPORTED` | An update brought a new Acer file. The patch cannot be used with it. Run the rollback script to clear the mark, then watch the handle count to see whether Acer fixed the leak |
| `PATCHED, but an update replaced the original file` | The patched copy of the old version is still in use. Run the rollback script, then check again |
| `FILE MISSING` | The service points to a file that is gone, for example because the patch folder was deleted. Run the rollback script |

`Handles` in the same report shows the leak. The patched services held about 120 on the test laptop; tens of thousands means a leak.

## Install and roll back

> [!IMPORTANT]
> **Restart NitroSense or PredatorSense after installing and after rolling back.** Both restart Acer's services, and an app that was open at that moment can stay stuck: `--` instead of temperatures, 0 RPM, and fan buttons that do nothing. Closing the window may not be enough, so end `NitroSense.exe` in Task Manager and open it again, or restart the laptop.

Without commands: [Easy install](#easy-install). With commands, open PowerShell as administrator and first go to the folder with the files, because the window usually opens in `C:\Windows\System32`: `cd "C:\path\to\acer-service-handle-leak-fix"`. Then run this command:

```powershell
powershell -ExecutionPolicy Bypass -File .\Fix-AcerServiceHandleLeak.ps1 -Action Install
```

To undo it:

```powershell
powershell -ExecutionPolicy Bypass -File .\Rollback-AcerServiceHandleLeak.ps1
```

`Install` does the following:

1. Checks both files before it changes anything.
2. Copies the services with their neighbouring files to `C:\Program Files\AcerServiceHandleLeakFix` and patches the copy. Acer's original stays where it is. The folder matters: the services run as `SYSTEM`, so ordinary users must not be able to write there.
3. Points the service at the copy and restarts it. If it does not stay running, the old path and description come back.
4. Marks the service, so that you, an administrator or an AI agent can find out where the file came from:

```text
PATCHED, not the vendor's original file: handle leak fix v0.3.0. Source and rollback: https://github.com/logunovFGP/acer-service-handle-leak-fix
```

The mark is the service description, visible in `services.msc`. `patch-info.json` next to the patched file keeps the hashes, the original path and the original description. To list marked services:

```powershell
Get-CimInstance Win32_Service | Where-Object Description -like 'PATCHED*' | Format-List Name, Description, PathName
```

[`Rollback-AcerServiceHandleLeak.ps1`](Rollback-AcerServiceHandleLeak.ps1) does the following:

- Restores the original path and description that `Install` saved, then restarts the services.
- If `patch-info.json` is lost or damaged, finds Acer's original file by its SHA-256. The description then stays empty.
- If an update has already replaced the patch, keeps the updated path and only restores the description.
- Does nothing to a service that is not patched.

Roll back before you install an Acer driver update yourself.

## The bugs

### The big leak: checking whether a helper is running

Both services check whether their helper process is running. They list all processes and open each one to read its name:

```c
K32EnumProcesses(pids, sizeof pids, &bytes);
for (i = 0; i < count; i++) {
    HANDLE process = OpenProcess(PROCESS_QUERY_INFORMATION | PROCESS_VM_READ, FALSE, pids[i]);
    if (process && K32EnumProcessModules(process, &module, sizeof module, &needed))
        K32GetModuleBaseNameW(process, module, name, MAX_PATH);
    // CloseHandle(process) is missing
    if (wcscmp(name, L"AcerSysMonitorService.exe") == 0) ...
}
```

This is a reconstruction from the machine code, not Acer's source. One pass loses one handle for every process the service can open. The pass is repeated while the helper starts, up to 20 times in `AASSvc`, and then again and again for as long as the service runs.

### The small leak in `AASSvc`: starting a helper

Once a minute `AASSvc` starts `AcerHardwareService.exe` as the logged-in user. The new copy ends right away, but the service keeps three handles for it: about 180 per hour. Each of them also keeps the ended process in memory.

```c
WTSQueryUserToken(session, &token);          // handle 1
CreateEnvironmentBlock(&environment, token, TRUE);
...
OpenProcessToken(winlogon, TOKEN_DUPLICATE, &token);   // overwrites handle 1, nobody can close it now
DuplicateTokenEx(token, ..., &newToken);
CreateProcessAsUserW(newToken, ..., &info);  // handles 2 and 3: info.hProcess, info.hThread
CloseHandle(token);
CloseHandle(newToken);
// CloseHandle(info.hProcess) and CloseHandle(info.hThread) are missing
```

`AcerSystemCentralService.exe` contains the same function, but on the test laptop it did not call it repeatedly and its handle count stayed flat. The patch leaves that one alone.

## Measurements

Handles held by the original services on the Nitro 16 AN16-41:

| Time since the service started | `ASMSvc` | `AASSvc` |
|---|---|---|
| 46 seconds | 1,832 | 975 |
| 8 minutes | 8,535 | 7,658 |
| 1 hour 9 minutes | 22,248 | 16,382 |
| 2 hours 44 minutes | 52,392 | 38,365 |
| 3 hours | 57,104 | 41,800 |
| 76.9 hours | 1,075,353 | 871,910 |
| Average per hour over 76.9 hours | about 14,000 | about 11,300 |
| **Patched, about 45 seconds** | **116** | **118** |

The rows come from three separate runs on 22 and 23 December 2026, so they do not form one curve.

- The count grows in jumps. In a one-minute sample with 453 running processes, each service gained about 825 handles at once, close to two for every process.
- After 76.9 hours these two services and `mtkbtsvc.exe` held 2.84 of the 3.13 million handles in the whole system, 91%.
- The effect on speed, battery life and temperature was not measured.

### With the patch installed

Version 0.2.0, installed on 23 December 2026 on the same laptop with about 370 running processes:

| Time since the service started | `ASMSvc` | `AASSvc` |
|---|---|---|
| 1.4 minutes, with 500 program starts in between | 114 | 116 |
| 2.4 minutes | 112 | 119 |
| 4.8 minutes | 112 | 124 |
| 8 minutes | 110 | 133 |

`ASMSvc` no longer grows. `AASSvc` still gained three handles per minute, about 180 per hour instead of about 11,300. That was [the small leak](#the-small-leak-in-aassvc-starting-a-helper), which version 0.3.0 fixes too. The patch did not cause it. Windows prefetch records from 19 December, before the patch, show the original starting the same program at whole-minute intervals.

Version 0.3.0, installed over it on the same day. `AcerSystemCentralService.exe` did not change, so this is `AASSvc` only:

| Time since the service started | Starts of `AcerHardwareService.exe` | Handles |
|---|---|---|
| 0.8 minutes | 0 | 109 |
| 2.8 minutes | 2 | 109 |
| 4.8 minutes | 4 | 109 |
| 5.3 minutes | 5 | 110 |

Version 0.2.0 would have gained three handles per start. `ASMSvc` still held 110 handles 24 minutes after its start.

One run of 13 hours, after the Windows restart on 23 December 2026. The laptop slept for 8 hours 36 minutes of it, between the last two rows:

| Time since the service started | `ASMSvc` 0.2.0 | `AASSvc` 0.3.0 |
|---|---|---|
| 2 minutes | 114 | 115 |
| 26 minutes | 112 | 115 |
| 1 hour 43 minutes | 112 | 115 |
| 2 hours 2 minutes | 112 | 113 |
| 13 hours 2 minutes, after a night of sleep | 112 | 113 |

### After the Acer update 1.2.112.0: still leaking

Tested on 23 December 2026 on Windows 11 build 26300.10251, after installing `Acer Incorporated Extension Driver Update (1.2.112.0)` from Windows Update and restarting:

| Time since the service started | `ASMSvc` | `AASSvc` |
|---|---|---|
| 2.8 minutes | 1,382 | 1,165 |
| 4.0 minutes | 2,046 | 1,650 |
| 6.2 minutes | 2,686 | 2,121 |
| 8.8 minutes | 3,318 | 2,586 |
| Growth in the last 50 seconds | +317 | +235 |

The update replaced only the extension package. Both service files kept the same version and SHA-256, and the service driver is still 1.2.108.3. The lower numbers than in the table above are therefore not a fix: the code is the same, and the growth depends on what the computer is doing. About 370 processes were running.

## The patch

### The big leak

In each affected loop, the instruction right after `K32GetModuleBaseNameW` is replaced with a call to a small stub. The stub closes the handle and then runs the replaced instruction:

```asm
sub  rsp, 28h
mov  rcx, rbx          ; the process handle (rdi in one of the loops)
call [CloseHandle]
mov  ebx, [...]        ; the replaced instruction
add  rsp, 28h
ret
```

| File | Loops, virtual address | Stub, file offset |
|---|---|---|
| `AcerSystemCentralService.exe` | `140007514`, `1400079C1` | `0x30780`, `0x307A0` |
| `AcerCentralService.exe` | `140007274`, `1400075A1`, `1400079B4` | `0x30970` for all three |

### The small leak

Two more stubs in `AcerCentralService.exe`, in the function at `140006080` that starts programs:

| Place, virtual address | Stub, file offset | What it does |
|---|---|---|
| `140006112`, before `CreateToolhelp32Snapshot` | `0x30990` | Closes the user token after its last use and before it is overwritten |
| `1400062E7`, after `CreateProcessAsUserW` succeeded | `0x309B0` | Closes the process and thread handles. All three callers ignore them |

The stubs use empty space at the end of the code section. One more edit makes the section size in the file header cover them. Every edit, with the old and new bytes, is in the table at the top of the script.

## Verify it yourself

`Build` writes the patched files to a folder and does not touch the services:

```powershell
powershell -ExecutionPolicy Bypass -File .\Fix-AcerServiceHandleLeak.ps1 -Action Build -OutputFolder .\patched
Get-FileHash .\patched\*.exe
```

- **Hashes:** compare them with the table above.
- **Bytes:** `fc.exe /b original.exe patched.exe` must list only the edits from the script.
- **Behaviour:** [`verify/emulate.py`](verify/emulate.py) runs every changed place in an emulator. In the loops the original closes nothing, and the patched file closes the right handle exactly once. For `AcerCentralService.exe` it also runs the whole function that starts a program, once normally and once for each Windows call that can fail. The original leaks three handles per start, the patched file none, and no handle is closed twice.

```powershell
uv run --with pefile --with unicorn verify/emulate.py <original.exe> .\patched\AcerCentralService.exe
```

## Known issues and limits

- The double-click files were tested on 24 December 2026 with a harmless stand-in for the patch script, in 32 situations. With the real services, only **Check** was run. User Account Control is switched off on the test laptop, so the administrator prompt itself has not been tested yet.
- When a Windows call fails while `AASSvc` starts a program, Acer's code can still lose a handle or two. The patch does not cover these rare cases.
- NitroSense 5.0.1327.0 got stuck on the test laptop after the installation had restarted `AASSvc`. The patched service still answered every request, and restarting the app solved it. In the app's code, the sensor display waits for each reply without a time limit, so any restart of `AASSvc` can probably cause this, also without the patch.
- Fan control with the patch, tested in NitroSense: Max took both fans from about 2,400 to 6,800 RPM within 5 seconds, and Auto brought them back down.
- Windows restart with the patch, tested on 23 December 2026: both services started from the patched files, NitroSense connected by itself, and the handle counts did not grow. `ASMSvc` held 114 handles 2 minutes after its start and 110 after 5 minutes, `AASSvc` 115 and 113.
- Short sleep with the patch, tested on 24 December 2026: after 11 seconds of Modern Standby both services kept running, NitroSense stayed connected, and the handle counts did not grow (112 and 115).
- Night of sleep with the patch, tested on 24 December 2026: after 13 hours of uptime, 8 hours 36 minutes of them in Modern Standby with the lid closed, both services were still the same processes and held 112 (`ASMSvc`) and 113 (`AASSvc`) handles. Without the patch, `ASMSvc` held 57,104 and `AASSvc` 41,800 after only 3 hours. NitroSense stayed connected, temperatures and fan speeds were answered, and Windows logged no service errors during the night. Windows pauses most work in standby, so the 4 hours 25 minutes awake are the stronger part of this test.
- Not tested yet: several days of uptime with the patch, and hibernation.
- `Acer Incorporated Extension Driver Update (1.2.112.0)` from Windows Update does not fix the leak. On the test laptop it left both service files unchanged, so the patch still fits. See [the measurements](#after-the-acer-update-121120-still-leaking).
- The patch breaks the file's digital signature. Windows still starts it by default, but Smart App Control, an application control policy or security software may block it.
- An update can undo the patch, see the warning at the top.
- Provided without warranty. Do not redistribute the patched `.exe` files, they are Acer's.

## Related

- Every report found so far is linked in [Affected computers](#affected-computers). Acer's answer to the ANV15-51 complaint was about the expired warranty, not about the leak. No fixed version from Acer was found.
- [mtkbtsvc-handle-leak-fix](https://github.com/logunovFGP/mtkbtsvc-handle-leak-fix): a similar leak in the MediaTek Bluetooth service, found on the same laptop. Several of the reports above name all three services.

## Search terms

AcerCentralService.exe high handle count, AcerCentralService.exe memory leak, AcerSystemCentralService.exe handle leak, AcerSystemCentralService.exe high memory, ASMSvc handle leak, AASSvc handle leak, Acer Agent Service memory leak, Acer System Monitor Service memory leak, NitroSense handle leak, PredatorSense handle leak, millions of handles Windows 11, high nonpaged pool Acer laptop, Acer Nitro slow after several days, Acer Nitro RAM full but no process uses it, Acer Nitro V 15 ANV15-51 handle leak, Acer Nitro V 17 AI ANV17-61 handle leak, Acer Nitro 16 AN16-41 handle leak, Predator Helios Neo 16 PHN16-71 handle leak.

Утечка дескрипторов Acer, утечка хендлов AcerCentralService, Acer Nitro тормозит через несколько дней. Vazamento de handles Acer, AcerCentralService.exe vazamento de memória, notebook Acer Nitro lento. AcerCentralService 句柄泄漏, 宏碁 句柄数 过高. AcerCentralService 핸들 누수.

## License

[MIT](LICENSE) for the script and the documentation.
