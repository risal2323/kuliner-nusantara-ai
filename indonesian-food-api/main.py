import io
import json
import sqlite3
import datetime
import numpy as np
import tensorflow as tf
from PIL import Image
from fastapi import FastAPI, File, UploadFile, HTTPException
from fastapi.middleware.cors import CORSMiddleware

# Inisialisasi Aplikasi FastAPI
app = FastAPI(
    title="Indonesian Culinary AI API",
    description="API Inference Model CNN MobileNetV2 Klasifikasi Makanan Tradisional Indonesia",
    version="1.0.0"
)

# Konfigurasi CORS
app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

MODEL_PATH = "model_indonesian_food.h5"
LABEL_PATH = "class_labels.json"
DB_PATH = "predictions_history.db"

# --- 1. FITUR PENYIMPANAN DATA: Inisialisasi Database SQLite ---
def init_db():
    conn = sqlite3.connect(DB_PATH)
    cursor = conn.cursor()
    cursor.execute('''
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

# Jalankan inisialisasi tabel saat server pertama kali dinyalakan
init_db()

# Memuat Model Keras & Label JSON (Warm-Start Loading)
try:
    model = tf.keras.models.load_model(MODEL_PATH)
    with open(LABEL_PATH, "r") as f:
        labels = {int(k): v for k, v in json.load(f).items()}
    print("✓ Model, Class Labels, & Database Penyimpanan Data berhasil dimuat!")
except Exception as e:
    print(f"✗ Gagal memuat model/label: {e}")

def preprocess_image(image_bytes: bytes) -> np.ndarray:
    img = Image.open(io.BytesIO(image_bytes)).convert("RGB")
    img = img.resize((224, 224))
    img_array = np.array(img, dtype=np.float32) / 255.0
    return np.expand_dims(img_array, axis=0)

# --- 2. FITUR MONITORING: Health Check Endpoint ---
@app.get("/")
def read_root():
    return {
        "status": "healthy",
        "message": "Server API Kuliner Nusantara AI Berhasil Berjalan!",
        "monitoring": {
            "model_loaded": model is not None,
            "timestamp": datetime.datetime.now().isoformat()
        }
    }

# --- 3. FITUR MONITORING: Endpoint Log Riwayat Prediksi ---
@app.get("/history")
def get_history():
    conn = sqlite3.connect(DB_PATH)
    cursor = conn.cursor()
    cursor.execute("SELECT id, timestamp, filename, prediction, confidence FROM history ORDER BY id DESC LIMIT 20")
    rows = cursor.fetchall()
    conn.close()
    return [{"id": r[0], "timestamp": r[1], "filename": r[2], "prediction": r[3], "confidence": r[4]} for r in rows]

# --- 4. ENDPOINT PREDIKSI ---
@app.post("/predict")
async def predict(file: UploadFile = File(...)):
    try:
        contents = await file.read()
        input_tensor = preprocess_image(contents)
        
        predictions = model.predict(input_tensor)[0]
        predicted_class_idx = int(np.argmax(predictions))
        confidence = float(predictions[predicted_class_idx])
        
        prob_breakdown = {labels[i]: round(float(prob) * 100, 2) for i, prob in enumerate(predictions)}
        top_prediction = labels[predicted_class_idx]
        confidence_pct = round(confidence * 100, 2)

        # Simpan Transaksi Prediksi ke Database (Data Storage)
        conn = sqlite3.connect(DB_PATH)
        cursor = conn.cursor()
        cursor.execute(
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
    except Exception as e:
        raise HTTPException(status_code=400, detail="Berkas yang diunggah bukan format gambar yang valid!")