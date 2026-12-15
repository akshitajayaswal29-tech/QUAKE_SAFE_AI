from pathlib import Path
import io
import numpy as np
from PIL import Image
from openvino import Core

MODEL_PATH = Path(__file__).parent / "models" / "squeezenet1.1.onnx"

class SqueezeNetClassifier:
    def __init__(self, device="CPU"):
        if not MODEL_PATH.exists():
            raise FileNotFoundError(f"Model file not found: {MODEL_PATH}")
        core = Core()
        self.device = device
        model = core.read_model(str(MODEL_PATH))
        self.compiled = core.compile_model(model, device)
        self.input_layer = self.compiled.input(0)
        self.output_layer = self.compiled.output(0)

        shape = list(self.input_layer.shape)
        # SqueezeNet 1.1 normally expects NCHW [1, 3, 224, 224].
        # Handle a dynamic spatial shape by using 224 x 224.
        self.height = int(shape[2]) if len(shape) == 4 and isinstance(shape[2], (int, np.integer)) and shape[2] > 0 else 224
        self.width = int(shape[3]) if len(shape) == 4 and isinstance(shape[3], (int, np.integer)) and shape[3] > 0 else 224

    def predict(self, image_bytes):
        try:
            image = Image.open(io.BytesIO(image_bytes)).convert("RGB")
        except Exception as exc:
            raise ValueError(f"Could not decode image: {exc}")

        image = image.resize((self.width, self.height), Image.Resampling.BILINEAR)
        arr = np.asarray(image, dtype=np.float32)
        # Standard ImageNet preprocessing for SqueezeNet.
        arr = arr / 255.0
        mean = np.array([0.485, 0.456, 0.406], dtype=np.float32)
        std = np.array([0.229, 0.224, 0.225], dtype=np.float32)
        arr = (arr - mean) / std
        tensor = np.transpose(arr, (2, 0, 1))[None, ...]

        output = np.asarray(self.compiled([tensor])[self.output_layer]).reshape(-1)
        # Softmax to turn output scores into comparable probabilities.
        output = output - np.max(output)
        probs = np.exp(output)
        probs = probs / np.sum(probs)
        top_indices = np.argsort(probs)[-5:][::-1]

        return [
            {
                "class_index": int(index),
                "label": f"ImageNet class #{int(index)}",
                "confidence": round(float(probs[index]), 6)
            }
            for index in top_indices
        ]
