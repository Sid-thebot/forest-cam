from ultralytics import YOLO

model = YOLO("yolov8n.pt")

results = model.predict(
    source="rtsp://100.92.105.81:8554/cam",
    classes=[0],           # 0 = person only
    device="mps",          # M2 GPU acceleration
    stream=True,
    show=True,
    conf=0.5,
    imgsz=640,
    vid_stride=1
)

for r in results:
    pass
