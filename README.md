# Snapmaker U1 Discord Timelapse Uploader
<img width="623" height="369" alt="image" src="https://github.com/user-attachments/assets/e698c561-1caa-4993-be90-2d023972e0dc" />


Automatically uploads rendered timelapse videos (`.mp4`) from a **Snapmaker U1** running **Snapmaker U1 Extended Firmware** (`@paxx12`) to a Discord channel via Webhook when triggered by the `SEND_TIMELAPSE` Klipper macro.

## Features

- **Macro-Triggered Upload (`SEND_TIMELAPSE`)**: Add `SEND_TIMELAPSE` to your slicer's end G-code (after timelapse rendering finishes) or run it manually from Fluidd/Mainsail.
- **Zero-Dependency POSIX `sh` Daemon**: Runs natively on BusyBox/Buildroot without Python packages or external daemons.
- **Session-Isolated & Reboot-Persistent**: Uses `setsid` (with `nohup` fallback) and `trap '' HUP` so closing SSH never terminates the daemon, and enables `/oem/.debug` so `/etc/init.d/S99discord_timelapse` persists across reboots.
- **Automatic `<20MB` Compression**: If an `.mp4` exceeds Discord's 20 MB upload limit, `ffmpeg` automatically transcodes it to 720p (`<=1280px` wide) targeting ~19 MB before uploading.
- **Symlink-Aware Storage Cleanup**: Resolves symlinks in `/oem/printer_data/camera` and cleans up both the symlink and underlying `/userdata/.tmp_timelapse/<timestamp>` directory when free space drops below `500 MB` or total count exceeds `20`.
- **Fluidd-Editable Configuration**: Edit `/oem/printer_data/config/extended/discord_timelapse.conf` directly inside Fluidd's configuration editor (`extended/discord_timelapse.conf`).

---

## Installation

1. Connect to your Snapmaker U1 via SSH (`lava` user).
2. Run the one-line installer as root using `su -c`:

```sh
su -c 'cd /tmp && rm -rf snapmaker-u1-discord-timelapse-main && curl -fsSL https://github.com/raculus/snapmaker-u1-discord-timelapse/archive/refs/heads/main.tar.gz | tar -xz && cd snapmaker-u1-discord-timelapse-main && sh install.sh && cd /tmp && rm -rf snapmaker-u1-discord-timelapse-main'
```

*(Note: `sudo` is not installed on Snapmaker U1 Extended Firmware; use `su -c` or switch to root with `su` first.)*

---

## Configuration

1. Open **Fluidd** -> **Configuration** -> `extended/discord_timelapse.conf` (or edit `/oem/printer_data/config/extended/discord_timelapse.conf` over SSH).
2. Set your Discord Webhook URL:

```sh
WEBHOOK_URL="https://discord.com/api/webhooks/YOUR_WEBHOOK_ID/YOUR_WEBHOOK_TOKEN"
```

- If `WEBHOOK_URL` is left empty (`""`), the script automatically falls back to the `discord://...` webhook URL configured in `/oem/printer_data/config/extended/moonraker/discord_notifier.cfg` (if present).
- Changes to `discord_timelapse.conf` are reloaded dynamically on every cycle—no daemon restart required.

### Slicer End G-Code Setup

Add `SEND_TIMELAPSE` to your slicer's **Machine End G-Code** after the print finishes and timelapse rendering completes (for example, after `TIMELAPSE_RENDER` or a short dwell `G4 P5000`):

```gcode
G4 P5000
SEND_TIMELAPSE
```

---

## How Persistence Works (`/oem/.debug` & Firmware Upgrades)

Snapmaker U1 Extended Firmware mounts `/` using `overlayfs` (`/etc/init.d/S01aoverlayfs`) and clears `/oem/overlay/*` on boot unless `/oem/.debug` exists.

- `install.sh` creates `/oem/.debug` so `/etc/init.d/S99discord_timelapse` survives printer reboots.
- **Before upgrading Snapmaker U1 Extended Firmware**: Always uninstall this mod and remove `/oem/.debug` (unless another custom mod requires it) so stale overlay files do not override updated firmware system files:

```sh
su -c 'sh /userdata/uninstall_discord_timelapse.sh && rm -f /oem/.debug'
```

After the firmware upgrade finishes, re-run the installation command above. Your `discord_timelapse.conf` file is preserved automatically across uninstalls and reinstalls.

---

## Uninstallation

To stop the daemon and remove all installed scripts and Klipper macro entries (while keeping your `discord_timelapse.conf` intact):

```sh
su -c 'sh /userdata/uninstall_discord_timelapse.sh'
```

If you also want to delete your saved configuration:

```sh
rm -f /oem/printer_data/config/extended/discord_timelapse.conf
```

---

## Troubleshooting

- **Check if the daemon is running**:
  ```sh
  ps w | grep discord_timelapse
  ```
- **Inspect runtime & Discord HTTP response logs**:
  ```sh
  cat /tmp/discord_timelapse.log
  ```
- **Test manually**: Run `SEND_TIMELAPSE` in the Fluidd console and check `/tmp/discord_timelapse.log` for `Discord response: HTTP 200` (or `HTTP 204`).

---

## Disclaimer & License

This project is a community-contributed add-on and is **not** affiliated with or endorsed by Snapmaker or the Snapmaker U1 Extended Firmware maintainers. Use at your own risk.

Released under the [MIT License](LICENSE).
