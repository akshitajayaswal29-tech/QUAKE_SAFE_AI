
from fastapi import FastAPI, HTTPException
import json
from fastapi.middleware.cors import CORSMiddleware
from urllib.request import urlopen
from urllib.error import URLError, HTTPError
from risk_analysis import analyze_earthquake
from fastapi import UploadFile, File
import cv2
import tempfile
import os
from openvino_inference import SqueezeNetClassifier

app = FastAPI(title="QUAKE SAFE AI Backend")
app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_methods=["*"],
    allow_headers=["*"],
)


@app.get("/")
def home():
    return {
        "message": "QUAKE SAFE AI Backend is running!"
    }


@app.get("/earthquake")
def earthquake_status(
    magnitude: float,
    location: str,
    latitude: float,
    longitude: float
):
    if magnitude < 3.0:
        severity = "Low"
        alert = "No major threat detected"

    elif magnitude < 5.0:
        severity = "Moderate"
        alert = "Stay alert and monitor updates"

    elif magnitude < 7.0:
        severity = "High"
        alert = "Move to a safer location if needed"

    else:
        severity = "Severe"
        alert = "Follow official emergency safety instructions"

    return {
        "magnitude": magnitude,
        "severity": severity,
        "location": location,
        "latitude": latitude,
        "longitude": longitude,
        "alert": alert
    }

@app.get("/recent-earthquakes")
def recent_earthquakes():

    url = (
        "https://earthquake.usgs.gov/fdsnws/event/1/query"
        "?format=geojson"
        "&limit=10"
        "&minmagnitude=2.5"
        "&orderby=time"
    )

    try:
        with urlopen(url, timeout=15) as response:
            data = json.loads(response.read().decode("utf-8"))

    except (URLError, HTTPError, TimeoutError):
        raise HTTPException(
            status_code=502,
            detail="Unable to fetch earthquake data from USGS"
        )

    features = data.get("features", [])
    events = []

    for feature in features:
        properties = feature.get("properties", {})
        geometry = feature.get("geometry", {})
        coordinates = geometry.get("coordinates", [])

        if len(coordinates) >= 3:
            events.append({
                "magnitude": properties.get("mag"),
                "location": properties.get("place"),
                "longitude": coordinates[0],
                "latitude": coordinates[1],
                "depth_km": coordinates[2],
                "time": properties.get("time")
            })

    return {
        "source": "USGS",
        "count": len(events),
        "earthquakes": events
    }

@app.get("/analyze-risk")
def analyze_risk(magnitude: float, depth_km: float):

    result = analyze_earthquake(magnitude, depth_km)

    return {
        "magnitude": magnitude,
        "depth_km": depth_km,
        "analysis": result
    }


@app.get("/analyzed-earthquakes")
def analyzed_earthquakes():

    url = (
        "https://earthquake.usgs.gov/fdsnws/event/1/query"
        "?format=geojson"
        "&limit=10"
        "&minmagnitude=2.5"
        "&orderby=time"
    )

    try:
        with urlopen(url, timeout=15) as response:
            data = json.loads(response.read().decode("utf-8"))

    except (URLError, HTTPError, TimeoutError):
        raise HTTPException(
            status_code=502,
            detail="Unable to fetch earthquake data"
        )

    events = []

    for feature in data.get("features", []):

        properties = feature.get("properties", {})
        coordinates = feature.get("geometry", {}).get("coordinates", [])

        if len(coordinates) >= 3:

            magnitude = properties.get("mag")
            depth_km = coordinates[2]

            if magnitude is not None:

                analysis = analyze_earthquake(
                    magnitude,
                    depth_km
                )

                events.append({
                    "magnitude": magnitude,
                    "location": properties.get("place"),
                    "latitude": coordinates[1],
                    "longitude": coordinates[0],
                    "depth_km": depth_km,
                    "risk_analysis": analysis
                })

    return {
        "source": "USGS",
        "count": len(events),
        "analyzed_earthquakes": events
    }


