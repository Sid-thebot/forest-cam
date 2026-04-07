# Canon EOS 77D → Raspberry Pi 5 → MacBook M2
## Live Human Detection via RTSP Stream

> Stream live video from a Canon DSLR over the internet using a secure VPN tunnel and run real-time YOLO human detection on a MacBook M2.

---

## What This Project Does

```
Canon EOS 77D (USB) → Raspberry Pi 5 → Tailscale VPN → MacBook M2 (YOLO Human Detection)
```

- Canon EOS 77D connected to Raspberry Pi 5 via USB cable
- Pi captures live video using `gphoto2` and encodes it with `FFmpeg`
- `MediaMTX` serves the video as an RTSP stream
- `Tailscale` creates a secure mesh VPN tunnel over the internet
- MacBook M2 pulls the RTSP stream and runs YOLOv8 human detection using Apple MPS (GPU)

---

## Hardware Used

| Device | Role |
|---|---|
| Canon EOS 77D | Video source (USB tethered) |
| Raspberry Pi 5 | Stream encoder & broadcaster |
| MacBook M2 | YOLO inference & display |
| USB Cable | DSLR to Pi connection |

---

## Software Stack

| Tool | Purpose | Runs On |
|---|---|---|
| gphoto2 2.5.28 | DSLR USB capture | Raspberry Pi 5 |
| FFmpeg | Video encoding (H.264) | Raspberry Pi 5 |
| MediaMTX v1.9.1 | RTSP stream server | Raspberry Pi 5 |
| Tailscale 1.96.4 | Secure VPN tunnel | Pi + MacBook |
| Ultralytics YOLOv8 | Human detection | MacBook M2 |
| Python 3 | Detection script runtime | MacBook M2 |

---

## Quick Start

### On Raspberry Pi
```bash
# Terminal 1 - Start RTSP server
./mediamtx

# Terminal 2 - Start streaming
sudo killall gvfsd-gphoto2 2>/dev/null
sudo killall gvfs-gphoto2-volume-monitor 2>/dev/null

gphoto2 --capture-movie --stdout | \
ffmpeg -i pipe:0 -vcodec libx264 -preset ultrafast \
  -tune zerolatency -b:v 2000k -bufsize 500k \
  -maxrate 2500k -pix_fmt yuv420p \
  -f rtsp -rtsp_transport tcp \
  rtsp://localhost:8554/cam
```

### On MacBook M2
```bash
python3 ~/detect_humans.py
```

---

## Network Details

| Device | Tailscale IP |
|---|---|
| Raspberry Pi 5 (ChickenWing) | 100.92.105.81 |
| MacBook Air (siddhants-macbook-air) | 100.113.70.112 |
| iPhone 13 | 100.98.240.122 |

**Stream URL:** `rtsp://100.92.105.81:8554/cam`

---

## Expected Latency

| Stage | Time |
|---|---|
| gphoto2 capture + FFmpeg encode | ~50–80ms |
| Tailscale VPN tunnel | ~10–30ms |
| YOLO inference on M2 MPS | ~15–25ms |
| **Total end-to-end** | **~80–150ms** |

---

## Project Files

| File | Description |
|---|---|
| `README.md` | This file — project overview |
| `SETUP.md` | Step-by-step installation guide |
| `TECHNICAL_DETAILS.md` | Architecture, configs, and tuning |
| `ERROR.md` | Common errors and fixes |
| `detect_humans.py` | YOLO detection script (MacBook) |
| `stream.sh` | Streaming script (Raspberry Pi) |
