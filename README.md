# Kuliner Nusantara AI

Aplikasi klasifikasi makanan dari foto menggunakan CNN MobileNetV2 (13 kelas).

- Aplikasi: https://kuliner-nusantara-app.vercel.app
- API: https://kuliner-nusantara-api.vercel.app
- Dokumentasi API: https://kuliner-nusantara-api.vercel.app/docs

## Kelas

Ayam Goreng, Burger, French Fries, Gado-Gado, Ikan Goreng, Mie Goreng, Nasi Goreng, Nasi Padang, Pizza, Rawon, Rendang, Sate, Soto.

## Hasil model

Akurasi uji 88,73% dan F1-score makro 0,89 pada 648 citra.

## Struktur

| Folder | Isi |
|---|---|
| `indonesian-food-api/` | Backend FastAPI dan model |
| `kuliner_nusantara_app/` | Aplikasi Flutter |

## Menjalankan di komputer

Backend (Python 3.12):

```powershell
cd indonesian-food-api
pip install -r requirements.txt
python -m uvicorn main:app --port 8000
```

Aplikasi (Flutter 3.50.4):

```powershell
cd kuliner_nusantara_app
flutter pub get
flutter run -d chrome
```

Secara bawaan aplikasi memakai API online. Untuk memakai backend lokal, ganti alamat API di `lib/main.dart` menjadi `http://127.0.0.1:8000/predict`.

## Deployment

Aplikasi dan API di-deploy di Vercel. Versi online memakai `main_lite.py`, model TensorFlow Lite, dan `requirements-lite.txt`.

## API

| Method | Endpoint | Fungsi |
|---|---|---|
| GET | `/` | Status server |
| POST | `/predict` | Klasifikasi gambar (`multipart/form-data`, field `file`) |
| GET | `/history` | Maksimal 20 riwayat terakhir |

## Keterbatasan

- Hanya mengenali 13 kelas. Benda lain tetap ditebak sebagai salah satu kelas, kadang dengan confidence tinggi.
- Ukuran unggahan dibatasi sekitar 4,5 MB.
- Riwayat di server online bersifat sementara.
- Endpoint `/health` dan `/classes` belum tersedia.
