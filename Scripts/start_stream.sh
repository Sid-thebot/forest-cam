#!/bin/bash

# ============================================================
#  start_stream.sh — Raspberry Pi 5
#  Canon EOS 77D → MediaMTX RTSP Stream
#  Run this once on boot, everything starts automatically.
# ============================================================

LOGFILE="$HOME/stream.log"
MEDIAMTX_PATH="$HOME/mediamtx"
MEDIAMTX_YML="$HOME/mediamtx.yml"
STREAM_URL="rtsp://localhost:8554/cam"

log() {
  echo "[$(date '+%Y-%m-%d %H:%M:%S')] $1" | tee -a "$LOGFILE"
}

# ------------------------------------------------------------
# STEP 1: Check Tailscale is connected
# ------------------------------------------------------------
log "Checking Tailscale connection..."
for i in {1..10}; do
  STATUS=$(tailscale status 2>/dev/null | grep -v "^$")
  if [ -n "$STATUS" ]; then
    log "Tailscale connected."
    break
  fi
  log "Waiting for Tailscale... attempt $i/10"
  sleep 3
done

TAILSCALE_IP=$(tailscale ip -4 2>/dev/null)
log "Pi Tailscale IP: $TAILSCALE_IP"

# ------------------------------------------------------------
# STEP 2: Kill anything hogging the camera
# ------------------------------------------------------------
log "Releasing camera from system processes..."
sudo killall gvfsd-gphoto2 2>/dev/null && log "Killed gvfsd-gphoto2" || true
sudo killall gvfs-gphoto2-volume-monitor 2>/dev/null && log "Killed gvfs-gphoto2-volume-monitor" || true
sleep 1

# ------------------------------------------------------------
# STEP 3: Detect Canon EOS 77D
# ------------------------------------------------------------
log "Detecting camera..."
CAMERA=$(gphoto2 --auto-detect 2>/dev/null | grep -i "canon\|nikon\|sony\|usb")
if [ -z "$CAMERA" ]; then
  log "ERROR: No camera detected. Check USB cable and PTP mode on Canon."
  exit 1
fi
log "Camera found: $CAMERA"

# ------------------------------------------------------------
# STEP 4: Kill any existing MediaMTX instance
# ------------------------------------------------------------
log "Stopping any existing MediaMTX instance..."
pkill mediamtx 2>/dev/null || true
sleep 1

# ------------------------------------------------------------
# STEP 5: Start MediaMTX in background
# ------------------------------------------------------------
log "Starting MediaMTX RTSP server..."
"$MEDIAMTX_PATH" >> "$LOGFILE" 2>&1 &
MEDIAMTX_PID=$!
log "MediaMTX started (PID: $MEDIAMTX_PID)"
sleep 2

# Verify MediaMTX is still running
if ! kill -0 $MEDIAMTX_PID 2>/dev/null; then
  log "ERROR: MediaMTX failed to start. Check $LOGFILE for details."
  exit 1
fi

# ------------------------------------------------------------
# STEP 6: Start streaming Canon → FFmpeg → MediaMTX
# ------------------------------------------------------------
log "Starting Canon live stream → RTSP..."
log "Stream URL: rtsp://$TAILSCALE_IP:8554/cam"
log "--------------------------------------------"

gphoto2 --capture-movie --stdout 2>>"$LOGFILE" | \
ffmpeg \
  -i pipe:0 \
  -vcodec libx264 \
  -preset ultrafast \
  -tune zerolatency \
  -b:v 2000k \
  -bufsize 500k \
  -maxrate 2500k \
  -pix_fmt yuv420p \
  -f rtsp \
  -rtsp_transport tcp \
  "$STREAM_URL" >> "$LOGFILE" 2>&1

# ------------------------------------------------------------
# If stream drops, log it
# ------------------------------------------------------------
log "WARNING: Stream stopped unexpectedly. Check camera connection."
exit 1
