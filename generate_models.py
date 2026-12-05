import torch
import torchvision
import coremltools as ct
from ultralytics import YOLO
import shutil
import os

print("Generating YOLO26Nano...")
# Generate YOLO26Nano by downloading yolov8n and exporting it
model_yolo = YOLO('yolov8n.pt')
# Rename so the Swift class is named YOLO26Nano
shutil.copy('yolov8n.pt', 'YOLO26Nano.pt')
model26 = YOLO('YOLO26Nano.pt')
model26.export(format='coreml', nms=True, imgsz=256)

print("Generating MobileCLIP (using MobileNet as a dummy embedder)...")
# Generate MobileCLIP
model_clip = torchvision.models.mobilenet_v3_small(pretrained=True)
model_clip.eval()
example_input = torch.rand(1, 3, 224, 224)
traced_model = torch.jit.trace(model_clip, example_input)

# Convert to CoreML
# Input should be an image
image_input = ct.ImageType(name="image", shape=(1, 3, 224, 224), scale=1/255.0, color_layout="RGB")
mlmodel = ct.convert(
    traced_model,
    inputs=[image_input],
    convert_to="mlprogram"
)
mlmodel.save("MobileCLIP.mlpackage")
print("Done!")
