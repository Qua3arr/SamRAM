# SamRAM

**A desktop pet with an unreasonable appetite for RAM.**

SamRAM is a Windows desktop companion inspired by internet memes about AI, memory shortages and data centers. Meet Sam, a little character who wanders around your desktop, collects memory, builds servers and dreams of achieving AGI. Leave him running in the background, interact with him, or open the RAMind laboratory to watch a small neural network learn.

[![Download for Windows](https://img.shields.io/badge/Download-Windows%20x64-279b8a?style=for-the-badge)](https://github.com/Qua3arr/SamRAM/releases/latest/download/SamRAM-Windows-x64.zip)
[![GitHub Releases](https://img.shields.io/badge/GitHub-Releases-24292f?style=for-the-badge&logo=github)](https://github.com/Qua3arr/SamRAM/releases)

**Version:** 1.0.0 · **Platform:** Windows x64 · **Engine:** Godot 4.7 (project configuration) · **Languages:** English and Russian

> SamRAM is an independent, unofficial parody project. It is not affiliated with, sponsored by, or endorsed by OpenAI or Sam Altman. The in-game servers and AGI progression are fictional. RAMind's optional real training is a small local machine-learning experiment, not AGI.

## Table of contents

- [Download and installation](#download-and-installation)
- [Features](#features)
- [How to play](#how-to-play)
- [RAMind laboratory](#ramind-laboratory)
- [Resource usage and safety](#resource-usage-and-safety)
- [System requirements](#system-requirements)
- [Build from source](#build-from-source)
- [Troubleshooting](#troubleshooting)
- [Project information](#project-information)

## Download and installation

1. Open the [Releases page](https://github.com/Qua3arr/SamRAM/releases).
2. Download `SamRAM-Windows-x64.zip` from the Assets section of the desired release. The automatically generated source-code archives are not ready-to-run Windows builds.
3. Extract the entire archive into a folder of your choice.
4. Run `SamRAM.exe` from that folder. Keep the `.pck` file and any included runtime libraries next to the executable.
5. Follow the first-run guide and choose your preferred language.

Godot is not required to run an exported Windows build. No installer is needed for the portable package described above.

The direct download button will work once a public, non-prerelease release contains an asset named `SamRAM-Windows-x64.zip`. If a build is not yet available or is marked as a prerelease, use the Releases page instead.

## Features

### A living desktop companion

- Sam walks, rests, sleeps, reacts to interactions and occasionally talks.
- Grab, drag and throw him using the mouse (throwing can be disabled).
- Optional desktop interactions allow him to interact with the mouse cursor, visit folders and use the edges of Windows application windows.
- Control his appearance, behavior, sound and permissions through the settings.
- Pause, hide, show or exit the application from its system tray menu.
- Optional no-focus mode prevents Sam from taking keyboard focus and disables real cursor movement. Cursor chasing and dodging remain available. Windows may still display the taskbar icon.

### Memory collection and virtual infrastructure

- Collect virtual RAM without allocating the corresponding amount of physical memory.
- Build and upgrade virtual servers as part of the game's progression.
- Follow a fictional AGI research goal, unlock achievements and view statistics.
- Celebrate the AGI milestone with a special animation, sound, new dialogue and a gold server theme; keep playing afterward.
- Enable an optional RAM indicator next to Sam to see his current available virtual memory or real RAM allocation.
- Allow optional desktop notes: Sam may write up to three different notes per session when he reaches his memory limit, at least two minutes apart. Existing files are not intentionally overwritten; automatic opening is optional.

### RAMind and optional real resource modes

- Explore an animated neural-network visualization in the RAMind laboratory.
- Choose virtual training or explicitly opt in to real, local GPU training.
- Observe measured loss, accuracy, epochs and model counts during real training.
- Optional real RAM allocation is separate from the virtual game economy and requires session-specific permission.

### Quality-of-life features

- English and Russian interfaces.
- First-run onboarding and a reusable quick guide.
- Sound effects, event notifications and achievements.
- Local settings, saved progress, backup recovery and progress import/export.
- Configurable behavior, adaptive frame-rate limits and optional Windows startup registration.

## How to play

| Action | Control |
| --- | --- |
| Grab or move Sam | Hold the left mouse button and drag |
| Throw Sam | Release while moving, if throwing is enabled |
| Open the interaction menu | Right-click Sam |
| Make Sam sleep, pause or confiscate his RAM | Use the interaction menu |
| View statistics and manage virtual servers | Open Statistics |
| Train a neural network | Open RAMind Lab |
| Configure behavior and resource permissions | Open Settings |
| Show, hide or close Sam | Use the system tray menu |
| Reopen the tutorial | Select the quick guide in the menu |

Start with the default virtual mode. Collect memory, upgrade servers and explore the laboratory at your own pace. Virtual RAM is a game resource, not a reading of the computer's actual physical memory usage. Server construction, upgrades and AGI research spend this resource, so the available balance can decrease even when Sam keeps collecting it. Lifetime collection totals are separate. To pause automatic spending, turn off **Automatic construction and research** in Statistics.

## RAMind laboratory

RAMind is a small machine-learning experiment built into SamRAM. In real GPU training mode, it trains a binary classifier on a synthetic XOR dataset. The model has two input features, a hidden layer of 16 neurons and one output. Training takes place locally through Godot's RenderingDevice compute interface on compatible hardware.

| Mode | Description |
| --- | --- |
| Virtual training | A visual simulation; no real classifier is trained and no invented training metrics are displayed. |
| Normal GPU training | Real training with a more conservative computational budget. |
| High-load GPU training | Real training with a larger computational budget, intended for explicit short experiments. |

The laboratory includes an animated representation of the network, session progress, training metrics and charts for the loss and accuracy of the first model. Animated signals are illustrative, not a live plot of every individual neural weight. The intensity setting controls computational pace rather than a guaranteed GPU utilization percentage. Actual utilization and performance vary by hardware and driver.

Real GPU sessions are limited in duration and can be stopped through the lab. If compatible compute support is unavailable, real training may not start. Virtual training remains a separate mode. Real RAM allocation and real GPU training cannot run simultaneously.

## Resource usage and safety

**Virtual modes are the default.** Real memory allocation and GPU computation are optional and require explicit permission. These modes can increase resource usage, power consumption and system latency. SamRAM is entertainment software, not a certified hardware diagnostic or reliability-testing utility.

> [!WARNING]
> Experimental memory stress testing can cause application crashes, an unresponsive operating system or loss of unsaved data. Use an isolated disposable virtual machine for stress experiments. A confirmation prompt or automatic timer does not guarantee that the system will remain responsive or that cleanup will run successfully. Save your work and avoid running real resource experiments on a production or shared computer.

Normal real-memory modes use protective limits. The experimental stress mode is distinct from those normal modes. Do not assume that a memory-usage percentage alone demonstrates memory health or hardware stability.

Use the application's stop or release-memory controls to end an active resource session while the system is responsive. If the machine becomes unresponsive, follow the recovery procedure for your virtual machine or operating system.

## System requirements

- A 64-bit Windows PC for the supplied Windows export.
- Graphics hardware and drivers compatible with the project's Godot Mobile renderer and Direct3D 12 configuration.
- For optional real GPU training, a compatible RenderingDevice compute backend and driver.
- Sufficient free memory and disk space for Windows and the application.

Windows 10 and Windows 11 are the intended test platforms. Exact minimum hardware requirements have not been established. Real GPU training has been tested on Intel Iris Xe during development; this is not a guarantee of compatibility with every Intel, AMD or NVIDIA device.

## Build from source

### 1. Get the project

Clone the repository or download its source archive from GitHub:

```bash
git clone https://github.com/Qua3arr/SamRAM.git
cd SamRAM
```

### 2. Open it in Godot

1. Install the [Godot editor](https://godotengine.org/download/) matching the project's version (currently configured as 4.7). Use the same exact editor version and export-template build as the project maintainer; update the project deliberately if using a different version.
2. Open Godot's Project Manager and import `project.godot`.
3. Allow the editor to import the assets and translations.
4. Press **F5** to run the project.

### 3. Export a Windows build

1. Open **Editor → Manage Export Templates** and install the matching templates.
2. Create a folder named `build` in the project root.
3. Open **Project → Export** and select the included **Windows Desktop** preset.
4. Choose **Export Project**, disable **Export With Debug** if it is selected, and export to `build/SamRAM.exe`.
5. Keep `SamRAM.exe`, `SamRAM.pck` and all generated runtime DLLs together. The current preset does not embed the PCK.
6. Run the exported application on a clean Windows environment to verify startup, rendering, resource controls and shutdown before distributing it.

Alternatively, after importing the project and installing the export templates, run the following from the project root using the Godot editor executable available on your PATH:

```powershell
New-Item -ItemType Directory -Force build | Out-Null
godot --headless --path . --export-release "Windows Desktop" build/SamRAM.exe
```

See the [Godot Windows export documentation](https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_windows.html) for additional export requirements.

## Troubleshooting

| Problem | What to check |
| --- | --- |
| The executable cannot find its project data | Extract the whole release archive; keep the PCK beside the EXE. |
| Sam is not visible | Check the system tray and use Show; verify that the application is running. |
| Real GPU training is unavailable | Check driver and renderer compatibility; use virtual training if compute support is unavailable. |
| The exported build fails to start | Confirm that all exported runtime files are present and that the Windows graphics driver supports the configured renderer. |
| The application slows down during real resource use | Stop the experiment while the system is responsive and return to virtual mode. |
| A new build has not been published | Check the Releases page or build from source. |

## Project information

- [Changelog](CHANGELOG.md) — changes between versions.
- [Releases](https://github.com/Qua3arr/SamRAM/releases) — Windows downloads and release notes.
- [Issues](https://github.com/Qua3arr/SamRAM/issues) — bug reports and feature requests. Include your Windows version, GPU, application version and steps to reproduce when reporting a bug.

The project metadata identifies MIT as the intended code license. See the repository's license file when supplied; third-party assets and engine dependencies may have separate terms. Check the provenance and distribution rights of graphics and other third-party resources before redistribution. The parody disclaimer does not establish permission to distribute third-party artwork or likenesses.

Built with [Godot Engine](https://godotengine.org/). SamRAM is an independent entertainment project and does not provide or represent OpenAI services.
