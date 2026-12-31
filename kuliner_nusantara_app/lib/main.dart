// ============================================================================
// KULINER NUSANTARA AI
// Aplikasi Flutter untuk mengenali makanan dari foto.
//
// ALUR KERJA APLIKASI:
// 1. Pengguna memilih foto (dari Galeri atau Kamera/Webcam)
// 2. Foto dikirim ke server FastAPI (endpoint /predict)
// 3. Server membalas dengan hasil tebakan model AI (nama makanan + persentase)
// 4. Aplikasi menampilkan hasilnya di layar
// ============================================================================

// ---------------------------- IMPORT / PAKET -------------------------------
import 'dart:convert'; // Untuk mengubah teks JSON dari server menjadi data Dart (jsonDecode)
import 'dart:typed_data'; // Untuk tipe Uint8List (data gambar dalam bentuk byte)
import 'package:camera/camera.dart'; // Untuk mengakses webcam laptop (versi web)
import 'package:flutter/foundation.dart'; // Untuk kIsWeb (cek apakah app jalan di browser)
import 'package:flutter/material.dart'; // Kumpulan widget tampilan Material Design
import 'package:http/http.dart' as http; // Untuk mengirim request ke server
import 'package:image_picker/image_picker.dart'; // Untuk memilih foto dari galeri / kamera HP

// Fungsi pertama yang dijalankan saat aplikasi dibuka
void main() {
  runApp(const CulinaryApp());
}

// ============================================================================
// WIDGET UTAMA APLIKASI
// StatelessWidget = widget yang tampilannya tidak berubah-ubah sendiri.
// Tugasnya hanya mengatur tema/warna dan menentukan halaman pertama.
// ============================================================================
class CulinaryApp extends StatelessWidget {
  const CulinaryApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Kuliner Nusantara AI',
      theme: ThemeData(
        // Warna tema aplikasi dibuat otomatis dari warna dasar oranye tua
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepOrange),
        useMaterial3: true, // Pakai desain Material 3 (lebih modern)
      ),
      home: const HomeScreen(), // Halaman pertama yang tampil
      debugShowCheckedModeBanner: false, // Hilangkan pita "DEBUG" di pojok kanan atas
    );
  }
}

