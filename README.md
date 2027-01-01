# windows-ram-tools

[Italiano](README.it.md) · **English**

**A RAM indicator in the Windows notification area, with an alarm panel that opens by itself when memory is about to run out, so you can close the culprit before the machine freezes.**

One source file, no dependencies, no installer: it builds with the C# compiler that already ships with Windows.

> The interface and the documentation are in Italian. This README is in English; the Italian version is [README.it.md](README.it.md).

## Why this is not the usual RAM monitor

It does not watch the **percentage**. It watches the **speed**.

Two days of sampling every thirty seconds, 5,665 measurements, showed something counter-intuitive: that machine spent eight and a half hours above 90% RAM usage without a single problem, and seventy-six minutes in a row at 99% without freezing. When memory is consumed slowly, Windows has time to compress and page, and nobody notices.

What froze the machine, every time, was a process that grabbed **more than a gigabyte in ten seconds**. That is why the most important threshold in the program is not a percentage but `CROLLO_MB`: the panel appears while the crash is happening, in time to stop it. The numbers, with charts and the culprits by name, are in [`docs/perche-esiste.md`](docs/perche-esiste.md) (in Italian).

## What it does

A small square in the tray shows the percentage of RAM in use: green below 80%, orange from 80%, red from 90% or when fewer than 600 MB are free. Hovering over it shows the free gigabytes and the three largest processes.

The alarm panel opens by itself, bottom right and above all other windows, in three cases:

| Condition | Constant |
|---|---|
| RAM above 95% | `SOGLIA_ALLARME` |
| Fewer than 600 MB free | `LIBERI_CRITICI_MB` |
| More than 800 MB disappear in a few seconds | `CROLLO_MB` |

It lists the **thirty** largest processes **grouped by name** (Brave runs more than twenty processes; counting them separately would tell you nothing), with megabytes, gigabytes, share of installed RAM and number of processes. The first thirteen are visible straight away, the rest by scrolling, and the scrollbar stays where you left it while the numbers update. The last, grey line sums up everything that does not fit: on a normal machine the first twelve names already account for 80% of the memory in use, and without that line the total would look wrong.

Select a row and press "Chiudi questo" (Close this): it first tries a polite close with `CloseMainWindow()` and only after three seconds forces it. Windows components are grey and protected; they cannot be closed.

## Free memory: the program acts, it does not just warn

The green button at the bottom of the panel, **Libera memoria adesso** (Free memory now), asks every process to give back the pages it is not using. It closes nothing and it is not a trick: it is what Windows does by itself when memory runs out, except here it happens earlier, while there is still room.

Measured on 10/11/2026 on a 15.5 GB machine, with the browser and chat apps open:

    120 processes cleared in 4 seconds
    free memory from 2330 to 4605 MB   (+2275 MB)
    brave    from 4412 to 655 MB
    Ferdium  from 2211 to 501 MB
    claude   from 2129 to 291 MB

**It also does it on its own.** When free memory drops below 800 MB, or when a gigabyte disappears suddenly, the program clears without asking and logs the result in the alarm register. If clearing is enough to bring memory back above the threshold, the panel does not even open. This behaviour can be switched off from the icon menu, entry "Liberala da solo quando serve" (Free it by itself when needed).

The price to know: the cleared pages end up in the swap file, so the first time you return to a window you left aside it takes a moment to come back. On an NVMe disk that is an honest price for not freezing.

## The Claude panel for Office

The Claude add-in for Excel, Word and PowerPoint runs inside WebView2 and **stays in memory even when you close it**: six processes, about 470 MB measured.

At the bottom of the panel there is a line that tells you **whether it is on**, without pressing anything: "Claude Office ACCESO 470 MB" in orange when it is holding memory, "Claude Office spento" (off) in green when it is not. Next to it, the command that switches state.

