# AcerCentralService.exe holds millions of handles: the fix

<!-- {% comment %} The part up to the end mark is shown on GitHub only. The website has its own buttons and table. -->

**[Download the fix](https://github.com/logunovFGP/acer-service-handle-leak-fix/releases/latest/download/acer-service-handle-leak-fix.zip)** · [Website](https://logunovfgp.github.io/acer-service-handle-leak-fix/) · [Русская версия](README.ru.md)

[![Downloads](https://img.shields.io/github/downloads/logunovFGP/acer-service-handle-leak-fix/total?label=downloads&color=0b6a0b)](https://github.com/logunovFGP/acer-service-handle-leak-fix/releases) [![Visits](https://hits.sh/github.com/logunovFGP/acer-service-handle-leak-fix.svg?label=visits&color=005fb8)](https://hits.sh/github.com/logunovFGP/acer-service-handle-leak-fix/)

| Open handles on the same laptop | `AcerSystemCentralService.exe` | `AcerCentralService.exe` |
|---|---|---|
| Original, after 3 hours | 57,104 | 41,800 |
| Original, after 77 hours | 1,075,353 | 871,910 |
| **With the patch, after 25 hours** | **112** | **117** |

<!-- {% endcomment %} -->

`AcerCentralService.exe` and `AcerSystemCentralService.exe` are background services on Acer Nitro and Predator laptops with NitroSense or PredatorSense. Both have the same bug. They look through all running programs again and again, take a *handle* for each one, which is like a ticket, and never give it back.

After a few days each service can hold about a million. Owners report that the laptop then gets slow and unstable until they restart it.

This free patch stops the leak, and fan control keeps working. It is unofficial and not made by Acer.

## Contents

- [Do you have this problem?](#do-you-have-this-problem)
- [Fix it](#fix-it)
- [If Check says that the patch does not fit](#if-check-says-that-the-patch-does-not-fit)
- [Is it safe?](#is-it-safe)
- [Which laptops have it?](#which-laptops-have-it)
- [More](#more)

## Do you have this problem?

1. Open Task Manager with `Ctrl+Shift+Esc` and go to **Details**.
2. Right-click any column header, choose **Select columns** and tick **Handles**.
3. Find `AcerCentralService.exe` and `AcerSystemCentralService.exe`. A few hundred handles are normal. **Tens of thousands or more mean that they leak.**

Other signs:

- The laptop is fine after a restart and slow again hours or days later.
- Memory is almost full, but the programs in Task Manager do not add up to it.
- Both services look harmless, with only 2 to 3 MB of memory each.

**Do not simply turn these services off.** NitroSense may then lose control of the fans. One owner saw the processor and graphics card go above 90 °C.

[More symptoms and a one-minute test](SYMPTOMS.md).

## Fix it

1. **[Download the ZIP file](https://github.com/logunovFGP/acer-service-handle-leak-fix/releases/latest/download/acer-service-handle-leak-fix.zip).**
2. Right-click it, choose **Extract All** and open the new folder.
3. Double-click **Check**. It changes nothing and tells you whether the patch fits your laptop.
4. If it fits, double-click **Install**. Type `Y`, press Enter, and choose **Yes** when Windows asks for administrator rights.
5. Restart the laptop. Until then NitroSense can show `--` instead of temperatures, and its fan buttons may do nothing.

If **Check** or **Install** asks you to restart the laptop first, do it. Restarting a service with so many handles could freeze Windows for minutes.

**To undo it,** double-click **Rollback** in the same folder and restart the laptop.

**After every Windows, NitroSense or driver update,** double-click **Check** again. An update can remove the patch without any message.

**If Windows warns you** about an unknown publisher, that is because these files are not signed. If you downloaded them from this page, choose **More info**, then **Run anyway**, or just **Run**. Do not run copies from other websites.

## If Check says that the patch does not fit

The patch works with two exact files: `AcerSystemCentralService.exe` 1.0.1019.0 and `AcerCentralService.exe` 1.2.2108.0. It refuses every other version, so that it cannot break anything.

- Restart the laptop when it gets slow. That clears the handles for a while.
- [Open an issue](https://github.com/logunovFGP/acer-service-handle-leak-fix/issues) with your laptop model and the text that **Check** shows. It helps to know which versions people have.

No fixed version from Acer was found. The update `Acer Incorporated Extension Driver Update (1.2.112.0)` from Windows Update does not stop the leak.

## Is it safe?

- **You can go back.** Acer's files stay where they are. The patch changes a copy, and **Rollback** restores the original services.
- **It does not guess.** The patch compares the checksums of your files and stops if a single byte differs.
- **What was tested:** one laptop, an Acer Nitro 16 AN16-41. It ran for 25 hours with a Windows restart before and a night of sleep in between. Temperatures and fan control in NitroSense worked.
- **What was not tested:** several days without a restart, and hibernation. On the test laptop the Windows question about administrator rights is switched off, so that step was not tested either.
- **What can block it:** the patched files lose Acer's digital signature. Smart App Control or security software may refuse them.
- There is no warranty. The code is open, and you can [verify every changed byte](TECHNICAL.md#verify-it-yourself).

## Which laptops have it?

Reports so far:

- Acer Nitro 16 AN16-41
- Acer Nitro V 15 ANV15-51
- Acer Nitro V 17 AI ANV17-61
- Acer Predator Helios Neo 16 PHN16-71

Other models with NitroSense or PredatorSense can have it too. [All reports with numbers and sources](TECHNICAL.md#affected-computers).

## More

- [Symptoms](SYMPTOMS.md): how to tell this leak from other problems
- [Technical details](TECHNICAL.md): the bugs in the code, measurements, commands and the patch byte by byte
- [All versions](https://github.com/logunovFGP/acer-service-handle-leak-fix/releases)
- `mtkbtsvc.exe` also has too many handles? Use the [fix for the MediaTek Bluetooth service](https://github.com/logunovFGP/mtkbtsvc-handle-leak-fix)

The script and the texts are free under the [MIT license](https://github.com/logunovFGP/acer-service-handle-leak-fix/blob/main/LICENSE). Please do not share the patched `.exe` files, they belong to Acer.
