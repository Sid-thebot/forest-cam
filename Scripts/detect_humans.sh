#!/bin/bash

# ============================================================
#  detect_humans.sh — MacBook M2
#  Pull RTSP stream from Raspberry Pi and run YOLO detection.
#  Just run this script — nothing else needed.
# ============================================================

PI_IP="100.92.105.81"
STREAM_URL="rtsp://$PI_IP:8554/cam"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
DETECT_SCRIPT="$SCRIPT_DIR/detect_humans.py"

# Colours for terminal output
GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Colour

log()    { echo -e "${GREEN}[INFO]${NC}  $1"; }
warn()   { echo -e "${YELLOW}[WARN]${NC}  $1"; }
error()  { echo -e "${RED}[ERROR]${NC} $1"; }

echo ""
echo "=================================================="
echo "  Canon EOS 77D — Human Detection"
echo "  MacBook M2 · YOLOv8n · Apple MPS"
echo "=================================================="
echo ""

# ------------------------------------------------------------
# STEP 1: Check Tailscale is running on Mac
# ------------------------------------------------------------
log "Checking Tailscale..."
if ! command -v tailscale &>/dev/null; then
  error "Tailscale not found. Install from https://tailscale.com/download"
  exit 1
fi

TAILSCALE_STATUS=$(tailscale status 2>/dev/null | grep "$PI_IP")
if [ -z "$TAILSCALE_STATUS" ]; then
  warn "Pi ($PI_IP) not visible on Tailscale. Attempting to connect..."
  sudo tailscale up
  sleep 3
fi
log "Tailscale OK."

# ------------------------------------------------------------
# STEP 2: Ping the Pi to verify connection
# ------------------------------------------------------------
log "Pinging Raspberry Pi at $PI_IP..."
if ! ping -c 2 -W 2 "$PI_IP" &>/dev/null; then
  error "Cannot reach Pi at $PI_IP. Make sure:"
  echo "       1. Pi is powered on"
  echo "       2. Tailscale is running on the Pi"
  echo "       3. Both devices are on the same Tailscale account"
  exit 1
fi
log "Pi is reachable."

# ------------------------------------------------------------
# STEP 3: Check if RTSP stream is available
# ------------------------------------------------------------
log "Checking RTSP stream at $STREAM_URL ..."
if ! command -v ffprobe &>/dev/null; then
  warn "ffprobe not found. Skipping stream check. Install with: brew install ffmpeg"
else
  PROBE=$(ffprobe -v quiet -rtsp_transport tcp \
    -i "$STREAM_URL" -show_streams 2>&1 | grep "codec_type=video")
  if [ -z "$PROBE" ]; then
    error "RTSP stream not available at $STREAM_URL"
    echo "       Make sure on the Pi:"
    echo "       1. MediaMTX is running:  ./mediamtx"
    echo "       2. Stream is running:    ~/start_stream.sh"
    exit 1
  fi
  log "RTSP stream is live."
fi

# ------------------------------------------------------------
# STEP 4: Check Python and Ultralytics
# ------------------------------------------------------------
log "Checking Python environment..."
if ! command -v python3 &>/dev/null; then
  error "Python3 not found. Install from https://python.org"
  exit 1
fi

if ! python3 -c "import ultralytics" &>/dev/null; then
  warn "Ultralytics not installed. Installing now..."
  pip3 install ultralytics
  if [ $? -ne 0 ]; then
    error "Failed to install Ultralytics."
    exit 1
  fi
fi
log "Ultralytics OK."

# ------------------------------------------------------------
# STEP 5: Write detection script if it doesn't exist
# ------------------------------------------------------------
if [ ! -f "$DETECT_SCRIPT" ]; then
  log "Creating detect_humans.py..."
  cat > "$DETECT_SCRIPT" << 'PYEOF'
from ultralytics import YOLO
import sys

STREAM_URL = "rtsp://100.92.105.81:8554/cam"

print(f"\n[YOLO] Loading YOLOv8n model...")
model = YOLO("yolov8n.pt")

print(f"[YOLO] Connecting to stream: {STREAM_URL}")
print(f"[YOLO] Device: Apple M2 MPS GPU")
print(f"[YOLO] Detecting: Humans only (class 0)")
print(f"[YOLO] Press Q in the video window to quit.\n")

try:
    results = model.predict(
        source=STREAM_URL,
        classes=[0],        # person only
        device="mps",       # Apple M2 GPU
        stream=True,
        show=True,
        conf=0.5,
        imgsz=640,
        vid_stride=1
    )
    for r in results:
        humans = len(r.boxes) if r.boxes is not None else 0
        if humans > 0:
            print(f"[YOLO] Detected {humans} human(s)")

except KeyboardInterrupt:
    print("\n[YOLO] Stopped by user.")
    sys.exit(0)
PYEOF
fi

# ------------------------------------------------------------
# STEP 6: Launch detection
# ------------------------------------------------------------
echo ""
log "Starting human detection..."
log "Stream: $STREAM_URL"
log "Press Ctrl+C or Q in the video window to stop."
echo ""

python3 "$DETECT_SCRIPT"

echo ""
log "Detection session ended."