@app.get("/earthquakes-near-location")
def earthquakes_near_location(
    latitude: float,
    longitude: float,
    radius_km: float = 100.0,
    min_magnitude: float = 2.5
):

    url = (
        "https://earthquake.usgs.gov/fdsnws/event/1/query"
        f"?format=geojson"
        f"&latitude={latitude}"
        f"&longitude={longitude}"
        f"&maxradiuskm={radius_km}"
        f"&minmagnitude={min_magnitude}"
        f"&limit=20"
        f"&orderby=time"
    )

    try:
        with urlopen(url, timeout=15) as response:
            data = json.loads(response.read().decode("utf-8"))

    except (URLError, HTTPError, TimeoutError):
        raise HTTPException(
            status_code=502,
            detail="Unable to fetch earthquake data"
        )

    events = []

    for feature in data.get("features", []):

        properties = feature.get("properties", {})
        coordinates = feature.get("geometry", {}).get("coordinates", [])

        if len(coordinates) >= 3:

            magnitude = properties.get("mag")
            depth_km = coordinates[2]

            analysis = None

            if magnitude is not None:
                analysis = analyze_earthquake(
                    magnitude,
                    depth_km
                )

            events.append({
                "magnitude": magnitude,
                "location": properties.get("place"),
                "latitude": coordinates[1],
                "longitude": coordinates[0],
                "depth_km": depth_km,
                "time": properties.get("time"),
                "risk_analysis": analysis
            })

    return {
        "source": "USGS",
        "search_center": {
            "latitude": latitude,
            "longitude": longitude
        },
        "radius_km": radius_km,
        "count": len(events),
        "earthquakes": events
    }


# ==========================================
# QUAKE SAFE GAME + WEBSITE INTEGRATION
# ==========================================

from fastapi import Body

# Temporary storage for the latest game result.
# For a multi-user deployment, replace this with a database.
latest_game_feedback = {
    "session_id": None,
    "feedback": None,
    "game_data": None
}


@app.post("/feedback")
def receive_game_feedback(data: dict = Body(...)):

    # Receive gameplay information from Godot
    session_id = data.get("session_id", "demo-session")

    # TODO: Your teammate will connect OpenVINO inference here.
    feedback = (
        "Game performance received successfully. "
        "OpenVINO AI feedback is not connected yet."
    )

    latest_game_feedback["session_id"] = session_id
    latest_game_feedback["feedback"] = feedback
    latest_game_feedback["game_data"] = data

    return {
        "status": "success",
        "session_id": session_id,
        "feedback": feedback
    }


@app.get("/feedback/latest")
def get_latest_feedback():

    if latest_game_feedback["feedback"] is None:
        return {
            "status": "waiting",
            "message": "No game feedback available yet."
        }

    return {
        "status": "success",
        "session_id": latest_game_feedback["session_id"],
        "feedback": latest_game_feedback["feedback"],
        "game_data": latest_game_feedback["game_data"]
    }


# ==========================================
# INTEL OPENVINO + SQUEEZENET IMAGE CLASSIFIER
# ==========================================

_classifier = None

def get_classifier():
    global _classifier
    if _classifier is None:
        try:
            _classifier = SqueezeNetClassifier()
        except Exception as exc:
            raise HTTPException(
                status_code=503,
                detail=f"OpenVINO model could not be loaded: {exc}"
            )
    return _classifier


@app.get("/ai-status")
def ai_status():
    try:
        classifier = get_classifier()
        return {
            "status": "ready",
            "runtime": "Intel OpenVINO",
            "model": "SqueezeNet 1.1 ONNX",
            "device": classifier.device
        }
    except HTTPException as exc:
        return {
            "status": "not_ready",
            "runtime": "Intel OpenVINO",
            "detail": exc.detail
        }


