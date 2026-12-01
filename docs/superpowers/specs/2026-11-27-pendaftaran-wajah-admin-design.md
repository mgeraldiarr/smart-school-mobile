# Desain: Pendaftaran Wajah oleh Admin (backend + mobile)

Tanggal: 2026-11-27
Repo: `smart-school-mobile` (Flutter) dan `smart-school-laravel` (backend)
Kontrak API acuan: `smart-school-laravel/docs/API_CONTRACT.md`, bagian 2 (`POST /auth/login`) dan bagian 6 (Admin di aplikasi)

## 1. Tujuan dan alasan

Presensi siswa memakai pengenalan wajah di HP guru (opsi A, sudah terbukti lewat prototipe).
Agar bisa dikenali, wajah setiap siswa harus didaftarkan lebih dulu. Tim memutuskan pendaftaran
dilakukan oleh **admin sekolah di aplikasi mobile**, dengan alur terpandu mirip Face ID.
Alasannya, mata kuliahnya pemrograman mobile, dan embedding harus dihitung dengan model yang sama
persis seperti yang dipakai guru saat memindai.

Hasil prototipe yang menjadi dasar desain ini:
- Model `mobilefacenet-v1`, embedding **192 angka**, dibandingkan dengan cosine similarity.
- Batas cocok **0,75**. Skor orang yang sama paling rendah 0,794, skor orang berbeda paling tinggi 0,715.
- Pipeline foto, yaitu `takePicture` → ML Kit → potong → 112×112 → model, sudah terbukti bekerja.

## 2. Sasaran

1. Admin bisa login di aplikasi dengan **satu kolom isian** yang sama dengan guru dan wali, lalu otomatis diarahkan ke beranda admin.
2. Admin melihat **daftar kelas** beserta progres pendaftaran wajah, misalnya "24/30".
3. Admin melihat **daftar siswa** per kelas beserta status wajah, dan bisa mencari berdasarkan nama atau NIS.
4. Admin bisa **mendaftarkan**, **mendaftar ulang** (menimpa data lama), dan **menghapus** wajah siswa.
5. Pendaftaran memakai **alur terpandu otomatis**: lihat lurus, toleh kiri, toleh kanan (masing-masing difoto otomatis), lalu kedip sebagai bukti wajah hidup.
6. Backend menyimpan 3 sampel embedding beserta versi model dan waktu pendaftaran, sesuai kontrak API.

## 3. Bukan sasaran (dikerjakan di proyek berikutnya)

- Layar scan presensi guru yang mencocokkan wajah, termasuk `GET /teacher/attendance/face-embeddings`.
- Wajib ganti kata sandi saat login pertama (keputusan tim nomor 8). Proyek ini tidak boleh menghalangi fitur itu, tapi tidak mengerjakannya.
- Tampilan status wajah di web admin.
- Deteksi wajah ganda, yaitu satu wajah yang terdaftar di dua siswa.
- Pendaftaran tanpa internet atau antrean offline.
- Meluruskan wajah berdasarkan posisi mata (alignment).

## 4. Hal yang membuat proyek ini gagal meski secara teknis berjalan

- **Wajah orang lain ikut tersimpan.** Di prototipe, kamera beberapa kali menangkap 2–3 wajah. Pendaftaran harus menolak foto yang berisi lebih dari satu wajah.
- **Embedding bocor lewat API lain.** Contohnya, `/auth/me` milik wali murid ikut mengembalikan `students.*` lengkap dengan `face_embedding`.
- **Batas peran jebol.** Token admin bisa memanggil endpoint guru atau wali, atau sebaliknya.
- **Login membocorkan data.** Pesan error yang berbeda untuk "NUPTK tidak ada" dan "sandi salah" membuat orang luar bisa menebak NUPTK atau NIS yang terdaftar.
- **Pipeline tidak sama.** Kalau embedding saat pendaftaran dibuat dengan cara potong atau ukuran yang berbeda dari scan guru, batas 0,75 tidak berlaku lagi.

## 5. Batasan

