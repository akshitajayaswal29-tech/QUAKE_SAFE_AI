# QUAKE SAFE — OpenVINO integration

## What this adds
- Keeps the existing FastAPI earthquake endpoints and frontend.
- Loads the supplied SqueezeNet 1.1 ONNX model with Intel OpenVINO.
- Adds `GET /ai-status` to check whether the model loaded.
- Adds `POST /classify-image` to classify a screenshot/image uploaded by Godot.

**Important limitation:** SqueezeNet 1.1 is a pretrained ImageNet image classifier.
It does not predict earthquake magnitude, seismic risk, structural damage, or
whether a player's safety action is correct. Its predictions are generic visual
categories. Treat this as a visual-inference demonstration unless you train or
fine-tune a model on your own earthquake-game images/classes.

## 1. Install and run (Windows PowerShell)
Open a terminal in this folder and run:

```powershell
py -m venv .venv
.\.venv\Scripts\Activate.ps1
pip install -r requirements.txt
uvicorn main:app --host 127.0.0.1 --port 8000
```

If PowerShell blocks activation, run:
```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
.\.venv\Scripts\Activate.ps1
```

## 2. Verify
Open these in a browser:
- `http://127.0.0.1:8000/` — backend status
- `http://127.0.0.1:8000/ai-status` — OpenVINO/model status
- `http://127.0.0.1:8000/docs` — interactive API page

In `/docs`, test `POST /classify-image` by uploading a JPG/PNG screenshot.

## 3. Godot connection
Add an `HTTPRequest` node to the scene. The Godot project source was not included
in the upload (only a compiled `.exe` was supplied), so the exact scene path and
existing scripts cannot be patched yet.

The endpoint expects `multipart/form-data` with one field named `image`.
Godot 4 example for building the multipart body:

```gdscript
func send_screenshot_to_ai(image: Image) -> void:
    var png_bytes: PackedByteArray = image.save_png_to_buffer()
    var boundary = "GodotOpenVINOFormBoundary"
    var body = PackedByteArray()

    body.append_array(("--" + boundary + "\\r\\n").to_utf8_buffer())
    body.append_array(("Content-Disposition: form-data; name=\\"image\\"; filename=\\"game.png\\"\\r\\n").to_utf8_buffer())
    body.append_array("Content-Type: image/png\\r\\n\\r\\n".to_utf8_buffer())
    body.append_array(png_bytes)
    body.append_array(("\\r\\n--" + boundary + "--\\r\\n").to_utf8_buffer())

    var headers = PackedStringArray([
        "Content-Type: multipart/form-data; boundary=" + boundary
    ])
    $HTTPRequest.request_raw(
        "http://127.0.0.1:8000/classify-image",
        headers,
        HTTPClient.METHOD_POST,
        body
    )
```

Connect the `HTTPRequest.request_completed` signal and parse the JSON response.
The `predictions` array contains the top five ImageNet classes and confidence
values. Do not use generic ImageNet predictions as real emergency instructions.

## Files still needed for direct Godot integration
Upload the original Godot project folder as a ZIP (must include `project.godot`,
`.gd` scripts, and `.tscn` scenes). A compiled `.exe` cannot be edited to add
the HTTP request logic.

## Analyze a video directly
After installing updated requirements and restarting the backend, open `http://127.0.0.1:8000/docs`, find `POST /analyze-video`, click **Try it out**, upload the MP4 in the `video` field, then click **Execute**. The API samples up to 10 frames across the video and runs SqueezeNet through OpenVINO on each sampled frame. This is sampled-frame classification, not continuous real-time video understanding.