@app.post("/classify-image")
async def classify_image(image: UploadFile = File(...)):
    """
    Send a screenshot or image from the Godot game as multipart/form-data
    with the field name 'image'. Returns the top ImageNet predictions.
    """
    if not image.content_type or not image.content_type.startswith("image/"):
        raise HTTPException(status_code=415, detail="Please upload an image file.")

    raw = await image.read()
    if not raw:
        raise HTTPException(status_code=400, detail="Uploaded image is empty.")
    if len(raw) > 10 * 1024 * 1024:
        raise HTTPException(status_code=413, detail="Image must be 10 MB or smaller.")

    try:
        result = get_classifier().predict(raw)
    except ValueError as exc:
        raise HTTPException(status_code=400, detail=str(exc))
    except Exception as exc:
        raise HTTPException(status_code=500, detail=f"Inference failed: {exc}")

    return {
        "status": "success",
        "runtime": "Intel OpenVINO",
        "model": "SqueezeNet 1.1",
        "note": "SqueezeNet is an ImageNet image classifier; these are visual class predictions, not earthquake-risk predictions.",
        "predictions": result
    }


@app.post("/analyze-video")
async def analyze_video(video: UploadFile = File(...)):
    """Sample up to 10 frames from an uploaded video and classify each with OpenVINO SqueezeNet."""
    filename = (video.filename or "").lower()
    allowed_extensions = (".mp4", ".avi", ".mov", ".mkv", ".webm")
    if not filename.endswith(allowed_extensions):
        raise HTTPException(status_code=415, detail="Upload MP4, AVI, MOV, MKV, or WEBM.")
    raw = await video.read()
    if not raw:
        raise HTTPException(status_code=400, detail="Uploaded video is empty.")
    if len(raw) > 50 * 1024 * 1024:
        raise HTTPException(status_code=413, detail="Video must be 50 MB or smaller.")
    suffix = next((ext for ext in allowed_extensions if filename.endswith(ext)), ".mp4")
    temp_path = None
    capture = None
    try:
        with tempfile.NamedTemporaryFile(delete=False, suffix=suffix) as f:
            f.write(raw)
            temp_path = f.name
        capture = cv2.VideoCapture(temp_path)
        if not capture.isOpened():
            raise HTTPException(status_code=400, detail="Could not open/decode this video.")
        fps = capture.get(cv2.CAP_PROP_FPS)
        frame_count = int(capture.get(cv2.CAP_PROP_FRAME_COUNT))
        duration = frame_count / fps if fps and fps > 0 else 0.0
        sample_count = min(10, max(1, frame_count))
        positions = np.linspace(0, max(0, frame_count - 1), num=sample_count, dtype=int) if frame_count > 0 else [0]
        classifier = get_classifier()
        results = []
        for frame_number in positions:
            capture.set(cv2.CAP_PROP_POS_FRAMES, int(frame_number))
            ok, frame = capture.read()
            if not ok:
                continue
            ok, encoded = cv2.imencode(".jpg", frame)
            if not ok:
                continue
            results.append({
                "frame_number": int(frame_number),
                "timestamp_seconds": round(float(frame_number / fps), 2) if fps and fps > 0 else None,
                "predictions": classifier.predict(encoded.tobytes())
            })
        if not results:
            raise HTTPException(status_code=400, detail="No readable frames found in the video.")
        return {
            "status": "success",
            "runtime": "Intel OpenVINO",
            "model": "SqueezeNet 1.1",
            "analysis": "Sampled video-frame image classification",
            "video": {"filename": video.filename, "duration_seconds": round(float(duration), 2), "frames_sampled": len(results)},
            "note": "Generic ImageNet visual classifications only; this does not predict earthquake risk or structural damage.",
            "frame_results": results
        }
    except HTTPException:
        raise
    except Exception as exc:
        raise HTTPException(status_code=500, detail=f"Video analysis failed: {exc}")
    finally:
        if capture is not None:
            capture.release()
        if temp_path and os.path.exists(temp_path):
            os.remove(temp_path)