- Perangkat uji: Samsung Galaxy A54 (SM A546E), Android.
- Ruang di drive C: hampir penuh. Build dijalankan dengan `TEMP`/`TMP` mengarah ke `D:\temp` dan `GRADLE_USER_HOME=D:\gradle-cache`.
- Semua commit dan push dilakukan **sendiri oleh pengguna**. Builder hanya menyiapkan perubahan dan menyarankan pesan commit.
- Gaya kode mengikuti yang sudah ada: `ChangeNotifier` + `provider`, `ApiService` (Dio), dan komentar berbahasa Indonesia. Backend memakai controller di `app/Http/Controllers/Api`, middleware `role:...`, dan respons `{status, message, data}`.
- Tes backend berjalan dengan SQLite in-memory (`phpunit.xml`), sedangkan produksi memakai MySQL. Migrasi harus jalan di keduanya.
- `docs/API_CONTRACT.md` di backend sedang punya perubahan yang belum di-commit oleh pengguna. Perubahan itu tidak boleh ditimpa.

## 6. Pendekatan

Ada dua cara mengambil foto pendaftaran:

| | A. Otomatis seperti Face ID | B. Bertahap, admin menekan tombol |
|---|---|---|
| Cara | Kamera menganalisis wajah terus-menerus. Saat posisi kepala tercapai, foto diambil otomatis. Kedip dideteksi langsung dari kamera. | Admin menekan **Ambil foto** di setiap langkah. Aplikasi mengecek apakah kepala sudah menoleh. |
| Kelebihan | Sesuai keputusan tim. Bukti kedip kuat, karena mata terlihat menutup lalu membuka. | Sederhana, hampir seluruhnya memakai kode prototipe. |
| Kekurangan | Lebih rumit, karena perlu analisis kamera langsung (image stream). | Kedip sulit dibuktikan dari foto satuan, sehingga `liveness_passed` lemah. |

**Dipilih: A** (keputusan pengguna, sesuai keputusan tim).

Pendaftaran dari satu foto saja tidak dipertimbangkan, karena kontrak API meminta 3–5 sampel.

## 7. Desain backend (`smart-school-laravel`)

### 7.1 Penyimpanan (keputusan builder sebelumnya, disetujui pengguna)

Migrasi baru pada tabel `students`:
- `face_embedding` (sudah ada, `text`): diisi JSON berupa array sampel, `[[192 float], [192 float], [192 float]]`. Di model memakai cast `array`.
- `face_model_version` (baru, `string`, nullable): misalnya `"mobilefacenet-v1"`.
- `face_enrolled_at` (baru, `timestamp`, nullable).

Siswa dianggap sudah terdaftar bila `face_enrolled_at` tidak null. Saat dihapus, ketiga kolom dikosongkan (null).

Data lama di `face_embedding`: belum ada kode di repo yang menulis ke kolom ini. Migrasi tidak mengubah isinya. Karena status terdaftar ditentukan oleh `face_enrolled_at`, isi lama apa pun dianggap belum terdaftar dan tertimpa saat pendaftaran pertama. *(Keputusan builder.)*

`Student::$hidden` memuat `face_embedding`, supaya embedding tidak pernah ikut terkirim lewat serialisasi model, termasuk lewat `/auth/me` wali. Embedding hanya keluar lewat endpoint yang memang dibuat khusus untuk itu, dan endpoint itu bukan bagian proyek ini.

### 7.2 Konfigurasi

File baru `config/face.php`:
- `model_version` = `mobilefacenet-v1`
- `embedding_length` = 192
- `min_samples` = 3, `max_samples` = 5

Validasi membaca nilai dari file ini, bukan dari angka yang ditulis langsung di kode.

### 7.3 `POST /auth/login` (login terpadu)

Mengikuti kontrak bagian 2:
- Request `{identifier, password}`.
- Urutan pencarian: NUPTK guru → NIS (akun wali, dengan logika yang sama seperti `loginParent`) → `users.username` dengan `role = admin`.
- Identifier tidak ditemukan dan kata sandi salah **sama-sama** mengembalikan 401 dengan pesan `"NUPTK/NIS atau kata sandi salah."`.
- Akun nonaktif: 403, tapi **hanya setelah kata sandi terbukti benar**. Kalau tidak, 403 membocorkan bahwa identifier itu terdaftar. *(Keputusan builder.)*
- NIS yang ada tapi belum punya akun wali: 401 dengan pesan yang sama. *(Keputusan builder.)*
- `throttle`: 5 percobaan per menit per identifier + IP, didaftarkan dengan gaya yang sama seperti `otp-send` di `AppServiceProvider`.
- Respons per peran sesuai kontrak. Untuk admin: `admin: {id, username, email}`. Pembentukan respons guru dan wali dipisah menjadi method privat, supaya bisa dipakai bersama oleh endpoint lama dan endpoint baru.
- `/auth/teacher/login` dan `/auth/parent/login` tetap ada (status usang).
- `GET /auth/me` untuk admin mengembalikan `profile = {id, username, email}`.

