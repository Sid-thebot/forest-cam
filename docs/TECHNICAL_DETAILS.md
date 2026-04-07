# TECHNICAL_DETAILS.md — Architecture & Configuration

---

## System Architecture

```
┌─────────────────────────────────────────────────────────────────┐
│                        RASPBERRY PI 5                           │
│                                                                 │
│  Canon EOS 77D                                                  │
│  (USB PTP mode)                                                 │
│       │                                                         │
│       ▼                                                         │
│   gphoto2                                                       │
│  --capture-movie                                                │
│  --stdout                                                       │
│       │  (raw MJPEG pipe)                                       │
│       ▼                                                         │
│    FFmpeg                                                       │
│  -preset ultrafast                                              │
│  -tune zerolatency       ──────► MediaMTX :8554                │
│  -vcodec libx264                  (RTSP Server)                 │
│                                        │                        │
└────────────────────────────────────────│────────────────────────┘
                                         │
                                   Tailscale VPN
                                 (100.92.105.81)
                                         │
                                         ▼
┌─────────────────────────────────────────────────────────────────┐
│                        MACBOOK M2                               │
│                                                                 │
│   Ultralytics YOLOv8n                                           │
│   source = rtsp://100.92.105.81:8554/cam                        │
│   device = mps  (Apple Metal GPU)                               │
│   classes = [0]  (persons only)                                 │
│       │                                                         │
│       ▼                                                         │
│   Live window with bounding boxes                               │
└─────────────────────────────────────────────────────────────────┘
```

---

## Component Details

### gphoto2
- Version: 2.5.28
- Role: Interfaces with Canon EOS 77D over USB using PTP protocol
- Key flag: `--capture-movie --stdout` pipes raw video frames to stdout
- Canon detected as: `usb:004,002`
- Known issue: `gvfsd-gphoto2` and `gvfs-gphoto2-volume-monitor` auto-claim the USB device and must be killed before use

### FFmpeg
- Role: Encodes raw MJPEG pipe from gphoto2 into H.264 RTSP stream
- Low latency flags explained:

| Flag | Value | Purpose |
|---|---|---|
| `-vcodec` | `libx264` | H.264 software encoder |
| `-preset` | `ultrafast` | Fastest encode, minimal CPU delay |
| `-tune` | `zerolatency` | Disables encode buffering |
| `-b:v` | `2000k` | Target bitrate |
| `-bufsize` | `500k` | Small buffer = less latency |
| `-maxrate` | `2500k` | Peak bitrate cap |
| `-pix_fmt` | `yuv420p` | Standard pixel format for compatibility |
| `-rtsp_transport` | `tcp` | Reliable transport over internet |

### MediaMTX v1.9.1
- Role: RTSP server that receives FFmpeg's output and serves it to clients
- Stream path: `/cam`
- Full stream URL: `rtsp://localhost:8554/cam` (local) / `rtsp://100.92.105.81:8554/cam` (remote)
- Low latency config:
```yaml
rtspAddress: :8554
readTimeout: 10s
writeTimeout: 10s
writeQueueSize: 512

paths:
  cam:
    source: publisher
    readBufferCount: 512
```

### Tailscale
- Version: 1.96.4
- Role: Zero-config mesh VPN — makes Pi and MacBook appear on the same local network over the internet
- No port forwarding required
- No firewall rules needed
- Tailscale account: sid.thebot28@

| Device | Hostname | Tailscale IP | OS |
|---|---|---|---|
| Raspberry Pi 5 | ChickenWing | 100.92.105.81 | Linux |
| MacBook Air | siddhants-macbook-air | 100.113.70.112 | macOS |
| iPhone 13 | iphone-13 | 100.98.240.122 | iOS |

### YOLOv8n (Ultralytics)
- Model: `yolov8n.pt` (nano — fastest inference)
- Framework: Ultralytics
- Device: `mps` (Apple Metal Performance Shaders — uses M2 GPU)
- Detection class: `0` (person only — all other COCO classes ignored)
- Confidence threshold: `0.5`
- Input size: `640x640`
- Stream mode: `True` (generator-based, memory efficient)

---

## Latency Budget

| Stage | Min | Typical | Max |
|---|---|---|---|
| gphoto2 USB capture | 10ms | 20ms | 40ms |
| FFmpeg H.264 encode | 30ms | 50ms | 80ms |
| MediaMTX buffer | 5ms | 10ms | 20ms |
| Tailscale tunnel | 5ms | 20ms | 50ms |
| YOLO M2 inference | 10ms | 18ms | 30ms |
| Display render | 5ms | 8ms | 15ms |
| **Total** | **65ms** | **126ms** | **235ms** |

---

## Pi 5 Home Directory Structure (Post-Cleanup)

```
/home/chicken-briyani/
├── .bash_history
├── .bashrc
├── .bash_logout
├── .profile
├── .ssh/              ← SSH keys (do not touch)
├── .gphoto/           ← gphoto2 config
├── .cache/
├── .local/
├── mediamtx           ← MediaMTX binary
├── mediamtx.yml       ← MediaMTX config
└── stream.sh          ← Streaming script
```

---

## MacBook M2 Scripts

### detect_humans.py
```python
from ultralytics import YOLO

model = YOLO("yolov8n.pt")

results = model.predict(
    source="rtsp://100.92.105.81:8554/cam",
    classes=[0],
    device="mps",
    stream=True,
    show=True,
    conf=0.5,
    imgsz=640,
    vid_stride=1
)

for r in results:
    pass
```

---

## Why These Specific Choices

### Why Tailscale over port forwarding?
Port forwarding exposes your Pi directly to the public internet. Tailscale creates an encrypted peer-to-peer tunnel — no open ports, no firewall rules, works behind NAT.

### Why RTSP over MJPEG?
RTSP with H.264 uses ~80% less bandwidth than MJPEG and has lower latency over the internet. MJPEG sends full JPEG frames; H.264 only sends differences between frames.

### Why MediaMTX over custom Python?
MediaMTX is a single pre-compiled binary with zero dependencies. It handles RTSP, reconnection, buffering, and multiple client connections out of the box.

### Why gphoto2 over V4L2?
The Canon EOS 77D is not a UVC webcam — it does not appear as `/dev/video0`. It uses PTP/USB protocol, which only gphoto2 (and similar DSLR tools) can interface with natively.

### Why MPS on MacBook M2?
Apple Silicon's GPU is exposed to PyTorch via Metal Performance Shaders (MPS). YOLOv8 inference on MPS is approximately 3–5x faster than CPU inference on the same machine.
