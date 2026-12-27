import io
import json
import sqlite3
import datetime
import numpy as np
from PIL import Image
from fastapi import FastAPI, File, UploadFile, HTTPException
from fastapi.middleware.cors import CORSMiddleware

# Pakai runtime ringan; kalau belum ada (misalnya di laptop), pakai TensorFlow
try:
    from ai_edge_litert.interpreter import Interpreter
except ImportError:
    import tensorflow as tf
    Interpreter = tf.lite.Interpreter

app = FastAPI(
    title="Indonesian Culinary AI API",
    description="API Inference Model CNN MobileNetV2 Klasifikasi Makanan Tradisional Indonesia",
    version="1.0.0"
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

MODEL_PATH = "model_indonesian_food.tflite"
LABEL_PATH = "class_labels.json"
DB_PATH = "predictions_history.db"


def init_db():
    conn = sqlite3.connect(DB_PATH)
    conn.execute('''
        CREATE TABLE IF NOT EXISTS history (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            timestamp TEXT,
            filename TEXT,
            prediction TEXT,
            confidence REAL
        )
    ''')
    conn.commit()
    conn.close()


init_db()

# Memuat model dan label saat server dinyalakan
interpreter = Interpreter(model_path=MODEL_PATH)
interpreter.allocate_tensors()
input_index = interpreter.get_input_details()[0]["index"]
output_index = interpreter.get_output_details()[0]["index"]

with open(LABEL_PATH, "r", encoding="utf-8") as f:
    labels = {int(k): v for k, v in json.load(f).items()}

print("Model TFLite, label, dan database berhasil dimuat!")


def preprocess_image(image_bytes: bytes) -> np.ndarray:
    img = Image.open(io.BytesIO(image_bytes)).convert("RGB")
    img = img.resize((224, 224))
    img_array = np.array(img, dtype=np.float32) / 255.0
    return np.expand_dims(img_array, axis=0)


@app.get("/")
def read_root():
    return {
        "status": "healthy",
        "message": "Server API Kuliner Nusantara AI Berhasil Berjalan!",
        "monitoring": {
            "model_loaded": interpreter is not None,
            "timestamp": datetime.datetime.now().isoformat()
        }
    }


@app.get("/history")
def get_history():
    conn = sqlite3.connect(DB_PATH)
    rows = conn.execute(
        "SELECT id, timestamp, filename, prediction, confidence FROM history ORDER BY id DESC LIMIT 20"
    ).fetchall()
    conn.close()
    return [{"id": r[0], "timestamp": r[1], "filename": r[2], "prediction": r[3], "confidence": r[4]} for r in rows]


@app.post("/predict")
async def predict(file: UploadFile = File(...)):
    contents = await file.read()
    try:
        input_tensor = preprocess_image(contents)
    except Exception:
        raise HTTPException(status_code=400, detail="Berkas yang diunggah bukan format gambar yang valid!")

    interpreter.set_tensor(input_index, input_tensor)
    interpreter.invoke()
    predictions = interpreter.get_tensor(output_index)[0]

    idx = int(np.argmax(predictions))
    top_prediction = labels[idx]
    confidence_pct = round(float(predictions[idx]) * 100, 2)
    prob_breakdown = {labels[i]: round(float(p) * 100, 2) for i, p in enumerate(predictions)}

    conn = sqlite3.connect(DB_PATH)
    conn.execute(
        "INSERT INTO history (timestamp, filename, prediction, confidence) VALUES (?, ?, ?, ?)",
        (datetime.datetime.now().strftime("%Y-%m-%d %H:%M:%S"), file.filename, top_prediction, confidence_pct)
    )
    conn.commit()
    conn.close()

    return {
        "status": "success",
        "prediction": top_prediction,
        "confidence": confidence_pct,
        "probabilities": prob_breakdown
    }
