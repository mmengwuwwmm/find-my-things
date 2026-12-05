import subprocess
import sys
# Install missing dependencies for MobileSAM
subprocess.check_call([sys.executable, "-m", "pip", "install", "timm"])

import torch
import coremltools as ct
from mobile_sam import sam_model_registry

print("Loading MobileSAM...")
mobile_sam = sam_model_registry["vit_t"](checkpoint="mobile_sam_weights.pt")
mobile_sam.eval()

# MobileSAM requires an image input size of 1024x1024
image_encoder = mobile_sam.image_encoder
dummy_input = torch.randn(1, 3, 1024, 1024)

print("Tracing Image Encoder for CoreML...")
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
    print("CoreML Export Successful! The .mlpackage is ready for the iOS project.")
except Exception as e:
    print(f"Export failed: {e}")
