# 1. Gunakan Base Image Python
FROM python:3.10-slim

# 2. Tentukan Direktori Kerja Dalam Container
WORKDIR /app

# 3. Copy & Install Dependensi
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

# 4. Copy Seluruh Berkas Proyek Backend
COPY . .

# 5. Expose Port Uvicorn
EXPOSE 8000

# 6. Perintah Menjalankan Server
CMD ["uvicorn", "main:app", "--host", "0.0.0.0", "--port", "8000"]