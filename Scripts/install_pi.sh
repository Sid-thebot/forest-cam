#!/bin/bash

# ============================================================
#  install_pi.sh — Raspberry Pi 5 One-Time Setup
#  Run this ONCE to install everything and enable auto-start.
#  After this, just power on the Pi — stream starts by itself.
# ============================================================

GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
NC='\033[0m'

log()   { echo -e "${GREEN}[INFO]${NC}  $1"; }
warn()  { echo -e "${YELLOW}[WARN]${NC}  $1"; }
error() { echo -e "${RED}[ERROR]${NC} $1"; }

USERNAME=$(whoami)
HOME_DIR="/home/$USERNAME"

echo ""
echo "=================================================="
echo "  Pi 5 Stream Setup — One-Time Installer"
echo "  User: $USERNAME"
echo "=================================================="
echo ""

# ------------------------------------------------------------
# STEP 1: System packages
# ------------------------------------------------------------
log "Updating system packages..."
sudo apt update -y && sudo apt upgrade -y

log "Installing gphoto2 and FFmpeg..."
sudo apt install -y gphoto2 libgphoto2-dev ffmpeg

# ------------------------------------------------------------
# STEP 2: Install Tailscale
# ------------------------------------------------------------
if command -v tailscale &>/dev/null; then
  log "Tailscale already installed: $(tailscale version | head -1)"
else
  log "Installing Tailscale..."
  curl -fsSL https://tailscale.com/install.sh | sh
fi

log "Starting Tailscale (follow the URL to authenticate)..."
sudo tailscale up
TAILSCALE_IP=$(tailscale ip -4 2>/dev/null)
log "Pi Tailscale IP: $TAILSCALE_IP"

# ------------------------------------------------------------
# STEP 3: Download MediaMTX
# ------------------------------------------------------------
MEDIAMTX_VERSION="v1.9.1"
MEDIAMTX_TAR="mediamtx_${MEDIAMTX_VERSION}_linux_arm64v8.tar.gz"
MEDIAMTX_URL="https://github.com/bluenviron/mediamtx/releases/download/${MEDIAMTX_VERSION}/${MEDIAMTX_TAR}"

if [ -f "$HOME_DIR/mediamtx" ]; then
  log "MediaMTX already present, skipping download."
else
  log "Downloading MediaMTX $MEDIAMTX_VERSION..."
  wget -q --show-progress "$MEDIAMTX_URL" -O "$HOME_DIR/$MEDIAMTX_TAR"
  tar -zxvf "$HOME_DIR/$MEDIAMTX_TAR" -C "$HOME_DIR"
  rm "$HOME_DIR/$MEDIAMTX_TAR"
  log "MediaMTX extracted."
fi

chmod +x "$HOME_DIR/mediamtx"

# ------------------------------------------------------------
# STEP 4: Configure mediamtx.yml for low latency
# ------------------------------------------------------------
log "Writing low-latency mediamtx.yml config..."
cat > "$HOME_DIR/mediamtx.yml" << 'EOF'
# MediaMTX - Low Latency Config for Canon EOS 77D
rtspAddress: :8554
readTimeout: 10s
writeTimeout: 10s
writeQueueSize: 512

paths:
  cam:
    source: publisher
    readBufferCount: 512
EOF
log "mediamtx.yml written."

# ------------------------------------------------------------
# STEP 5: Copy start_stream.sh
# ------------------------------------------------------------
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

if [ -f "$SCRIPT_DIR/start_stream.sh" ]; then
  cp "$SCRIPT_DIR/start_stream.sh" "$HOME_DIR/start_stream.sh"
else
  warn "start_stream.sh not found next to install_pi.sh. Writing it now..."
  cat > "$HOME_DIR/start_stream.sh" << 'STREAMEOF'
#!/bin/bash
LOGFILE="$HOME/stream.log"
log() { echo "[$(date '+%Y-%m-%d %H:%M:%S')] $1" | tee -a "$LOGFILE"; }

log "Releasing camera..."
sudo killall gvfsd-gphoto2 2>/dev/null || true
sudo killall gvfs-gphoto2-volume-monitor 2>/dev/null || true
sleep 1

CAMERA=$(gphoto2 --auto-detect 2>/dev/null | grep -i "canon\|usb")
[ -z "$CAMERA" ] && { log "ERROR: No camera detected."; exit 1; }
log "Camera: $CAMERA"

pkill mediamtx 2>/dev/null || true
sleep 1

"$HOME/mediamtx" >> "$LOGFILE" 2>&1 &
log "MediaMTX started (PID: $!)"
sleep 2

log "Starting stream..."
gphoto2 --capture-movie --stdout 2>>"$LOGFILE" | \
ffmpeg -i pipe:0 -vcodec libx264 -preset ultrafast \
  -tune zerolatency -b:v 2000k -bufsize 500k \
  -maxrate 2500k -pix_fmt yuv420p \
  -f rtsp -rtsp_transport tcp \
  rtsp://localhost:8554/cam >> "$LOGFILE" 2>&1

log "WARNING: Stream stopped. Check camera."
exit 1
STREAMEOF
fi

chmod +x "$HOME_DIR/start_stream.sh"
log "start_stream.sh ready."

# ------------------------------------------------------------
# STEP 6: Install systemd service for auto-start on boot
# ------------------------------------------------------------
log "Installing systemd service for auto-start on boot..."

sudo tee /etc/systemd/system/canon-stream.service > /dev/null << EOF
[Unit]
Description=Canon EOS 77D RTSP Stream via MediaMTX
After=network-online.target tailscaled.service
Wants=network-online.target

[Service]
Type=simple
User=$USERNAME
WorkingDirectory=$HOME_DIR
ExecStartPre=/bin/sleep 5
ExecStart=$HOME_DIR/start_stream.sh
Restart=on-failure
RestartSec=10
StandardOutput=append:$HOME_DIR/stream.log
StandardError=append:$HOME_DIR/stream.log

[Install]
WantedBy=multi-user.target
EOF

sudo systemctl daemon-reload
sudo systemctl enable canon-stream.service
log "Service enabled — stream will auto-start on every boot."

# ------------------------------------------------------------
# DONE
# ------------------------------------------------------------
echo ""
echo "=================================================="
echo -e "${GREEN}  SETUP COMPLETE!${NC}"
echo "=================================================="
echo ""
echo "  Your Pi will now auto-stream on every boot."
echo ""
echo "  To start stream manually:   ~/start_stream.sh"
echo "  To check stream status:     sudo systemctl status canon-stream"
echo "  To view stream logs:        tail -f ~/stream.log"
echo "  To stop stream:             sudo systemctl stop canon-stream"
echo ""
echo "  Stream URL for MacBook:"
echo -e "  ${GREEN}rtsp://$TAILSCALE_IP:8554/cam${NC}"
echo ""
