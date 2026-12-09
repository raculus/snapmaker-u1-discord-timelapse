#!/bin/sh
trap '' HUP

CONF_PATH="/oem/printer_data/config/extended/discord_timelapse.conf"

WATCH_DIR="/oem/printer_data/camera"
FALLBACK_CONF_FILE="/oem/printer_data/config/extended/moonraker/discord_notifier.cfg"
KLIPPY_LOG="/oem/printer_data/logs/klippylogs/klippy.log"
MOONRAKER_LOG="/oem/printer_data/logs/moonraker.log"
GUI_LOG="/userdata/logs/gui.log"
WEBHOOK_URL=""
MAX_UPLOAD_BYTES=20971520
TARGET_BYTES=19922944
MIN_FREE_KB=512000
MAX_KEEP=20

MSG_NORMAL="Timelapse ready: **{filename}**"
MSG_COMPRESSED="Timelapse ready (compressed): **{filename}**"
MSG_OVERSIZE_FAIL="Timelapse (**{filename}**) exceeded the 20MB Discord limit and could not be attached. Please check Fluidd."

TRIGGER_MARKER="DISCORD_TIMELAPSE_TRIGGER"
OFFSET_KLIPPY="/tmp/discord_timelapse_klippy.pos"
OFFSET_MOONRAKER="/tmp/discord_timelapse_moonraker.pos"
OFFSET_GUI="/tmp/discord_timelapse_gui.pos"

log_msg() {
  printf '%s %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$1"
}

load_config() {
  if [ -f "$CONF_PATH" ]; then
    . "$CONF_PATH"
  fi

  WEBHOOK_URL=$(printf '%s' "$WEBHOOK_URL" | tr -d '\r\n')

  if [ -z "$WEBHOOK_URL" ] && [ -n "$FALLBACK_CONF_FILE" ] && [ -f "$FALLBACK_CONF_FILE" ]; then
    RAW=$(grep -m 1 "^url:" "$FALLBACK_CONF_FILE" | awk '{print $2}' | cut -d'?' -f1 | tr -d '\r\n')
    WEBHOOK_URL=$(echo "$RAW" | sed 's|^discord://|https://discord.com/api/webhooks/|')
  fi
}

format_message() {
  printf '%s' "$1" | sed "s|{filename}|$2|g"
}

json_escape() {
  printf '%s' "$1" | tr -d '\r' | sed 's/\\/\\\\/g; s/"/\\"/g' | awk '{ if (NR > 1) printf "\\n"; printf "%s", $0 }'
}

init_log_offsets() {
  for pair in "$KLIPPY_LOG:$OFFSET_KLIPPY" "$MOONRAKER_LOG:$OFFSET_MOONRAKER" "$GUI_LOG:$OFFSET_GUI"; do
    LOG_FILE="${pair%%:*}"
    POS_FILE="${pair##*:}"
    if [ -f "$LOG_FILE" ]; then
      wc -c < "$LOG_FILE" 2>/dev/null > "$POS_FILE" || echo 0 > "$POS_FILE"
    else
      echo 0 > "$POS_FILE"
    fi
  done
}

has_new_trigger() {
  TRIGGERED=0

  for pair in "$KLIPPY_LOG:$OFFSET_KLIPPY" "$MOONRAKER_LOG:$OFFSET_MOONRAKER" "$GUI_LOG:$OFFSET_GUI"; do
    LOG_FILE="${pair%%:*}"
    POS_FILE="${pair##*:}"
    [ -f "$LOG_FILE" ] || continue

    CUR_SIZE=$(wc -c < "$LOG_FILE" 2>/dev/null || echo 0)
    PREV_POS=$(cat "$POS_FILE" 2>/dev/null || echo 0)

    if [ "$CUR_SIZE" -lt "$PREV_POS" ]; then
      PREV_POS=0
    fi

    if [ "$CUR_SIZE" -gt "$PREV_POS" ]; then
      START_BYTE=$((PREV_POS + 1))
      if tail -c +"$START_BYTE" "$LOG_FILE" 2>/dev/null | grep -q "$TRIGGER_MARKER"; then
        TRIGGERED=1
      fi
      echo "$CUR_SIZE" > "$POS_FILE"
    fi
  done

  [ "$TRIGGERED" -eq 1 ]
}

compress_for_discord() {
  SRC_MP4="$1"
  OUT_MP4="/tmp/timelapse_discord_upload.mp4"
  rm -f "$OUT_MP4"

  command -v ffmpeg >/dev/null 2>&1 || return 1

  DUR=""
  if command -v ffprobe >/dev/null 2>&1; then
    DUR=$(ffprobe -v error -show_entries format=duration -of default=noprint_wrappers=1:nokey=1 "$SRC_MP4" 2>/dev/null | cut -d'.' -f1)
  fi

  VKBPS=$(awk -v target="$TARGET_BYTES" -v dur="$DUR" 'BEGIN {
    d = (dur + 0 > 0) ? (dur + 0) : 30;
    kbps = int(((target * 8) / d) / 1000);
    if (kbps < 150) kbps = 150;
    print kbps;
  }')
  BUFSIZE=$(awk -v v="$VKBPS" 'BEGIN { print int(v * 2) }')

  ffmpeg -y -i "$SRC_MP4" -vf "scale='min(1280,iw)':-2" -c:v libx264 -preset veryfast -b:v "${VKBPS}k" -maxrate "${VKBPS}k" -bufsize "${BUFSIZE}k" -an -movflags +faststart "$OUT_MP4" >/dev/null 2>&1 || return 1

  [ -f "$OUT_MP4" ] || return 1
  COMP_SIZE=$(wc -c < "$OUT_MP4" 2>/dev/null || echo 0)
  if [ "$COMP_SIZE" -gt 0 ] && [ "$COMP_SIZE" -le "$MAX_UPLOAD_BYTES" ]; then
    echo "$OUT_MP4"
    return 0
  fi

  rm -f "$OUT_MP4"
  return 1
}

