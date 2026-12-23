# Acer service handle leak fix (ASMSvc, AASSvc)

[Русская версия](README.ru.md)

Binary patch for two Acer background services that open a handle to every running process and never close it. After a few days of uptime each service holds around a million handles.

| Service | Display name | File |
|---|---|---|
| `ASMSvc` | Acer System Monitor Service | `AcerSystemCentralService.exe` |
| `AASSvc` | Acer Agent Service | `AcerCentralService.exe` |

These services come with NitroSense and PredatorSense laptops. This is an unofficial fix, not made or endorsed by Acer. No Acer files are included: the script changes a copy of the file that is already on your computer.

> **Status: early.** Checked in an emulator and in one live run of about 45 seconds on one laptop. Long uptime, fan control and sleep have not been tested yet.

## Supported files

The patch works **only** with these exact files. The script compares the SHA-256 and refuses everything else, even if a single byte differs.

| | `AcerSystemCentralService.exe` | `AcerCentralService.exe` |
|---|---|---|
| File version | 1.0.1019.0 | 1.2.2108.0 |
| Driver package | `SysMonitorService.inf` 1.0.19.0 | `PredatorService.inf` 1.2.108.3 |
| Size | 328,504 bytes | 327,472 bytes |
| Original SHA-256 | `34A1BCF18E79CE4231248427B1A430B16F4545D4A15368F7A5E0934335A8D7CE` | `5BB16FA594878F7014BC61E2A7B2A6C6B640F0CE0E6A1BF1E18E440C3DD4C9F3` |
| Patched SHA-256 | `1241F5EBFFB38024289037F3A20EE7F3047D022B9BBD7850BA5DEBB81DC4149D` | `165C9FF6CF25C7AC01BC250A36584FF09E5B5D7960E198505AF6DA4DEEE47A3A` |

Written and tested on: Acer Nitro 16 AN16-41, Windows 11 26H2 build 26300.10251, x64.

## Check your computer first

Changes nothing and does not need administrator rights:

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

`Handles` in the same report shows the leak. The patched services held about 120 on the test laptop; tens of thousands means a leak.

## Install and roll back

In PowerShell opened as administrator:

```powershell
powershell -ExecutionPolicy Bypass -File .\Fix-AcerServiceHandleLeak.ps1 -Action Install
powershell -ExecutionPolicy Bypass -File .\Fix-AcerServiceHandleLeak.ps1 -Action Uninstall
```

`Install` does the following:

1. Checks both files before it changes anything.
2. Copies the services with their neighbouring files to `C:\Program Files\AcerServiceHandleLeakFix` and patches the copy. Acer's original stays where it is. The folder matters: the services run as `SYSTEM`, so ordinary users must not be able to write there.
3. Points the service at the copy and restarts it. If it does not stay running, the old path and description come back.
4. Marks the service, so that you, an administrator or an AI agent can find out where the file came from:

```text
PATCHED, not the vendor's original file: handle leak fix v0.1.0. Source and rollback: https://github.com/logunovFGP/acer-service-handle-leak-fix
```

The mark is the service description, visible in `services.msc`. `patch-info.json` next to the patched file keeps the hashes, the original path and the original description. To list marked services:

```powershell
Get-CimInstance Win32_Service | Where-Object Description -like 'PATCHED*' | Format-List Name, Description, PathName
```

## The bug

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

This is a reconstruction from the machine code, not Acer's source. One pass loses one handle for every process the service can open, and the pass is repeated while the helper starts, up to 20 times in `AASSvc`.

Measured on the test laptop:

| | `ASMSvc` | `AASSvc` |
|---|---|---|
| Original, 77 hours after boot | 1,075,000 | 872,000 |
| Original, 46 seconds after a restart | 1,832 | 975 |
| Patched, about 45 seconds after a restart | 116 | 118 |

## The patch

In each affected loop, the instruction right after `K32GetModuleBaseNameW` is replaced with a call to a small stub. The stub closes the handle and then runs the replaced instruction:

```asm
sub  rsp, 28h
mov  rcx, rbx          ; the process handle (rdi in one of the loops)
call [CloseHandle]
mov  ebx, [...]        ; the replaced instruction
add  rsp, 28h
ret
```

| File | Loops, virtual address | Stubs, file offset |
|---|---|---|
| `AcerSystemCentralService.exe` | `140007514`, `1400079C1` | `0x30780`, `0x307A0` |
| `AcerCentralService.exe` | `140007274`, `1400075A1`, `1400079B4` | `0x30970`, `0x30990`, `0x309B0` |

The stubs use empty space at the end of the code section. One more edit makes the section size in the file header cover them. Every edit, with the old and new bytes, is in the table at the top of the script.

## Verify it yourself

`Build` writes the patched files to a folder and does not touch the services:

```powershell
powershell -ExecutionPolicy Bypass -File .\Fix-AcerServiceHandleLeak.ps1 -Action Build -OutputFolder .\patched
Get-FileHash .\patched\*.exe
```

- **Hashes:** compare them with the table above.
- **Bytes:** `fc.exe /b original.exe patched.exe` must list only the edits from the script.
- **Behaviour:** [`verify/emulate.py`](verify/emulate.py) runs every changed place in an emulator. The original closes nothing, the patched file closes the right handle exactly once, and the registers and the stack stay the same.

```powershell
uv run --with pefile --with unicorn verify/emulate.py <original.exe> .\patched\AcerCentralService.exe
```

## Limits

- The patch breaks the file's digital signature. Windows still starts it by default, but Smart App Control, an application control policy or security software may block it.
- An Acer driver update can point the service back at a new original. Run the check again after updates.
- Provided without warranty. Do not redistribute the patched `.exe` files, they are Acer's.

## Related

- [PreySense issue 148](https://github.com/hammadzaigham/PreySense/issues/148): the `AcerCentralService.exe` leak on a Predator PHN16-71 with Windows 10. The workaround there is to turn the service off.
- [mtkbtsvc-handle-leak-fix](https://github.com/logunovFGP/mtkbtsvc-handle-leak-fix): a similar leak in the MediaTek Bluetooth service, found on the same laptop.

## Search terms

AcerCentralService.exe high handle count, AcerSystemCentralService.exe handle leak, ASMSvc handle leak, AASSvc handle leak, Acer Agent Service memory leak, Acer System Monitor Service memory leak, NitroSense handle leak, PredatorSense handle leak, millions of handles Windows 11, Acer Nitro slow after several days, утечка дескрипторов Acer, утечка хендлов AcerCentralService, AcerCentralService 句柄泄漏.

## License

[MIT](LICENSE) for the script and the documentation.