// ============================================================================
// HALAMAN UTAMA
// StatefulWidget = widget yang tampilannya BISA berubah (misal: foto berganti,
// hasil prediksi muncul). Perubahannya diatur di class State di bawahnya.
// ============================================================================
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  // ------------------------- VARIABEL PENYIMPAN DATA -----------------------
  // Tanda "?" artinya nilainya boleh kosong (null) sebelum ada data.

  Uint8List? _imageBytes; // Foto yang dipilih (dalam bentuk byte), untuk ditampilkan & dikirim
  bool _isLoading = false; // true = sedang mengirim/menunggu server (munculkan loading)
  String? _prediction; // Nama makanan hasil tebakan, contoh: "Rendang"
  double? _confidence; // Tingkat keyakinan model, contoh: 92.5 (artinya 92.5%)
  Map<String, double>? _probabilities; // Persentase untuk SEMUA kelas, contoh: {"Rendang": 92.5, "Sate": 3.1}

  // Batas minimal keyakinan. Kalau di bawah 60%, hasil dianggap "ragu-ragu"
  final double _accuracyThreshold = 60.0;

  // ----------------------------- ALAMAT SERVER -----------------------------
  // Alamat server FastAPI menyesuaikan tempat aplikasi dijalankan.
  String get apiUrl {
    if (kIsWeb) {
      // Jalan di browser laptop -> server ada di laptop yang sama
      return "https://kuliner-nusantara-api.vercel.app/predict";
    } else {
      // Jalan di emulator Android -> 10.0.2.2 adalah alamat "laptop" dari sisi emulator
      // (CATATAN: kalau pakai HP asli, ganti dengan IP laptop kamu, misal 192.168.x.x)
      return "https://kuliner-nusantara-api.vercel.app/predict";
    }
  }

  // Objek bantu untuk membuka galeri/kamera HP
  final ImagePicker _picker = ImagePicker();

  // ========================================================================
  // BAGIAN 1: MENGAMBIL FOTO
  // ========================================================================

  // Memilih Foto dari Galeri
  Future<void> _pickFromGallery() async {
    // Buka galeri, tunggu pengguna memilih foto
    final XFile? picked = await _picker.pickImage(source: ImageSource.gallery);
    // Kalau pengguna benar-benar memilih (tidak membatalkan)
    if (picked != null) {
      final bytes = await picked.readAsBytes(); // Ubah file foto menjadi data byte
      _processImage(picked.name, bytes); // Lanjut ke proses tampilkan + kirim ke server
    }
  }

  // Mengambil Foto dari Kamera / Webcam
  Future<void> _captureFromCamera() async {
    if (kIsWeb) {
      // Jika di Web Laptop -> Buka Webcam Laptop
      _openWebcamDialog();
    } else {
      // Jika di HP/Emulator -> Buka Kamera Ponsel
      final XFile? picked = await _picker.pickImage(source: ImageSource.camera);
      if (picked != null) {
        final bytes = await picked.readAsBytes();
        _processImage(picked.name, bytes);
      }
    }
  }

  // Dialog Khusus Webcam Laptop
  // Menampilkan pop-up berisi tampilan langsung (live preview) dari webcam
  Future<void> _openWebcamDialog() async {
    try {
      // Cari semua kamera yang tersedia di perangkat
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        // [BARU] Sebelumnya _showSnackBar, sekarang pakai dialog error merah
        showErrorDialog(context, "Webcam tidak ditemukan pada laptop ini!");
        return; // Berhenti, tidak ada kamera untuk dipakai
      }

      // Siapkan controller (pengendali) kamera pertama dengan kualitas sedang
      CameraController controller = CameraController(
        cameras.firstWhere((c) => c.lensDirection == CameraLensDirection.back, orElse: () => cameras.first),
        ResolutionPreset.medium,
      );

      // Nyalakan kamera, tunggu sampai siap
      await controller.initialize();

      // Cek apakah halaman masih terbuka. Kalau sudah ditutup, jangan lanjut.
      if (!mounted) return;

      // Tampilkan pop-up webcam
      showDialog(
        context: context,
        builder: (context) {
          return AlertDialog(
            title: const Text("📸 Ambil Foto via Webcam"),
            content: SizedBox(
              width: 400,
              height: 300,
              child: CameraPreview(controller), // Tampilan langsung dari webcam
            ),
            actions: [
              // Tombol Batal: matikan kamera lalu tutup pop-up
              TextButton(
                onPressed: () {
                  controller.dispose(); // Matikan kamera (bebaskan memori)
                  Navigator.pop(context); // Tutup pop-up
                },
                child: const Text("Batal"),
              ),
              // Tombol Jepret: ambil foto, matikan kamera, tutup pop-up, lalu proses fotonya
              ElevatedButton.icon(
                icon: const Icon(Icons.camera),
                label: const Text("Jepret Foto"),
                onPressed: () async {
                  final image = await controller.takePicture(); // Ambil foto
                  final bytes = await image.readAsBytes(); // Ubah ke byte
                  controller.dispose(); // Matikan kamera
                  if (context.mounted) Navigator.pop(context); // Tutup pop-up
                  _processImage(image.name, bytes); // Kirim ke proses prediksi
                },
              ),
            ],
          );
        },
      );
    } catch (e) {
      // [BARU] Sebelumnya _showSnackBar, sekarang pakai dialog error merah
      // [BARU] Cek mounted dulu karena ada await sebelumnya
      if (!mounted) return;
      showErrorDialog(context, "Gagal mengaktifkan webcam: $e");
    }
  }

  // ========================================================================
  // BAGIAN 2: MEMPROSES FOTO & MENGIRIM KE SERVER
  // ========================================================================

  // Dipanggil setelah foto didapat (dari galeri maupun kamera)
  void _processImage(String filename, Uint8List bytes) {
    // setState = perintah "tolong gambar ulang layar dengan data baru"
    setState(() {
      _imageBytes = bytes; // Simpan foto baru agar tampil di layar
      // Kosongkan hasil lama supaya tidak tercampur dengan hasil foto baru
      _prediction = null;
      _confidence = null;
      _probabilities = null;
    });
    _predictFoodImage(filename, bytes); // Kirim foto ke server untuk ditebak
  }

  // Mengirim foto ke server FastAPI dan membaca hasilnya
  Future<void> _predictFoodImage(String filename, Uint8List bytes) async {
    // Nyalakan status loading -> layar menampilkan lingkaran berputar
    setState(() {
      _isLoading = true;
    });

    try {
      // Buat request jenis POST ke alamat server, dengan format multipart (untuk kirim file)
      var request = http.MultipartRequest('POST', Uri.parse(apiUrl));
      // Lampirkan foto. Nama field 'file' harus SAMA dengan parameter di FastAPI
      request.files.add(
        http.MultipartFile.fromBytes(
          'file',
          bytes,
          filename: filename,
        ),
      );

      // Kirim request, lalu tunggu balasan lengkap dari server
      var streamedResponse = await request.send();
      var response = await http.Response.fromStream(streamedResponse);

      // [BARU] Cek mounted setelah await agar aman
      if (!mounted) return;

      // Status 200 = berhasil
      if (response.statusCode == 200) {
        // Ubah teks JSON dari server menjadi data Dart
        var data = jsonDecode(response.body);

        // Ubah data probabilitas menjadi Map<String, double> agar mudah dipakai
        Map<String, double> parsedProbabilities = {};
        if (data['probabilities'] != null) {
          (data['probabilities'] as Map<String, dynamic>).forEach((key, value) {
            parsedProbabilities[key] = (value as num).toDouble();
          });
        }

        // Ambil nilai keyakinan utama
        double confidenceVal = (data['confidence'] as num).toDouble();

        // Simpan semua hasil -> layar otomatis menampilkan kartu hasil
        setState(() {
          _prediction = data['prediction'];
          _confidence = confidenceVal;
          _probabilities = parsedProbabilities;
        });

        // Peringatan akurasi rendah tetap pakai SnackBar (bukan error fatal)
        if (confidenceVal < _accuracyThreshold) {
          _showSnackBar("⚠️ Akurasi prediksi rendah (${confidenceVal.toStringAsFixed(1)}%).");
        }
      } else if (response.statusCode == 400) {
        // [BARU] --- STATE 5: ERROR FORMAT BERKAS (400) ---
        // Server menolak karena file yang dikirim bukan gambar yang valid
        showErrorDialog(context, "Berkas yang diunggah bukan format gambar yang valid!");
      } else {
        // [BARU] Sebelumnya _showSnackBar, sekarang pakai dialog error merah
        // Error lain (500, 404, dll) tetap ditangani di sini
        showErrorDialog(context, "Gagal memproses gambar (Error ${response.statusCode})");
      }
    } catch (e) {
      // Masuk ke sini kalau terjadi masalah koneksi (server mati, tidak ada internet, dll)
      // [BARU] --- STATE 5: ERROR JARINGAN / SERVER MATI ---
      if (mounted) {
        showErrorDialog(context, "Gagal terhubung ke Server API. Pastikan server FastAPI aktif.\n\nDetail: $e");
      }
    } finally {
      // "finally" SELALU dijalankan, baik berhasil maupun gagal.
      // Fungsinya mematikan loading apa pun hasilnya.
      // [BARU] Tambah pengecekan mounted sebelum setState
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  // ========================================================================
  // BAGIAN 3: NOTIFIKASI / POP-UP
  // ========================================================================

  // Pesan singkat yang muncul di bagian bawah layar lalu hilang sendiri
  // Dipakai untuk peringatan ringan (contoh: akurasi rendah)
  void _showSnackBar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }

  // [BARU] ===== Fungsi Dialog Error (ditambahkan di sini, di bawah _showSnackBar) =====
  // Menampilkan pop-up error berwarna merah. Dipanggil dengan:
  // showErrorDialog(context, "Pesan error kamu");
  // Dipakai untuk error serius (server mati, format file salah, webcam gagal, dll)
  void showErrorDialog(BuildContext context, String message) {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          // Sudut pop-up dibuat membulat
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          // Judul: ikon error merah + tulisan "Terjadi Kesalahan"
          title: const Row(
            children: [
              Icon(Icons.error_outline, color: Colors.red, size: 28),
              SizedBox(width: 8),
              Text("Terjadi Kesalahan", style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
            ],
          ),
          // Isi pop-up: pesan error yang dikirim saat memanggil fungsi
          content: Text(message),
          actions: [
            // Tombol merah untuk menutup pop-up
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
              onPressed: () => Navigator.pop(context), // Tutup pop-up
              child: const Text("Coba Lagi"),
            ),
          ],
        );
      },
    );
  }

  // ========================================================================
  // BAGIAN 4: TAMPILAN LAYAR (UI)
  // Fungsi build() dipanggil ulang otomatis setiap kali setState() dijalankan.
  // ========================================================================
  @override
  Widget build(BuildContext context) {
    // true kalau keyakinan di bawah batas 60% (atau belum ada hasil sama sekali)
    // Dipakai untuk mengganti warna jadi kuning (peringatan) di bagian bawah
    bool isLowAccuracy = (_confidence ?? 0.0) < _accuracyThreshold;

    return Scaffold(
      // ---------------------- BAR JUDUL DI ATAS ----------------------
      appBar: AppBar(
        title: const Text("🍲 Kuliner Nusantara AI"),
        backgroundColor: Colors.deepOrange,
        foregroundColor: Colors.white,
      ),
      // SingleChildScrollView = layar bisa di-scroll kalau isinya panjang
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          // Column = susun isi dari atas ke bawah
          children: [
            // ------------------ KOTAK PRATINJAU FOTO ------------------
            Container(
              height: 250,
              width: double.infinity, // Selebar layar
              decoration: BoxDecoration(
                color: Colors.grey[200],
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.grey[300]!),
              ),
              // Kalau sudah ada foto -> tampilkan foto. Kalau belum -> tampilkan ikon & teks petunjuk
              child: _imageBytes != null
                  ? ClipRRect(
                      borderRadius: BorderRadius.circular(16), // Foto ikut membulat di sudutnya
                      child: Image.memory(_imageBytes!, fit: BoxFit.contain),
                    )
                  : const Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.image_outlined, size: 64, color: Colors.grey),
                        SizedBox(height: 8),
                        Text("Pilih foto makanan untuk diuji", style: TextStyle(color: Colors.grey)),
                      ],
                    ),
            ),
            const SizedBox(height: 20), // Jarak kosong

            // ------------------ TOMBOL KAMERA & GALERI ------------------
            Row(
              // Row = susun isi dari kiri ke kanan
              mainAxisAlignment: MainAxisAlignment.spaceEvenly, // Beri jarak rata
              children: [
                ElevatedButton.icon(
                  onPressed: _captureFromCamera, // Saat ditekan -> buka kamera
                  icon: const Icon(Icons.camera_alt),
                  label: const Text("Kamera"),
                ),
                ElevatedButton.icon(
                  onPressed: _pickFromGallery, // Saat ditekan -> buka galeri
                  icon: const Icon(Icons.photo_library),
                  label: const Text("Galeri"),
                ),
              ],
            ),
            const SizedBox(height: 24),

            // ------------- BAGIAN HASIL (berubah sesuai kondisi) -------------
            // Ada 3 kemungkinan tampilan:
            //   a) Sedang loading     -> tampilkan lingkaran berputar
            //   b) Sudah ada hasil    -> tampilkan kartu hasil
            //   c) Belum ada apa-apa  -> tidak tampilkan apa-apa
            if (_isLoading)
              const Column(
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 12),
                  Text("Mengirim gambar ke model AI..."),
                ],
              )
            else if (_prediction != null) ...[
              // Kotak peringatan kuning, HANYA muncul kalau keyakinan rendah
              if (isLowAccuracy)
                Container(
                  margin: const EdgeInsets.only(bottom: 16),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.amber[100],
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.amber[800]!),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.warning_amber_rounded, color: Colors.amber[900], size: 28),
                      const SizedBox(width: 12),
                      // Expanded = teks mengambil sisa ruang & turun baris kalau panjang
                      Expanded(
                        child: Text(
                          "Hasil prediksi ragu-ragu karena akurasi rendah (< 60%). Coba gunakan foto yang lebih fokus dan jelas.",
                          style: TextStyle(color: Colors.amber[950], fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                ),

              // ---------------- KARTU HASIL UTAMA ----------------
              // Warna kartu: kuning kalau ragu-ragu, oranye muda kalau yakin
              Card(
                elevation: 4,
                color: isLowAccuracy ? Colors.amber[50] : Colors.deepOrange[50],
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                child: Padding(
                  padding: const EdgeInsets.all(20.0),
                  child: Column(
                    children: [
                      // Label kecil di atas nama makanan
                      Text(
                        isLowAccuracy ? "Hasil Klasifikasi (Tidak Yakin)" : "Hasil Klasifikasi Utama",
                        style: TextStyle(fontSize: 14, color: isLowAccuracy ? Colors.amber[900] : Colors.grey),
                      ),
                      const SizedBox(height: 4),
                      // Nama makanan hasil tebakan (tulisan besar)
                      Text(
                        _prediction!,
                        style: TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.bold,
                          color: isLowAccuracy ? Colors.amber[900] : Colors.deepOrange,
                        ),
                      ),
                      const SizedBox(height: 8),
                      // Badge kategori (Nusantara / Non-Nusantara) & asal makanan
                      Builder(
                        builder: (context) {
                          const foodInfo = <String, Map<String, dynamic>>{
                            "Ayam Goreng": {"isNusantara": true, "asal": "Indonesia (Nusantara)"},
                            "Burger": {"isNusantara": false, "asal": "Amerika Serikat / Jerman"},
                            "French Fries": {"isNusantara": false, "asal": "Belgia / Prancis"},
                            "Gado-Gado": {"isNusantara": true, "asal": "DKI Jakarta (Betawi)"},
                            "Ikan Goreng": {"isNusantara": true, "asal": "Indonesia (Nusantara)"},
                            "Mie Goreng": {"isNusantara": true, "asal": "Indonesia (Nusantara)"},
                            "Nasi Goreng": {"isNusantara": true, "asal": "Indonesia (Nusantara)"},
                            "Nasi Padang": {"isNusantara": true, "asal": "Sumatera Barat (Minangkabau)"},
                            "Pizza": {"isNusantara": false, "asal": "Italia"},
                            "Rawon": {"isNusantara": true, "asal": "Jawa Timur"},
                            "Rendang": {"isNusantara": true, "asal": "Sumatera Barat (Minangkabau)"},
                            "Sate": {"isNusantara": true, "asal": "Jawa / Madura (Nusantara)"},
                            "Soto": {"isNusantara": true, "asal": "Indonesia (Nusantara)"},
                          };
                          final info = foodInfo[_prediction];
                          if (info == null) return const SizedBox.shrink();
                          final bool isNusantara = info["isNusantara"] as bool;
                          final String asal = info["asal"] as String;
                          return Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            alignment: WrapAlignment.center,
                            children: [
                              Chip(
                                avatar: Text(isNusantara ? "🇮🇩" : "🌍"),
                                label: Text(
                                  isNusantara ? "Makanan Nusantara" : "Non-Nusantara",
                                  style: TextStyle(
                                    fontWeight: FontWeight.w600,
                                    color: isNusantara ? Colors.green[800] : Colors.blueGrey[800],
                                  ),
                                ),
                                backgroundColor: isNusantara ? Colors.green[50] : Colors.blueGrey[50],
                                side: BorderSide(
                                  color: isNusantara ? Colors.green.shade200 : Colors.blueGrey.shade200,
                                ),
                              ),
                              Chip(
                                avatar: const Icon(Icons.location_on, size: 16, color: Colors.deepOrange),
                                label: Text(
                                  "Asal: $asal",
                                  style: const TextStyle(fontWeight: FontWeight.w500),
                                ),
                                backgroundColor: Colors.white,
                                side: BorderSide(color: Colors.grey.shade300),
                              ),
                            ],
                          );
                        },
                      ),
                      const Divider(height: 24), // Garis pemisah
                      // Baris persentase keyakinan + ikon (centang hijau / tanda seru kuning)
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            isLowAccuracy ? Icons.error_outline : Icons.verified,
                            color: isLowAccuracy ? Colors.amber[800] : Colors.green,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            // toStringAsFixed(2) = tampilkan 2 angka di belakang koma
                            "Akurasi: ${_confidence?.toStringAsFixed(2)}%",
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: isLowAccuracy ? Colors.amber[900] : Colors.black87,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 24),

              // ------------ KARTU RINCIAN PROBABILITAS SEMUA KELAS ------------
              if (_probabilities != null)
                Card(
                  elevation: 2,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start, // Rata kiri
                      children: [
                        const Text(
                          "📊 Rincian Probabilitas Semua Kelas",
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 12),
                        // "..." (spread) + map = ulangi blok di bawah untuk SETIAP kelas makanan
                        ..._probabilities!.entries.map((entry) {
                          // true kalau kelas ini adalah hasil tebakan utama (dibuat tebal & oranye)
                          bool isTopPrediction = entry.key == _prediction;
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6.0),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // Baris: nama kelas di kiri, persentase di kanan
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      entry.key, // Nama kelas, contoh: "Rendang"
                                      style: TextStyle(
                                        fontWeight: isTopPrediction ? FontWeight.bold : FontWeight.normal,
                                        color: isTopPrediction ? Colors.deepOrange : Colors.black87,
                                      ),
                                    ),
                                    Text(
                                      "${entry.value.toStringAsFixed(2)}%", // Persentase kelas
                                      style: TextStyle(
                                        fontWeight: isTopPrediction ? FontWeight.bold : FontWeight.normal,
                                        color: isTopPrediction ? Colors.deepOrange : Colors.grey[700],
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                // Batang progres. value harus 0.0 - 1.0, jadi persen dibagi 100
                                LinearProgressIndicator(
                                  value: entry.value / 100,
                                  backgroundColor: Colors.grey[200],
                                  color: isTopPrediction
                                      ? (isLowAccuracy ? Colors.amber[700] : Colors.deepOrange)
                                      : Colors.orangeAccent[100],
                                  minHeight: 6,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ],
                            ),
                          );
                        }).toList(),
                      ],
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
