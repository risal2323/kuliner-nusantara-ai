   import gradio as gr
import tensorflow as tf
import numpy as np
from PIL import Image
import json

# Load model dan label
model = tf.keras.models.load_model("model_indonesian_food.h5")
with open("class_labels.json", "r") as f:
    labels = {int(k): v for k, v in json.load(f).items()}

def predict_image(img_pil):
    if img_pil is None:
        return None
    # Preprocessing
    img = img_pil.resize((224, 224))
    img_array = np.array(img, dtype=np.float32) / 255.0
    img_array = np.expand_dims(img_array, axis=0)
    
    # Predict
    predictions = model.predict(img_array)[0]
    
    # Format hasil untuk tampilan Gradio (Dict: {Nama_Kelas: Probabilitas})
    output_probs = {labels[i]: float(predictions[i]) for i in range(len(predictions))}
    return output_probs

# Buat Antarmuka Web Visual
demo = gr.Interface(
    fn=predict_image,
    inputs=gr.Image(type="pil", label="Upload Foto Makanan Indonesia"),
    outputs=gr.Label(num_top_classes=3, label="Hasil Prediksi Model AI"),
    title="🍲 Kuliner Nusantara AI Classifier",
    description="Unggah gambar makanan (Sate, Rendang, Bakso, dll.) untuk melihat prediksi model CNN MobileNetV2."
)

if __name__ == "__main__":
    demo.launch()