### 7.4 Endpoint admin (`auth:sanctum` + `role:admin`)

Controller baru `App\Http\Controllers\Api\AdminFaceController`:

- `GET /admin/classes`: semua kelas, diurutkan berdasarkan nama. Field: `id`, `name`, `total_students`, `face_enrolled`. Yang dihitung hanya siswa `is_active = true`. Tidak ada filter tahun ajaran, karena seluruh sistem saat ini hanya memakai satu tahun ajaran (`StudentService::DEFAULT_ACADEMIC_YEAR`, `2026/2027`), sama seperti web admin. Kalau nanti ada beberapa tahun ajaran, filter ditambahkan bersamaan untuk web dan API. *(Keputusan builder.)*
- `GET /admin/classes/{classId}/students?search=`: siswa aktif di kelas itu, diurutkan berdasarkan nama. Field: `id`, `nis`, `full_name`, `face_enrolled` (bool), `face_enrolled_at` (ISO 8601 dengan zona +07:00, atau null). `search` mencocokkan sebagian nama atau NIS. Kelas yang tidak ada: 404.
- `POST /admin/students/{id}/face-enrollment`: validasi `model_version` sama dengan nilai di config, `embeddings` berupa array dengan 3–5 isi, setiap isi berupa array angka dengan panjang tepat 192, dan `liveness_passed` harus `true` (aturan `accepted`). Data lama ditimpa. Respons 201: `{student_id, face_enrolled: true, samples}`. Kesalahan validasi: 422. Siswa tidak ada: 404.
- `DELETE /admin/students/{id}/face-enrollment`: mengosongkan data wajah. Respons 200. Tetap 200 meskipun siswa belum terdaftar.

### 7.5 Tes backend (feature test, di samping `tests/Feature/Api/ApiSecurityTest.php`)

- Login terpadu: berhasil untuk guru, wali, dan admin dengan peran yang benar. Identifier yang tidak dikenal dan sandi yang salah menghasilkan pesan 401 yang identik. Akun nonaktif 403. Throttle aktif.
- Token guru dan token wali mendapat 403 di semua endpoint `/admin/...`. Token admin mendapat 403 di endpoint guru dan wali.
- Daftar kelas: hitungan `face_enrolled` benar.
- Pendaftaran: 201 dengan data yang tersimpan benar. 422 untuk 2 sampel, 6 sampel, panjang 191, `liveness_passed: false`, dan `model_version` lain. Pendaftaran ulang menimpa data lama. Delete mengosongkan data.
- `/auth/me` wali tidak memuat `face_embedding`.

### 7.6 Kontrak API

Perbarui `docs/API_CONTRACT.md` bagian 9: panjang embedding 192, `model_version` `mobilefacenet-v1`, dan batas cocok 0,75. Perubahan ini ditambahkan di atas perubahan pengguna yang belum di-commit, tanpa menimpanya.

## 8. Desain mobile (`smart-school-mobile`)

### 8.1 Login dan pengalihan

- `AuthProvider.login({identifier, password})` memanggil `POST /auth/login` dan membaca peran dari `data.user.role`. Profil admin disimpan seperti peran lain lewat `saveSession` dan `saveUserData`.
- `LoginScreen` berhenti menebak peran dari panjang identifier (`_nuptkMinLength`). Layar ini memanggil `login`, lalu mengalihkan berdasarkan peran: `teacher` ke `TeacherHomeScreen`, `parent` ke `ParentHomeScreen`, `admin` ke `AdminHomeScreen`. Label kolom tetap "NUPTK atau NIS".
- `startDestinationFor` di splash mendapat tujuan `adminHome`. Auto-login untuk admin berjalan sama seperti peran lain.
- `loginTeacher` dan `loginParent` dihapus dari `AuthProvider` setelah tidak dipakai lagi.
- `ApiConstants`: tambahkan `login`, `adminClasses`, `adminClassStudents(id)`, dan `adminFaceEnrollment(id)`.

### 8.2 Data admin

- `lib/features/admin/models/`: `AdminClassSummary` (`id`, `name`, `totalStudents`, `faceEnrolled`) dan `AdminStudent` (`id`, `nis`, `fullName`, `faceEnrolled`, `faceEnrolledAt`), masing-masing dengan `fromJson` yang toleran terhadap angka berbentuk string, seperti model yang sudah ada.
- `lib/features/admin/providers/admin_provider.dart` (`ChangeNotifier`): memuat kelas, memuat siswa beserta pencarian, `enroll(studentId, embeddings)`, dan `deleteEnrollment(studentId)`, dengan status loading dan error. Didaftarkan di `MultiProvider` pada `main.dart`.

