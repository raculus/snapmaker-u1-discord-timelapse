#!/bin/sh
set -e

CONF_DIR="/oem/printer_data/config/extended"
KLIPPER_DIR="/oem/printer_data/config/extended/klipper"
CONF_DST="$CONF_DIR/discord_timelapse.conf"
CONF_EXAMPLE_DST="$CONF_DIR/discord_timelapse.conf.example"
CUSTOM_CMD_CFG="$KLIPPER_DIR/custom_command.cfg"
SCRIPT_DST="/userdata/discord_timelapse.sh"
UNINSTALL_DST="/userdata/uninstall_discord_timelapse.sh"
INIT_DST="/etc/init.d/S99discord_timelapse"

if [ "$(id -u)" -ne 0 ]; then
  echo "Root privileges are required to remove /etc/init.d/S99discord_timelapse."
  echo "Please switch to root with 'su' and run again."
  exit 1
fi

set_lava_owner() {
  TARGET_PATH="$1"
  if id lava >/dev/null 2>&1 && [ -e "$TARGET_PATH" ]; then
    chown lava:lava "$TARGET_PATH"
  fi
}

if [ -x "$INIT_DST" ]; then
  "$INIT_DST" stop || true
fi
pkill -f "$SCRIPT_DST" >/dev/null 2>&1 || true

rm -f "$INIT_DST" "$SCRIPT_DST" "$CONF_EXAMPLE_DST"
rm -f /tmp/discord_timelapse.log /tmp/discord_timelapse_*.pos /tmp/discord_timelapse_*.txt /tmp/timelapse_discord_upload.mp4

if [ "$1" = "--keep-config" ]; then
  echo "Kept configuration file: $CONF_DST"
else
  rm -f "$CONF_DST"
  echo "Removed configuration file: $CONF_DST"
fi

if [ -f "$CUSTOM_CMD_CFG" ]; then
  TMP_CFG="/tmp/custom_command.cfg.clean"
  awk '
    { line = $0; sub(/$/, "", line) }
    line == "# BEGIN SNAPMAKER-U1-DISCORD-TIMELAPSE" { in_managed=1; next }
    line == "# END SNAPMAKER-U1-DISCORD-TIMELAPSE" { in_managed=0; next }
    in_managed { next }
    line ~ /^\[gcode_macro SEND_TIMELAPSE\]/ { in_macro=1; next }
    in_macro && line ~ /^\[/ { in_macro=0 }
    in_macro { next }
    { print line }
  ' "$CUSTOM_CMD_CFG" > "$TMP_CFG"

  if [ -n "$(tr -d ' 	
' < "$TMP_CFG")" ]; then
    mv "$TMP_CFG" "$CUSTOM_CMD_CFG"
    chmod 644 "$CUSTOM_CMD_CFG"
    set_lava_owner "$CUSTOM_CMD_CFG"
    echo "Removed SEND_TIMELAPSE macro from $CUSTOM_CMD_CFG (other macros preserved)"
  else
    rm -f "$TMP_CFG" "$CUSTOM_CMD_CFG"
    echo "Removed empty $CUSTOM_CMD_CFG"
  fi
fi

rm -f "$UNINSTALL_DST"
echo "Uninstall complete."
