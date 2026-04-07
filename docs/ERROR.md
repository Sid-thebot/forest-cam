# ERROR.md — Common Errors & Fixes

---

## Raspberry Pi Errors

---

### Camera Not Detected

**Error:**
```
gphoto2 --auto-detect
# Shows empty list or wrong device
```

**Fixes:**
1. Make sure USB cable is firmly connected
2. Set Canon to PTP mode: `Menu → Setup → USB → PTP`
3. Kill USB-grabbing processes:
```bash
sudo killall gvfsd-gphoto2 2>/dev/null
sudo killall gvfs-gphoto2-volume-monitor 2>/dev/null
```
4. Re-run: `gphoto2 --auto-detect`

---

### Could Not Claim the USB Device

**Error:**
```
*** Error (-53: 'Could not claim the USB device') ***
```

**Fix:**
```bash
sudo killall gvfsd-gphoto2 2>/dev/null
sudo killall gvfs-gphoto2-volume-monitor 2>/dev/null
# Wait 2 seconds, then retry
```

If it persists, unplug and replug the USB cable, then retry.

---

### Movie Capture Not Supported

**Error:**
```
Movie capture not supported
```

**Fixes:**
1. Set camera mode dial to **Video/Movie mode** (movie camera icon)
2. Enable Live View on the Canon
3. Make sure the lens is attached and autofocus is not hunting

---

### FFmpeg: No Such File or Directory (pipe)

**Error:**
```
pipe:0: No such file or directory
```

**Fix:**
Make sure `gphoto2` is actually producing output before piping. Test:
```bash
gphoto2 --capture-movie --stdout > /dev/null
```
If this fails, fix the camera connection first before running the full pipeline.

---

### FFmpeg: Connection Refused (RTSP)

**Error:**
```
rtsp://localhost:8554/cam: Connection refused
```

**Fix:**
MediaMTX is not running. Start it first in a separate terminal:
```bash
./mediamtx
```
Then run the FFmpeg stream command.

---

### MediaMTX: Address Already in Use

**Error:**
```
listen tcp :8554: bind: address already in use
```

**Fix:**
A previous MediaMTX instance is still running. Kill it:
```bash
pkill mediamtx
# Wait 2 seconds
./mediamtx
```

---

### gphoto2: Pipe Broken / Stream Stops Unexpectedly

**Symptom:**
Stream runs for a while then stops. Terminal shows:
```
Movie capture finished (XXXX frames)
```

**Causes & Fixes:**
1. Canon's battery died — charge or use AC adapter
2. Canon auto-powered off — disable auto power off in camera settings: `Menu → Setup → Auto Power Off → Disable`
3. USB cable disconnected — check cable
4. Camera overheated — let it cool down

---

## MacBook M2 Errors

---

### ffplay: Command Not Found

**Error:**
```
zsh: command not found: ffplay
```

**Fix:**
```bash
brew install ffmpeg
```

If Homebrew is not installed:
```bash
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
brew install ffmpeg
```

---

### pip: Command Not Found

**Error:**
```
zsh: command not found: pip
```

**Fix:**
```bash
pip3 install ultralytics
```

---

### YOLO: MPS Not Available

**Error:**
```
UserWarning: MPS device not available, falling back to CPU
```

**Fix:**
Make sure you are on macOS 12.3+ and PyTorch is up to date:
```bash
pip3 install --upgrade torch ultralytics
```

Verify MPS is available:
```python
import torch
print(torch.backends.mps.is_available())  # Should print True
```

---

### YOLO: Could Not Connect to Stream

**Error:**
```
cv2.error: VIDEOIO ERROR: ...
# or
Failed to open rtsp://100.92.105.81:8554/cam
```

**Checklist:**
1. Is MediaMTX running on Pi? → `./mediamtx`
2. Is the FFmpeg stream running on Pi? → `~/stream.sh`
3. Is Tailscale connected on both devices? → `tailscale status`
4. Test with ffplay first:
```bash
ffplay -fflags nobuffer rtsp://100.92.105.81:8554/cam
```

---

### Tailscale: MacBook Showing Offline

**Symptom:**
```
tailscale status
# siddhants-macbook-air   macOS  offline, last seen Xm ago
```

**Fix on MacBook:**
```bash
sudo tailscale up
```
Or click the Tailscale menu bar icon → ensure it shows **Connected** (not Paused or Disconnected).

---

### Tailscale: Not Installed on Pi

**Error:**
```
bash: tailscale: command not found
```

**Fix:**
```bash
curl -fsSL https://tailscale.com/install.sh | sh
sudo tailscale up
```

---

## Quick Diagnostic Checklist

Run through this list if something is not working:

```bash
# On Pi — check all services
gphoto2 --auto-detect          # Camera detected?
tailscale status                # Both devices online?
pgrep mediamtx                  # MediaMTX running?

# On MacBook — test stream directly
ffplay -fflags nobuffer -flags low_delay rtsp://100.92.105.81:8554/cam
```

---

## Known Limitations

| Limitation | Detail |
|---|---|
| Canon battery drain | Live view uses significant power; use AC adapter for long sessions |
| Latency spikes | If internet connection is poor, latency can exceed 500ms |
| Single client | MediaMTX default config serves one client at a time on `/cam` path |
| No audio | gphoto2 live view captures video only, no audio stream |
| Canon overheating | EOS 77D will shut down Live View after ~30 min to prevent overheating |