### 8.3 Layar admin

Tampilan mengikuti gaya aplikasi yang sudah ada (`AppColors`, Poppins, kartu putih).

```
AdminHomeScreen                 AdminStudentListScreen (8-A)
┌───────────────────────────┐   ┌───────────────────────────┐
│ Pendaftaran Wajah   [Keluar]│  │ ← 8-A        [🔍 Cari...] │
│                           │   │ Ahmad Rizki   20260001    │
│ 7-A   ▓▓▓▓▓▓▓░░  24/30  > │   │   ✓ Terdaftar 20 Nov      │
│ 7-B   ▓▓░░░░░░░   8/28  > │   │ Budi Santoso  20260002    │
│ 8-A   ░░░░░░░░░   0/31  > │   │   ○ Belum terdaftar       │
└───────────────────────────┘   └───────────────────────────┘
```

- **AdminHomeScreen**: daftar kelas dengan progress bar, tarik untuk refresh, dan tombol Keluar (memakai `logout_confirm_dialog` yang sudah ada).
- **AdminStudentListScreen**: kolom cari (debounce sekitar 400 ms, memanggil server), status per siswa, dan tarik untuk refresh. Siswa yang belum terdaftar langsung membuka layar pendaftaran saat diketuk. Siswa yang sudah terdaftar membuka bottom sheet berisi **Daftar ulang** dan **Hapus data wajah**, masing-masing dengan dialog konfirmasi. Setelah layar pendaftaran selesai, daftar dimuat ulang.
- Ada state kosong, loading, dan error dengan tombol **Coba lagi** di kedua layar.

### 8.4 Layar pendaftaran terpandu (`FaceEnrollmentScreen`)

```
┌───────────────────────────┐
│ Ahmad Rizki · 8-A      [⟲]│   ⟲ = ganti kamera depan/belakang
│   ┌───────────────────┐   │
│   │   ( oval wajah )  │   │   pratinjau kamera + bingkai oval
│   └───────────────────┘   │
│   Toleh ke kiri perlahan   │   instruksi langkah aktif
│   ● ● ○ ○                 │   lurus, kiri, kanan, kedip
└───────────────────────────┘
```

**Kamera:** kamera belakang menjadi default, karena admin mengarahkan HP ke siswa. Tersedia tombol untuk ganti ke kamera depan. Pratinjau memakai `ResolutionPreset.medium`, sama seperti prototipe.

**Analisis langsung:** `startImageStream` dengan `imageFormatGroup: ImageFormatGroup.nv21` di Android. Frame diubah menjadi `InputImage.fromBytes` dengan rotasi dari `sensorOrientation`. ML Kit dijalankan dengan `enableClassification: true` (peluang mata terbuka) dan `performanceMode: fast`. Kalau frame sebelumnya masih diproses, frame baru dilewati.

**Langkah dan syaratnya.** Setiap langkah membutuhkan **tepat satu wajah** dengan ukuran yang cukup, yaitu lebar kotak wajah minimal sekitar 30% lebar frame.

| Langkah | Syarat (dari frame stream) | Hasil |
|---|---|---|
| 1. Lihat lurus | \|yaw\| < 10° dan \|pitch\| < 15°, bertahan sekitar 0,5 detik | foto sampel 1 |
| 2. Toleh kiri | yaw melewati sekitar 25° ke kiri siswa | foto sampel 2 |
| 3. Toleh kanan | yaw melewati sekitar 25° ke kanan siswa | foto sampel 3 |
| 4. Kedip | kedua mata terbuka (> 0,8) → tertutup (< 0,2) → terbuka lagi, dalam 5 detik | `liveness_passed = true` |

Kalau ada lebih dari satu wajah, muncul pesan "Pastikan hanya satu wajah di kamera" dan langkah tidak maju. Kalau wajah terlalu kecil, muncul pesan "Dekatkan kamera".

Arah "kiri siswa" bergantung pada kamera (depan atau belakang) dan tanda yaw dari ML Kit. Pemetaan ini ditulis di **satu fungsi** yang dites, lalu dicek di HP saat uji perangkat.

