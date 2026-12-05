import torch
import coremltools as ct
import sys

# MobileSAM uses the Segment Anything architecture with a TinyViT image encoder
try:
    from mobile_sam import sam_model_registry, SamPredictor
except ImportError:
    import subprocess
    print("Installing MobileSAM...")
    subprocess.check_call([sys.executable, "-m", "pip", "install", "git+https://github.com/ChaoningZhang/MobileSAM.git"])
    from mobile_sam import sam_model_registry, SamPredictor

print("Loading MobileSAM...")
model_type = "vit_t"
sam_checkpoint = "mobile_sam_weights.pt"
device = "cpu"

mobile_sam = sam_model_registry[model_type](checkpoint=sam_checkpoint)
mobile_sam.to(device=device)
mobile_sam.eval()

print("Tracing Image Encoder for CoreML...")
# The image encoder is the heavy part we need to run on the Neural Engine
image_encoder = mobile_sam.image_encoder
dummy_input = torch.randn(1, 3, 1024, 1024)

try:
    traced_encoder = torch.jit.trace(image_encoder, dummy_input)
    print("Tracing successful!")
    
    print("Converting to CoreML...")
    image_input = ct.ImageType(name="image", shape=(1, 3, 1024, 1024), scale=1/255.0, color_layout="RGB")
    mlmodel = ct.convert(
        traced_encoder,
        inputs=[image_input],
        convert_to="mlprogram"
    )
    mlmodel.save("MobileSAM_Encoder.mlpackage")
    print("CoreML Export Successful!")
except Exception as e:
    print(f"Export failed: {e}")
