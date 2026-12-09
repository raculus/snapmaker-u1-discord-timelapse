# Snapmaker U1 Discord Timelapse Uploader
<img width="623" height="369" alt="image" src="https://github.com/user-attachments/assets/e698c561-1caa-4993-be90-2d023972e0dc" />


Lightweight POSIX `sh` background daemon for **Snapmaker U1 Extended Firmware (Buildroot)** that uploads the newest camera timelapse `.mp4` to a Discord webhook whenever the `SEND_TIMELAPSE` G-code macro runs.

## Features

- **Zero external runtime dependencies**: Pure BusyBox/POSIX `#!/bin/sh` scripts (`sh -n` verified), using built-in `curl`, `tar`, `awk`, and `sed`.
- **No `gcode_shell_command` required**: Klipper emits `{action_respond_info("DISCORD_TIMELAPSE_TRIGGER")}` and the daemon tracks byte offsets across Klipper, Moonraker, and GUI logs.
- **Fluidd-compatible configuration**: Editable directly in Fluidd under **Configuration -> `extended/discord_timelapse.conf`** (owned by `lava`).
- **Automatic webhook fallback**: Uses `WEBHOOK_URL` in `discord_timelapse.conf`, or automatically extracts `url: discord://...` from `/oem/printer_data/config/extended/moonraker/discord_notifier.cfg`.
- **Auto-compression for Discord limits**: Compresses `.mp4` files over `MAX_UPLOAD_BYTES` (`20MB`) toward `TARGET_BYTES` (`19MB`) using `ffmpeg` / `ffprobe` when available.
- **Disk retention management**: Automatically cleans up the oldest `.mp4`, `.jpg`, and `_cover.jpg` timelapse sets when free space drops below `MIN_FREE_KB` or file count exceeds `MAX_KEEP`.

## Repository Files & Target Paths

All repository files reside at the root and are deployed to their target system paths by `install.sh`:

| Repository File | Target Path on Printer | Purpose |
| :--- | :--- | :--- |
| `discord_timelapse.conf` | `/oem/printer_data/config/extended/discord_timelapse.conf` | User configuration file (`lava:lava`, editable in Fluidd) |
| `discord_timelapse.sh` | `/userdata/discord_timelapse.sh` | Background log-watcher and Discord upload daemon |
| `S99discord_timelapse` | `/etc/init.d/S99discord_timelapse` | SysVinit service control script |
| `send_timelapse.cfg` | Appended into `/oem/printer_data/config/extended/klipper/custom_command.cfg` | Defines `[gcode_macro SEND_TIMELAPSE]` (`lava:lava`) |
| `uninstall.sh` | `/userdata/uninstall_discord_timelapse.sh` | Standalone clean uninstaller |

## One-Step Install & Update (No `git` or `sudo` Required)

Connect to your Snapmaker U1 via SSH as `lava` and run the single command below (enter the `root` password when prompted by `su`):

```sh
su -c 'cd /tmp && rm -rf snapmaker-u1-discord-timelapse-main && curl -fsSL https://github.com/raculus/snapmaker-u1-discord-timelapse/archive/refs/heads/main.tar.gz | tar -xz && cd snapmaker-u1-discord-timelapse-main && sh install.sh && cd /tmp && rm -rf snapmaker-u1-discord-timelapse-main'
```

- Re-running the same command safely updates the daemon, service script, and macro while **preserving** your existing `/oem/printer_data/config/extended/discord_timelapse.conf`.
- After the first installation, run `RESTART` in the Fluidd console so Klipper loads `[gcode_macro SEND_TIMELAPSE]`.

## Configuration

Open **Fluidd -> Configuration -> `extended/discord_timelapse.conf`** (or edit `/oem/printer_data/config/extended/discord_timelapse.conf`):

| Variable | Default | Description |
| :--- | :--- | :--- |
| `WEBHOOK_URL` | `""` | Discord webhook URL (`https://discord.com/api/webhooks/...`). Leave empty to fall back to `FALLBACK_CONF_FILE`. |
| `WATCH_DIR` | `"/oem/printer_data/camera"` | Directory where camera timelapse `.mp4` files are stored. |
| `FALLBACK_CONF_FILE` | `"/oem/printer_data/config/extended/moonraker/discord_notifier.cfg"` | Fallback Moonraker config checked for `url: discord://...`. |
| `MAX_UPLOAD_BYTES` | `20971520` | Maximum upload size in bytes before compression (`20MB`). |
| `TARGET_BYTES` | `19922944` | Target compressed video size in bytes (`19MB`). |
| `MIN_FREE_KB` | `512000` | Minimum free space in KB to keep in `WATCH_DIR` (`500MB`). |
| `MAX_KEEP` | `20` | Maximum number of timelapse sets retained in `WATCH_DIR`. |
| `MSG_NORMAL` | `"Timelapse ready: **{filename}**"` | Discord message template for normal uploads. |
| `MSG_COMPRESSED` | `"Timelapse ready (compressed): **{filename}**"` | Discord message template for compressed uploads. |
| `MSG_OVERSIZE_FAIL` | `"Timelapse (**{filename}**) exceeded the 20MB Discord limit and could not be attached. Please check Fluidd."` | Discord alert template when compression fails or `ffmpeg` is unavailable. |

## Usage

### Manual Test
Run in the Fluidd console when at least one `.mp4` exists in `/oem/printer_data/camera`:

```gcode
SEND_TIMELAPSE
```

### Automatic Upload at Print End
Add `SEND_TIMELAPSE` to your slicer's **Machine end G-code** or at the end of your `PRINT_END` macro:

```gcode
SEND_TIMELAPSE
```

## Service Control

```sh
/etc/init.d/S99discord_timelapse start
/etc/init.d/S99discord_timelapse stop
/etc/init.d/S99discord_timelapse restart
```

## Clean Uninstall

`install.sh` saves a standalone uninstaller at `/userdata/uninstall_discord_timelapse.sh`. To completely remove the service, daemon, config, and `SEND_TIMELAPSE` macro without affecting other macros in `custom_command.cfg`:

```sh
su -c 'sh /userdata/uninstall_discord_timelapse.sh'
```

To keep your `discord_timelapse.conf` file while removing everything else:

```sh
su -c 'sh /userdata/uninstall_discord_timelapse.sh --keep-config'
```

## Disclaimer & License

This project is an unofficial community utility and is not affiliated with, endorsed by, or supported by Snapmaker.

**THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED. USE AT YOUR OWN RISK.** Modifying system files, startup services, or printer configurations can cause unexpected behavior, failed prints, or data loss (including automatic deletion of timelapse files under retention rules). The authors and contributors shall not be held liable for any damage, hardware malfunction, or data loss resulting from the use of this software.

Licensed under the [MIT License](LICENSE).
