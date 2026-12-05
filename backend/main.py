from fastapi import FastAPI, File, UploadFile, HTTPException, Query
from fastapi.middleware.cors import CORSMiddleware
from ultralytics import YOLO
import io
from PIL import Image
import numpy as np

app = FastAPI(title="Find My Things Backend - YOLO26")

# Allow requests from the frontend
app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

# Dictionary to hold the loaded models
models = {}

def get_model(size: str):
    """Dynamically load or retrieve a cached YOLO model based on size (n, s, m)."""
    if size not in ["n", "s", "m"]:
        size = "n" # Default to nano
    
    model_name = f"yolo26{size}.pt"
    
    if size not in models:
        try:
            print(f"Loading model {model_name}...")
            models[size] = YOLO(model_name)
        except Exception as e:
            print(f"Failed to load {model_name}. Ensure it's in this directory. Error: {e}")
            print(f"Falling back to standard yolov8{size}.pt for testing purposes...")
            try:
                models[size] = YOLO(f"yolov8{size}.pt")
            except Exception as fallback_e:
                print(f"Fallback failed: {fallback_e}")
                return None
                
    return models.get(size)

@app.get("/")
def read_root():
    return {"message": "Find My Things API is running with YOLO26 engine. Use /identify-object to process images."}

@app.post("/identify-object")
async def identify_object(
    file: UploadFile = File(...), 
    model_size: str = Query("n", description="Model size: n (nano), s (small), m (medium)")
):
    model = get_model(model_size)
    if not model:
        raise HTTPException(status_code=500, detail=f"YOLO model of size '{model_size}' could not be initialized.")

    if not file.content_type.startswith("image/"):
        raise HTTPException(status_code=400, detail="File provided is not an image.")

    try:
        # Read the uploaded image
        contents = await file.read()
        
        with open("backend_log.txt", "a") as log_file:
            log_file.write(f"Received request from phone. Processing frame...\n")

        image = Image.open(io.BytesIO(contents)).convert("RGB")
        image.save("latest_upload.jpg")
        
        # Perform object detection
        results = model(image)
        
        # Extract all predictions above a certain confidence threshold
        if not results or len(results[0].boxes) == 0:
            with open("backend_log.txt", "a") as log_file:
                log_file.write(f"  -> Processed: No objects detected.\n")
            return {"status": "success", "result": "[]"}
            
        boxes = results[0].boxes
        detected_objects = []
        
        # Lower confidence threshold to capture more items in the background
        conf_threshold = 0.25 if model_size == "n" else 0.20
        
        with open("backend_log.txt", "a") as log_file:
            log_file.write(f"Detected items:\n")
            for box in boxes:
                confidence = float(box.conf[0].item())
                if confidence > conf_threshold:
                    class_id = int(box.cls[0].item())
                    object_name = model.names[class_id]
                    
                    obj_dict = {
                        "name": object_name.capitalize(),
                        "category": "Detected Object",
                        "description": f"Detected {object_name} with {confidence:.2%} confidence",
                        "suggested_location": "General Storage",
                        "boundingBox": [box.xyxy[0][0].item(), box.xyxy[0][1].item(), box.xyxy[0][2].item(), box.xyxy[0][3].item()]
                    }
                    detected_objects.append(obj_dict)
                    log_file.write(f" - {object_name.capitalize()} ({confidence:.2%})\n")
        
        import json
        result_json = json.dumps(detected_objects)

        return {"status": "success", "result": result_json}

    except Exception as e:
         with open("backend_log.txt", "a") as log_file:
            log_file.write(f"Error processing image: {str(e)}\n")
         raise HTTPException(status_code=500, detail=f"Error processing image: {str(e)}")

if __name__ == "__main__":
    import uvicorn
    uvicorn.run(app, host="0.0.0.0", port=8000)
