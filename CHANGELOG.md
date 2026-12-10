# Changelog

Notable changes to SamRAM are documented here. This log summarizes the available development snapshots; it does not imply that every version has been publicly released. Versions are listed in reverse chronological order.

## [1.0.0] - Initial release candidate

The first planned public version of SamRAM, consolidating the desktop companion, virtual memory economy, server progression and RAMind laboratory. This entry describes the prepared source version; a Windows binary is not considered published until a GitHub Release is created.

### Changed

- Updated the application version and About window to 1.0.0.
- Set the Windows executable file and product version metadata to 1.0.0.0.
- Updated the README version information while retaining the download and source-build instructions.

### Release validation

- The preceding development snapshot includes the final RAM indicator, multiple desktop notes, AGI finale and virtual memory accounting improvements.
- The exported Windows build, clean-machine startup, shutdown and resource-session cleanup still require runtime validation.
- Experimental memory stress testing is intended only for an isolated disposable virtual machine.

## [0.9.1] - Previous development snapshot

Final pre-release polish for the Windows desktop pet.

### Added

- Optional memory indicator beside Sam, distinguishing the virtual RAM balance from real memory allocation.
- Up to three optional desktop RAM notes per session, with unique filenames, varied localized text and a two-minute cooldown.
- Fictional AGI finale with a celebration animation, an original synthesized chime, a notification and a gold server theme that reflects saved AGI progress.
- New general dialogue and additional lines unlocked after the fictional AGI milestone.
- Epoch-axis labels on the loss and accuracy charts in RAMind Lab.
- A Windows x64 export preset and project documentation.

### Changed

- Improved the settings application sequence so ordinary settings are committed after runtime validation. Startup registration rollback is attempted on failure.
- Improved compatibility with older version-1 progress exports by allowing missing non-core counters to use defaults.
- Replaced the development-only version label in the About window with a neutral version label.
- Cleaned up obsolete training-demo translation strings and expanded the English and Russian text for the new features.
- Expanded the unofficial parody disclaimer in the documentation and onboarding.

### Fixed

- Reduced indicator movement jitter by updating its position after pet movement, separately from text updates; added a stable anchor and edge hysteresis.
- Clarified virtual RAM spending in the console, statistics and documentation.

- Resetting settings now restores the RAMind training intensity to its default of 50%.
- Resolved the previously identified premature settings-save behavior when applying invalid settings.
- Added missing horizontal-axis context to RAMind training charts.

### Compatibility and testing

- The existing memory allocation implementation, GPU compute kernel and Windows window-interaction implementation were not changed by the 0.9.1 polish patch.
- The new Windows export preset requires the matching Godot export templates. Runtime testing of the final exported package remains necessary before public release.

## [0.9.0] - Previous development snapshot

Consolidated summary of the features already present in the project before the final 0.9.1 polish patch.

### Desktop companion and gameplay

- Desktop movement, idle behavior, sleep, facial expressions and dialogue.
- Mouse dragging and throwing, an interaction menu and optional desktop and window interactions.
- Virtual memory collection, virtual servers and upgrades, achievements, random events and fictional AGI progression.
- Statistics, sound effects, a system tray menu and configurable behavior.

### RAMind and resource modes

- Separate RAMind laboratory with virtual and optional real GPU training of a small XOR classifier.
- Adaptive compute scheduling, normal and high-load GPU profiles, session controls and live training metrics.
- Animated neural-network diagram and loss/accuracy history charts based on real measurements.
- Optional session-specific real RAM allocation and an experimental stress test for isolated virtual machines, with confirmation and session controls.
- Clearer memory-setting validation messages and updated resource warnings in both interface languages.

### Interface, persistence and performance

- English and Russian localization, first-run guide and reusable instructions.
- Event and achievement notifications, including RAMind session completion and fictional AGI milestones.
- Progress backup and recovery, validated settings and progress import/export.
- Adaptive frame-rate limits and background resource-use improvements.
- Mouse-wheel changes to sliders disabled to make scrolling through settings more predictable.

[1.0.0]: https://github.com/Qua3arr/SamRAM/releases
[0.9.1]: https://github.com/Qua3arr/SamRAM/releases
[0.9.0]: https://github.com/Qua3arr/SamRAM/releases
