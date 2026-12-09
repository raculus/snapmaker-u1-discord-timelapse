#!/bin/sh
set -e

REPO_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"

SRC_CONF="$REPO_DIR/discord_timelapse.conf"
SRC_SCRIPT="$REPO_DIR/discord_timelapse.sh"
SRC_INIT="$REPO_DIR/S99discord_timelapse"
SRC_MACRO="$REPO_DIR/send_timelapse.cfg"
SRC_UNINSTALL="$REPO_DIR/uninstall.sh"

CONF_DIR="/oem/printer_data/config/extended"
KLIPPER_DIR="/oem/printer_data/config/extended/klipper"
CONF_DST="$CONF_DIR/discord_timelapse.conf"
CONF_EXAMPLE_DST="$CONF_DIR/discord_timelapse.conf.example"
CUSTOM_CMD_CFG="$KLIPPER_DIR/custom_command.cfg"
SCRIPT_DST="/userdata/discord_timelapse.sh"
UNINSTALL_DST="/userdata/uninstall_discord_timelapse.sh"
INIT_DST="/etc/init.d/S99discord_timelapse"

if [ "$(id -u)" -ne 0 ]; then
  echo "Root privileges are required to install /etc/init.d/S99discord_timelapse."
  echo "Please switch to root with 'su' (sudo is not used on this system) and run again."
  exit 1
fi

set_lava_owner() {
  TARGET_PATH="$1"
  if id lava >/dev/null 2>&1 && [ -e "$TARGET_PATH" ]; then
    chown lava:lava "$TARGET_PATH"
  fi
}

[ -f "$SRC_CONF" ] || { echo "Missing $SRC_CONF"; exit 1; }
[ -f "$SRC_SCRIPT" ] || { echo "Missing $SRC_SCRIPT"; exit 1; }
[ -f "$SRC_INIT" ] || { echo "Missing $SRC_INIT"; exit 1; }
[ -f "$SRC_MACRO" ] || { echo "Missing $SRC_MACRO"; exit 1; }

sh -n "$SRC_SCRIPT"
sh -n "$SRC_INIT"
[ -f "$SRC_UNINSTALL" ] && sh -n "$SRC_UNINSTALL"

mkdir -p "$CONF_DIR" "$KLIPPER_DIR" "/userdata" "/etc/init.d"
set_lava_owner "$CONF_DIR"
set_lava_owner "$KLIPPER_DIR"

if [ -f "$CONF_DST" ]; then
  echo "Preserving existing configuration: $CONF_DST"
  cp "$SRC_CONF" "$CONF_EXAMPLE_DST"
  chmod 644 "$CONF_EXAMPLE_DST"
  set_lava_owner "$CONF_EXAMPLE_DST"
else
  cp "$SRC_CONF" "$CONF_DST"
  chmod 644 "$CONF_DST"
  set_lava_owner "$CONF_DST"
fi

cp "$SRC_SCRIPT" "$SCRIPT_DST"
chmod 755 "$SCRIPT_DST"
sh -n "$SCRIPT_DST"

if [ -f "$SRC_UNINSTALL" ]; then
  cp "$SRC_UNINSTALL" "$UNINSTALL_DST"
  chmod 755 "$UNINSTALL_DST"
  sh -n "$UNINSTALL_DST"
fi

cp "$SRC_INIT" "$INIT_DST"
chmod 755 "$INIT_DST"
sh -n "$INIT_DST"

if [ ! -f "$CUSTOM_CMD_CFG" ]; then
  : > "$CUSTOM_CMD_CFG"
fi

if ! grep -Fq "[gcode_macro SEND_TIMELAPSE]" "$CUSTOM_CMD_CFG" 2>/dev/null; then
  if [ -s "$CUSTOM_CMD_CFG" ]; then
    printf '
' >> "$CUSTOM_CMD_CFG"
  fi
  {
    printf '# BEGIN SNAPMAKER-U1-DISCORD-TIMELAPSE
'
    cat "$SRC_MACRO"
    printf '# END SNAPMAKER-U1-DISCORD-TIMELAPSE
'
  } >> "$CUSTOM_CMD_CFG"
  echo "Added SEND_TIMELAPSE macro to $CUSTOM_CMD_CFG"
else
  echo "SEND_TIMELAPSE macro already present in $CUSTOM_CMD_CFG"
fi

chmod 644 "$CUSTOM_CMD_CFG"
set_lava_owner "$CUSTOM_CMD_CFG"

"$INIT_DST" restart
echo "Installed and started discord_timelapse."
echo "Edit $CONF_DST (or open extended/discord_timelapse.conf in Fluidd) to configure WEBHOOK_URL."