remove_timelapse_entry() {
  ENTRY_MP4="$1"
  [ -n "$ENTRY_MP4" ] || return 0
  BASE="${ENTRY_MP4%.mp4}"

  if [ -L "$ENTRY_MP4" ]; then
    REAL_MP4=$(readlink -f "$ENTRY_MP4" 2>/dev/null || readlink "$ENTRY_MP4" 2>/dev/null)
    if [ -n "$REAL_MP4" ]; then
      REAL_DIR=$(dirname "$REAL_MP4")
      case "$REAL_DIR" in
        /userdata/.tmp_timelapse/*)
          rm -rf "$REAL_DIR"
          ;;
      esac
    fi
  fi

  rm -f "${BASE}.mp4" "${BASE}.jpg" "${BASE}_cover.jpg"
}

cleanup_old_timelapses() {
  while true; do
    COUNT=$(ls -1 "$WATCH_DIR"/*.mp4 2>/dev/null | wc -l)
    [ "$COUNT" -le 1 ] && break
    FREE_KB=$(df -k "$WATCH_DIR" | awk 'NR==2 {print $4}')
    [ -z "$FREE_KB" ] || [ "$FREE_KB" -ge "$MIN_FREE_KB" ] && break

    OLDEST=$(ls -tr "$WATCH_DIR"/*.mp4 2>/dev/null | head -n 1)
    [ -z "$OLDEST" ] && break
    remove_timelapse_entry "$OLDEST"
  done

  while true; do
    COUNT=$(ls -1 "$WATCH_DIR"/*.mp4 2>/dev/null | wc -l)
    [ "$COUNT" -le "$MAX_KEEP" ] && break

    OLDEST=$(ls -tr "$WATCH_DIR"/*.mp4 2>/dev/null | head -n 1)
    [ -z "$OLDEST" ] && break
    remove_timelapse_entry "$OLDEST"
  done
  return 0
}

send_latest_timelapse() {
  log_msg "Trigger detected"
  LATEST_FILE=""
  WAITED=0
  while [ "$WAITED" -le 30 ]; do
    LATEST_FILE=$(ls -t "$WATCH_DIR"/*.mp4 2>/dev/null | head -n 1)
    [ -n "$LATEST_FILE" ] && [ -e "$LATEST_FILE" ] && break
    sleep 2
    WAITED=$((WAITED + 2))
  done

  if [ -z "$LATEST_FILE" ] || [ ! -e "$LATEST_FILE" ]; then
    log_msg "No mp4 found in $WATCH_DIR"
    return 0
  fi

  PREV_SIZE=0
  while true; do
    CURR_SIZE=$(wc -c < "$LATEST_FILE" 2>/dev/null || echo 0)
    if [ "$CURR_SIZE" -gt 0 ] && [ "$CURR_SIZE" -eq "$PREV_SIZE" ]; then
      break
    fi
    PREV_SIZE=$CURR_SIZE
    sleep 3
  done

  FILE_NAME=$(basename "$LATEST_FILE")
  log_msg "Uploading $FILE_NAME ($CURR_SIZE bytes)"

  if [ -n "$WEBHOOK_URL" ]; then
    if [ "$CURR_SIZE" -le "$MAX_UPLOAD_BYTES" ]; then
      MSG=$(json_escape "$(format_message "$MSG_NORMAL" "$FILE_NAME")")
      HTTP_CODE=$(curl -s -o /dev/null -w "%{http_code}" --connect-timeout 10 --max-time 120 -F "payload_json={\"content\":\"$MSG\"}" -F "file=@$LATEST_FILE" "$WEBHOOK_URL")
      log_msg "Discord response: HTTP $HTTP_CODE"
    else
      COMP_FILE=$(compress_for_discord "$LATEST_FILE")
      if [ -n "$COMP_FILE" ] && [ -f "$COMP_FILE" ]; then
        MSG=$(json_escape "$(format_message "$MSG_COMPRESSED" "$FILE_NAME")")
        HTTP_CODE=$(curl -s -o /dev/null -w "%{http_code}" --connect-timeout 10 --max-time 120 -F "payload_json={\"content\":\"$MSG\"}" -F "file=@$COMP_FILE" "$WEBHOOK_URL")
        log_msg "Discord compressed response: HTTP $HTTP_CODE"
        rm -f "$COMP_FILE"
      else
        MSG=$(json_escape "$(format_message "$MSG_OVERSIZE_FAIL" "$FILE_NAME")")
        HTTP_CODE=$(curl -s -o /dev/null -w "%{http_code}" --connect-timeout 10 --max-time 30 -H "Content-Type: application/json" -d "{\"content\":\"$MSG\"}" "$WEBHOOK_URL")
        log_msg "Discord oversize notice response: HTTP $HTTP_CODE"
      fi
    fi
  else
    log_msg "WEBHOOK_URL is empty"
  fi

  cleanup_old_timelapses
}

rm -f /tmp/discord_timelapse_known.txt /tmp/discord_timelapse_sent.txt /tmp/discord_timelapse_curr.txt
: > /tmp/discord_timelapse.log
log_msg "Daemon started (PID $$)"
load_config
init_log_offsets

while true; do
  load_config
  if has_new_trigger; then
    send_latest_timelapse
  fi
  sleep 3
done
