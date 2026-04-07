# SETUP.md — Step-by-Step Installation Guide

> Follow these phases in order. Do not skip steps.

---

## Prerequisites

- Raspberry Pi 5 running Raspberry Pi OS (64-bit)
- Canon EOS 77D with USB cable
- MacBook M2 running macOS
- Internet connection on both devices
- Tailscale account (free) at https://tailscale.com

---

## Phase 0: Clean the Raspberry Pi

Before starting, clean up disk space on the Pi.

```bash
# Update all packages
sudo apt update && sudo apt upgrade -y

# Remove unused packages
sudo apt autoremove -y
sudo apt autoclean
sudo apt clean

# Clear system logs
sudo journalctl --vacuum-time=3d
sudo journalctl --vacuum-size=50M

# Clear temp files
sudo rm -rf /tmp/*
sudo rm -rf /var/tmp/*

# Clear pip cache
pip cache purge 2>/dev/null || true
rm -rf ~/.cache/pip

# Check disk space
df -h /
```

---

## Phase 1: Install gphoto2 on Raspberry Pi

```bash
sudo apt update
sudo apt install gphoto2 libgphoto2-dev ffmpeg -y
```

### Verify installation:
```bash
gphoto2 --version
```

Expected output includes:
```
gphoto2  2.5.28
libgphoto2  2.5.31
```

---

## Phase 2: Connect Canon EOS 77D

1. Set camera to **PTP mode**:
   - `Menu → Setup Menu → USB → select PTP`
2. Set mode dial to **Video/Movie mode**
3. Enable **Live View** on the camera
4. Connect USB cable from Canon to Pi

### Detect the camera:
```bash
gphoto2 --auto-detect
```

Expected output:
```
Canon EOS 77D    usb:004,002
```

### Kill processes that auto-grab the camera:
```bash
sudo killall gvfsd-gphoto2 2>/dev/null
sudo killall gvfs-gphoto2-volume-monitor 2>/dev/null
```

### Test live view:
```bash
gphoto2 --capture-movie --stdout > /dev/null
```
If it runs without errors (hangs = good), live view is working. Press `Ctrl+C` to stop.

---

## Phase 3: Install MediaMTX on Raspberry Pi

```bash
# Download MediaMTX for arm64
wget https://github.com/bluenviron/mediamtx/releases/download/v1.9.1/mediamtx_v1.9.1_linux_arm64v8.tar.gz

# Extract
tar -zxvf mediamtx_v1.9.1_linux_arm64v8.tar.gz
```

### Edit mediamtx.yml for low latency:

Open the config file:
```bash
nano mediamtx.yml
```

Set these values at the top:
```yaml
rtspAddress: :8554
readTimeout: 10s
writeTimeout: 10s
writeQueueSize: 512
```

Find the `paths:` section and set:
```yaml
paths:
  cam:
    source: publisher
    readBufferCount: 512
```

Save and exit: `Ctrl+X → Y → Enter`

---

## Phase 4: Install Tailscale on Both Devices

### On Raspberry Pi:
```bash
curl -fsSL https://tailscale.com/install.sh | sh
sudo tailscale up
```
Open the URL shown in terminal and log in to your Tailscale account.

### On MacBook M2:
Download from https://tailscale.com/download or Mac App Store.
Sign in with the **same Tailscale account**.

### Verify both devices are connected:
```bash
# Run on Pi
tailscale status
```

Expected output (all devices showing `-` not `offline`):
```
100.92.105.81   chickenwing            macOS  -
100.113.70.112  siddhants-macbook-air  macOS  -
```

### Get Pi's Tailscale IP:
```bash
tailscale ip -4
# Output: 100.92.105.81
```

---

## Phase 5: Create Streaming Script on Pi

```bash
nano ~/stream.sh
```

Paste:
```bash
#!/bin/bash

# Kill camera-grabbing processes
sudo killall gvfsd-gphoto2 2>/dev/null
sudo killall gvfs-gphoto2-volume-monitor 2>/dev/null

# Pipe gphoto2 live view into FFmpeg and push to MediaMTX
gphoto2 --capture-movie --stdout | \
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
  rtsp://localhost:8554/cam
```

Make executable:
```bash
chmod +x ~/stream.sh
```

---

## Phase 6: Install Ultralytics on MacBook M2

```bash
pip3 install ultralytics
```

---

## Phase 7: Create Detection Script on MacBook

```bash
nano ~/detect_humans.py
```

Paste:
```python
from ultralytics import YOLO

model = YOLO("yolov8n.pt")

results = model.predict(
    source="rtsp://100.92.105.81:8554/cam",
    classes=[0],           # 0 = person only
    device="mps",          # M2 GPU via Apple Metal
    stream=True,
    show=True,
    conf=0.5,
    imgsz=640,
    vid_stride=1
)

for r in results:
    pass
```

Save: `Ctrl+X → Y → Enter`

---

## Phase 8: Run Everything

### Step 1 — On Pi, Terminal 1:
```bash
./mediamtx
```

### Step 2 — On Pi, Terminal 2:
```bash
~/stream.sh
```

### Step 3 — On MacBook:
```bash
python3 ~/detect_humans.py
```

A window will open on your MacBook showing the live Canon feed with human detection bounding boxes.

---

## Verify Stream Without YOLO (Optional)

Test the raw stream on MacBook before running detection:
```bash
ffplay -fflags nobuffer -flags low_delay -framedrop rtsp://100.92.105.81:8554/cam
```

Install ffplay if missing:
```bash
brew install ffmpeg
```
