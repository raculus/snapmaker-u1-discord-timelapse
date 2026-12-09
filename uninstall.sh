#!/bin/sh
set -e

CONF_DST="/oem/printer_data/config/extended/discord_timelapse.conf"
CONF_EXAMPLE_DST="/oem/printer_data/config/extended/discord_timelapse.conf.example"
CUSTOM_CMD_CFG="/oem/printer_data/config/extended/klipper/custom_command.cfg"
SCRIPT_DST="/userdata/discord_timelapse.sh"
UNINSTALL_DST="/userdata/uninstall_discord_timelapse.sh"
INIT_DST="/etc/init.d/S99discord_timelapse"

if [ "$(id -u)" -ne 0 ]; then
  echo "Root privileges are required. Run with: su -c 'sh /userdata/uninstall_discord_timelapse.sh'"
  exit 1
fi

if [ -x "$INIT_DST" ]; then
  "$INIT_DST" stop || true
fi
pkill -f "$SCRIPT_DST" >/dev/null 2>&1 || true

rm -f "$INIT_DST" "$SCRIPT_DST" "$UNINSTALL_DST" "$CONF_EXAMPLE_DST"
rm -f /tmp/discord_timelapse*.pos /tmp/discord_timelapse*.txt /tmp/timelapse_discord_upload.mp4 /tmp/discord_timelapse.log

if [ -f "$CUSTOM_CMD_CFG" ]; then
  TMP_CFG="/tmp/custom_command.cfg.$$"
  awk '
    /^# BEGIN SNAPMAKER-U1-DISCORD-TIMELAPSE$/ { skip=1; next }
    /^# END SNAPMAKER-U1-DISCORD-TIMELAPSE$/ { skip=0; next }
    !skip { print }
  ' "$CUSTOM_CMD_CFG" > "$TMP_CFG"
  mv "$TMP_CFG" "$CUSTOM_CMD_CFG"
  chmod 644 "$CUSTOM_CMD_CFG"
  id lava >/dev/null 2>&1 && chown lava:lava "$CUSTOM_CMD_CFG"
fi

echo "Uninstalled discord_timelapse. Config preserved at: $CONF_DST"
echo "Note: /oem/.debug was left untouched in case other mods use it (remove with 'rm -f /oem/.debug' before firmware upgrades if unused)."