**Mengambil sampel:** `stopImageStream` → `takePicture` → pipeline prototipe (deteksi pada file, harus tepat satu wajah, potong, embedding) → `startImageStream` lagi. Ini menjamin embedding pendaftaran dibuat dengan cara yang **persis sama** seperti di prototipe dan scan guru nanti. Kalau foto hasilnya gagal (tidak ada wajah atau lebih dari satu), langkah itu diulang.

**Pemeriksaan konsistensi:** sampel kiri dan kanan harus mirip dengan sampel lurus, dengan cosine ≥ 0,5. Ini mencegah orang berganti di tengah alur. Kalau tidak lolos, seluruh alur diulang dari awal dengan pesan yang jelas. Angka 0,5 adalah konstanta yang bisa disesuaikan, dan perlu dicek saat uji perangkat.

**Selesai:** tampilkan 3 thumbnail hasil potongan dan tombol **Simpan** (atau **Ulangi**). Simpan mengirim `POST face-enrollment`. Kalau berhasil, muncul snackbar lalu layar kembali ke daftar siswa. Kalau gagal, pesan dari server ditampilkan dan sampel tetap tersimpan di layar supaya bisa dicoba kirim lagi.

**Batas waktu:** kalau satu langkah tidak tercapai dalam sekitar 20 detik, tampilkan petunjuk tambahan, misalnya "Pastikan cahaya cukup". Tidak ada pembatalan otomatis.

**Izin kamera ditolak:** tampilkan pesan beserta tombol untuk kembali.

### 8.5 Kode yang dipakai bersama

Fungsi `_analyze` di prototipe dipindah menjadi kelas `FaceCapturePipeline` di `lib/features/face_recognition/`. Isinya: foto (`XFile`) → deteksi → pilih wajah → potong → embedding, dengan hasil berupa embedding, PNG potongan, dan jumlah wajah. Layar pendaftaran dan prototipe sama-sama memakai kelas ini. Scan guru nanti juga memakainya. Prototipe tetap berjalan seperti sebelumnya.

Logika langkah pendaftaran ditulis sebagai kelas murni tanpa Flutter, misalnya `EnrollmentFlow`. Masukannya pembacaan wajah per frame (jumlah wajah, ukuran, yaw, pitch, peluang mata). Keluarannya langkah aktif, instruksi, dan sinyal "ambil foto sekarang" atau "kedip lolos". Dengan begitu, alurnya bisa dites unit tanpa kamera.

### 8.6 Tes mobile

- Unit: `EnrollmentFlow` (urutan langkah, syarat bertahan 0,5 detik, penolakan wajah ganda, urutan kedip, batas waktu kedip), pemetaan arah yaw, pemeriksaan konsistensi, `fromJson` model admin, dan `startDestinationFor` dengan peran `admin`.
- `flutter analyze` bersih dan semua tes lama tetap lulus.
- Uji perangkat secara manual: login sebagai admin (`admin` / `admin123` dari seeder), daftarkan satu siswa, cek di database bahwa ada 3 sampel dengan panjang 192, lalu daftar ulang dan hapus.
- Cek ulang batas 0,75 dengan **kamera belakang**, karena prototipe memakai kamera depan. Daftarkan 2 orang dengan kamera belakang, lalu cocokkan dengan layar prototipe. Kalau skor orang yang sama dan orang berbeda tumpang tindih, laporkan sebelum lanjut ke scan guru.

## 9. Urutan pengerjaan

1. Backend: migrasi, config, hidden attribute, login terpadu, endpoint admin, tes, dan kontrak API.
2. Mobile: login terpadu dan pengalihan per peran (termasuk splash).
3. Mobile: model, provider, serta layar daftar kelas dan daftar siswa.
4. Mobile: `FaceCapturePipeline`, `EnrollmentFlow`, dan layar pendaftaran terpandu.
5. Uji perangkat dari awal sampai akhir.

Branch: backend memakai branch baru dari `main`. Mobile memakai branch baru dari `feat/geral/prototipe-wajah`, karena kode wajah belum ada di `main`.

## 10. Diserahkan ke builder

- Nama file, nama method, dan pembagian widget yang lebih rinci.
- Teks instruksi dan pesan error, selama berbahasa Indonesia dan jelas untuk admin sekolah.
- Detail konversi frame NV21 ke `InputImage`.
- Angka toleransi (yaw, pitch, ukuran wajah, waktu bertahan, konsistensi 0,5) boleh disetel saat uji perangkat. Nilai akhirnya dicatat di kode sebagai konstanta.