**Spegni e libera** (Turn off and free) closes those processes, and the status line shows how many MB it recovered. It closes only those: `msedgewebview2.exe` is also used by Widgets, Copilot, Outlook, Teams and Discord, so the filter does not look at the process name but at its command line, and keeps only the ones working in the Office add-ins profile (`...\Office\16.0\Wef\webview2`).

**Accendi in Office** (Turn on in Office) brings Excel (or Word, or PowerPoint) to the front and sends Ctrl+Alt+C, the add-in shortcut, then checks the state again. If no Office is open the command is disabled and says so, without pop-ups.

The state refreshes every ten seconds while the panel is open. It costs about as much as counting processes, not as much as a WMI query: the PID classification is cached, and WMI is queried only when an unknown process appears, or always just before closing something, because recycled PIDs are not to be trusted.

Both commands are also in the tray icon menu.

What the program does **not** do is IFEO blocking, that is writing `Debugger=systray.exe` under `Image File Execution Options\msedgewebview2.exe`. That trick circulates online as a fix; it stops WebView2 from starting at all and breaks the add-in with "Non e' possibile avviare questo componente aggiuntivo" (`CO_E_SERVER_EXEC_FAILURE`). Here processes are closed, and that is all: the registry is not touched.

The panel **does not steal keyboard focus**: if you are typing, you keep typing. Opened by an alarm it closes by itself once you climb back above 1.5 GB free; opened by hand with a double-click on the icon it stays open until you close it. There is a button to silence it for half an hour. Every alarm is logged to `%USERPROFILE%\Downloads\claude_ram_allarmi.csv`.

## Build

    .\build.ps1            # produces bin\ClaudeRamTray.exe
    .\build.ps1 -Avvia     # builds and launches

No SDK, no NuGet, no Visual Studio: it uses `csc.exe` from .NET Framework 4, found in `C:\Windows\Microsoft.NET\Framework64\v4.0.30319\` on any Windows since 2010. The resulting executable is a single 20 KB file.

This is a project constraint, not laziness: the program must be rebuildable on any machine, even in the middle of a problem, without first installing half a gigabyte of tools.

## Install and uninstall

    .\install.ps1     # builds, sets autostart (HKCU Run), launches
    .\uninstall.ps1   # stops it and removes autostart

**It starts by itself at every boot.** On each start the program rewrites its own entry in `HKCU\Software\Microsoft\Windows\CurrentVersion\Run` with the path it is running from: if you move the folder it still starts, without reinstalling anything. Whoever does not want this removes it with `uninstall.ps1` or from the "Avvia con Windows" (Start with Windows) menu entry.

No UAC, no services, no writes outside the user profile: everything runs in the context of the user who launches it.

## Memory footprint

10 to 18 MB in steady state, 4 MB in the first seconds after start. WinForms asks for about thirty MB as soon as it starts, so the program gives back to Windows the pages it does not use: right after startup, then every five minutes, and every time the panel closes. Measured over seven minutes in a row, the drop is visible in the series:

    20:03:43  16 MB
    20:04:13  10 MB   <- cleared
    20:05:43  15 MB
    20:08:43  18 MB

The opposite would have been ridiculous: a RAM monitor that keeps thirty MB to tell you RAM is running out.

## Structure

Two tools doing two different jobs: the monitor is always on and acts continuously; the bloatware script runs once and changes the machine's configuration.

    src/ClaudeRamTray.cs      the monitor: the whole program, single file
    build.ps1                 build with csc.exe
    install.ps1               build + autostart + launch
    uninstall.ps1             stop + remove autostart

    debloat/bloatware.ps1     turns off unnecessary services, portable to any PC
    debloat/README.md         how to use it and what it deliberately does not touch

    docs/perche-esiste.md     the measured data behind the thresholds (Italian)

## Requirements

Windows 10 or 11, .NET Framework 4 (already present). Nothing else.

## License

**PolyForm Noncommercial 1.0.0**, see [LICENSE](LICENSE).

You may use, modify and fork it for personal and non-commercial purposes.
You may not use it commercially without the author's written permission.
