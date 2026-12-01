# Pendaftaran Wajah Admin: Rencana Implementasi

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Admin bisa login di aplikasi, melihat progres pendaftaran wajah per kelas dan per siswa, lalu mendaftarkan, mendaftar ulang, atau menghapus wajah siswa lewat alur terpandu otomatis (lurus, kiri, kanan, kedip).

**Architecture:** Backend Laravel menyimpan 3–5 sampel embedding per siswa di `students` dan membuka `POST /auth/login` serta empat endpoint `/admin/...` di bawah `role:admin`. Mobile memakai `AuthProvider.login` untuk mengalihkan pengguna sesuai peran. Fitur `admin` (provider + layar) memakai `FaceCapturePipeline`, yaitu pipeline prototipe yang dipindah ke kelas bersama, dan `EnrollmentFlow`, yaitu logika langkah murni Dart, untuk layar pendaftaran yang membaca image stream kamera.

**Tech Stack:** Laravel 12 + Sanctum + PHPUnit (SQLite in-memory); Flutter + provider + Dio + camera ^0.11 + google_mlkit_face_detection ^0.12 + tflite_flutter ^0.12.1 + image ^4.13.

**Spec:** `docs/superpowers/specs/2026-11-27-pendaftaran-wajah-admin-design.md`

## Global Constraints

- `model_version` = `mobilefacenet-v1`, panjang embedding = **192**, sampel **3–5**. Mobile mengirim tepat 3.
- Batas cocok wajah 0,75 (tidak dipakai di proyek ini, tapi dicatat di kontrak API).
- Pesan login gagal identik untuk semua kasus: `NUPTK/NIS atau kata sandi salah.` (401).
- Respons backend memakai bentuk `{status, message?, data}`. Komentar dan teks UI berbahasa Indonesia.
- Mobile: `ChangeNotifier` + `provider`, `ApiService` (Dio), `AppColors`, dan font Poppins.
- **Builder tidak pernah commit atau push.** Langkah "Commit" berarti menulis saran pesan commit untuk pengguna.
- Build mobile: jalankan `$env:TEMP='D:\temp'; $env:TMP='D:\temp'` di terminal sebelum `flutter run` atau `flutter test`, karena drive C: hampir penuh.
- Perubahan pengguna yang belum di-commit di `smart-school-laravel/docs/API_CONTRACT.md` tidak boleh ditimpa. Hanya bagian 9 yang diedit.
- Branch: backend memakai `feat/geral/pendaftaran-wajah-admin` dari `main`. Mobile memakai `feat/geral/pendaftaran-wajah-admin` dari `feat/geral/prototipe-wajah`. Pembuatan branch diminta ke pengguna.

## Review Focus

1. **Jaringan putus saat Simpan.** Sampel harus tetap ada di layar dan tombol Simpan bisa ditekan lagi tanpa memotret ulang. Dites di Task 8.
2. **Simpan ditekan dua kali dengan cepat.** Harus hanya ada satu `POST`, karena tombol nonaktif selama mengirim. Dites di Task 4 (`AdminProvider.enroll` menolak panggilan kedua saat `isSaving`).
3. **ML Kit memberi `headEulerAngleY` atau peluang mata bernilai `null`.** Langkah tidak boleh maju dan tidak boleh crash. Dites di Task 7.
4. **Aplikasi masuk latar belakang saat pendaftaran.** Kamera dilepas, lalu saat kembali kamera dibuka ulang dan alur mulai dari awal. Dicek di Task 8 lewat uji perangkat.
5. **Kelas tanpa siswa, atau pencarian tanpa hasil.** Tampilkan state kosong, bukan error. Dites di Task 4 (provider menghasilkan list kosong tanpa `errorMessage`).

---

## BACKEND (`D:\PROJECT\smart-school-laravel`)

### Task 1: Kolom data wajah dan penyembunyian embedding

**Files:**
- Create: `database/migrations/2026_11_27_000000_add_face_enrollment_columns_to_students_table.php`
- Create: `config/face.php`
- Modify: `app/Models/Student.php`
- Test: `tests/Feature/Api/FaceEnrollmentTest.php` (dibuat di sini dan diperluas di Task 3)

**Interfaces:**
- Produces: kolom `students.face_model_version` (string, nullable) dan `students.face_enrolled_at` (timestamp, nullable). `Student` punya cast `face_embedding => 'array'` dan `face_enrolled_at => 'datetime'`, `$hidden = ['face_embedding']`, `$fillable` ditambah dua kolom baru, serta `isFaceEnrolled(): bool` (`face_enrolled_at !== null`). `config('face.model_version')`, `config('face.embedding_length')`, `config('face.min_samples')`, `config('face.max_samples')`.

- [ ] **Step 1: Tulis tes yang gagal.** `FaceEnrollmentTest extends AdminTestCase`, berisi `test_parent_me_does_not_expose_face_embedding`. Buat siswa dengan `face_embedding` = `[[0.1, 0.2]]` lewat `Student::forceFill`, lalu tautkan ke akun wali (`SchoolParent` + pivot `parent_students`). Jalankan `Sanctum::actingAs($parentUser)` lalu `getJson('/api/auth/me')`. Assert `assertOk()`, dan string `face_embedding` tidak ada di `$response->getContent()`.
- [ ] **Step 2: Jalankan.** `php artisan test --filter=FaceEnrollmentTest`. Diharapkan FAIL karena konten masih memuat `face_embedding`.
- [ ] **Step 3: Buat migrasi.** Gunakan `->after('face_embedding')`. Method `down` menghapus kedua kolom.
- [ ] **Step 4: Buat config, lalu ubah `Student`** sesuai Interfaces. Tambahkan komentar singkat bahwa embedding sengaja disembunyikan.
- [ ] **Step 5: Jalankan** `php artisan test`. Diharapkan semua PASS, termasuk tes lama.
- [ ] **Step 6: Commit (saran):** `feat(wajah): tambah kolom pendaftaran wajah siswa dan sembunyikan embedding`

### Task 2: Login terpadu `POST /auth/login`

**Files:**
- Modify: `app/Http/Controllers/Api/AuthController.php`
- Modify: `app/Providers/AppServiceProvider.php` (limiter `login`)
- Modify: `routes/api.php`
- Test: `tests/Feature/Api/UnifiedLoginTest.php`

**Interfaces:**
- Produces: `POST /api/auth/login` `{identifier, password}`. Respons 200 `data` = `{token, user: {id, email, role, must_change_password}, <profil per peran>}`. Profil per peran: `teacher` (`id, nuptk, full_name, phone_number`), atau `parent` + `student` (bentuk sama dengan `loginParent`), atau `admin` (`id, username, email`). `GET /api/auth/me` untuk admin mengembalikan `profile = {id, username, email}`.
- Method privat yang dipakai bersama oleh endpoint lama dan baru: `teacherPayload(Teacher)`, `parentPayload(User, Student)`, dan `resolveLogin(string $identifier): array{0: ?User, 1: ?Student, 2: ?Teacher}`.

- [ ] **Step 1: Tulis tes yang gagal.** `UnifiedLoginTest extends AdminTestCase`:
  - `test_teacher_logs_in_with_nuptk`: role `teacher`, ada `data.teacher.nuptk`.
  - `test_parent_logs_in_with_nis`: role `parent`, ada `data.student.nis`.
  - `test_admin_logs_in_with_username`: role `admin`, `data.admin.username` = `admin`.
  - `test_unknown_identifier_and_wrong_password_give_identical_401`: kedua respons berstatus 401 dan `message` sama persis, yaitu `NUPTK/NIS atau kata sandi salah.`
  - `test_inactive_account_with_correct_password_gets_403`, dan `test_inactive_account_with_wrong_password_gets_401`.
  - `test_nis_without_parent_account_gets_401`.
  - `test_login_is_throttled_after_five_attempts`: percobaan ke-6 dengan identifier yang sama mendapat 429.
  - `test_admin_me_returns_admin_profile`.
- [ ] **Step 2: Jalankan** `php artisan test --filter=UnifiedLoginTest`. Diharapkan FAIL dengan 404 (rute belum ada).
- [ ] **Step 3: Implementasikan `login(Request)`.** Urutan pencarian: `Teacher::where('nuptk')` → `Student::where('nis')` + akun wali (logika `loginParent`, termasuk fallback relasi) → `User::where('username')->where('role','admin')`. Cek kata sandi **sebelum** `is_active`. Pakai satu respons 401 bersama untuk semua kegagalan. Refaktor `loginTeacher` dan `loginParent` supaya memakai method payload yang sama, dengan perilaku dan pesan lama tetap.
- [ ] **Step 4: Tambahkan limiter `login`.** `Limit::perMinute(5)->by('login|'.strtolower(identifier).'|'.ip)`, dengan respons 429 dari `tooManyOtpAttempts`. Ganti namanya menjadi `tooManyAttempts` dan perbarui kedua pemanggil OTP. Daftarkan rute dengan `->middleware('throttle:login')`.
- [ ] **Step 5: Ubah `me()`.** Untuk admin, `profile = ['id','username','email']` milik user.
- [ ] **Step 6: Jalankan** `php artisan test`. Diharapkan semua PASS.
- [ ] **Step 7: Commit (saran):** `feat(auth): tambah login terpadu untuk guru, wali, dan admin`

### Task 3: Endpoint admin pendaftaran wajah dan kontrak API

**Files:**
- Create: `app/Http/Controllers/Api/AdminFaceController.php`
- Modify: `routes/api.php`
- Modify: `docs/API_CONTRACT.md` (hanya bagian 9)
- Test: `tests/Feature/Api/FaceEnrollmentTest.php`

**Interfaces:**
- Consumes: kolom, config, dan `Student::isFaceEnrolled()` dari Task 1.
- Produces, semua di bawah `auth:sanctum` + `role:admin`:
  - `GET /api/admin/classes` → `data[] = {id, name, total_students, face_enrolled}` (hanya siswa aktif, urut berdasarkan `name`).
  - `GET /api/admin/classes/{classId}/students?search=` → `data[] = {id, nis, full_name, face_enrolled, face_enrolled_at}`. `face_enrolled_at` berformat ISO 8601 dengan zona `Asia/Jakarta`, atau `null`. Kelas tidak ada: 404.
  - `POST /api/admin/students/{id}/face-enrollment` → 201 `data = {student_id, face_enrolled: true, samples}`.
  - `DELETE /api/admin/students/{id}/face-enrollment` → 200.

- [ ] **Step 1: Tulis tes yang gagal** di `FaceEnrollmentTest`. Helper `payload(int $samples = 3, int $length = 192)` membuat `{model_version:'mobilefacenet-v1', embeddings, liveness_passed:true}`.
  - `test_teacher_and_parent_tokens_are_forbidden_on_admin_endpoints`: keempat endpoint mendapat 403.
  - `test_admin_token_is_forbidden_on_teacher_endpoints`: `GET /api/teacher/schedules` mendapat 403.
  - `test_classes_list_counts_enrolled_active_students`: kelas berisi 3 siswa aktif (1 terdaftar) dan 1 siswa nonaktif. Hasilnya `total_students` 3 dan `face_enrolled` 1.
  - `test_class_students_search_by_name_or_nis`, dan `test_unknown_class_returns_404`.
  - `test_enroll_stores_samples_version_and_time`: 201, `samples` 3, baris di DB punya 3 array dengan panjang 192, `face_model_version` = `mobilefacenet-v1`, dan `face_enrolled_at` tidak null.
  - `test_enroll_rejects_invalid_payloads` (data provider): 2 sampel, 6 sampel, panjang 191, `liveness_passed:false`, `model_version:'lain-v2'`, dan elemen non-angka. Semua mendapat 422, dan data tidak berubah.
  - `test_reenroll_overwrites_previous_samples`.
  - `test_delete_clears_enrollment`, dan `test_delete_unenrolled_student_returns_200`.
- [ ] **Step 2: Jalankan** `php artisan test --filter=FaceEnrollmentTest`. Diharapkan FAIL dengan 404.
- [ ] **Step 3: Implementasikan `AdminFaceController`** dengan method `classes`, `classStudents`, `enroll`, dan `destroy`. Validasi `enroll`: `model_version` `required|in:` nilai config. `embeddings` `required|array|min:`/`max:` dari config. `embeddings.*` `required|array|size:` panjang embedding dari config. `embeddings.*.*` `required|numeric`. `liveness_passed` `required|accepted`. Hitung `withCount` dengan filter `is_active` dan `whereNotNull('face_enrolled_at')`.
- [ ] **Step 4: Daftarkan grup rute** `Route::middleware('role:admin')->prefix('admin')`, dengan `whereNumber` untuk parameter.
- [ ] **Step 5: Jalankan** `php artisan test`. Diharapkan semua PASS.
- [ ] **Step 6: Perbarui `docs/API_CONTRACT.md` bagian 9.** Ganti tiga butir "Belum diputuskan" yang sudah terjawab dengan bagian "Sudah diputuskan (prototipe 2026-11-27)": panjang 192, `mobilefacenet-v1`, dan batas 0,75. Butir `captured_photo` tetap. Cek `git diff docs/API_CONTRACT.md`: perubahan lama milik pengguna harus masih ada.
- [ ] **Step 7: Commit (saran):** `feat(admin): tambah API pendaftaran wajah siswa untuk admin di aplikasi`

---

## MOBILE (`d:\PROJECT\smart-school-mobile`)

### Task 4: Data dan layar daftar admin

**Files:**
- Modify: `lib/core/constants/api_constants.dart`
- Create: `lib/features/admin/models/admin_class_summary.dart`, `lib/features/admin/models/admin_student.dart`
- Create: `lib/features/admin/providers/admin_provider.dart`
- Create: `lib/features/admin/screens/admin_home_screen.dart`, `lib/features/admin/screens/admin_student_list_screen.dart`
- Modify: `lib/main.dart` (daftarkan `AdminProvider`)
- Test: `test/features/admin_models_test.dart`, `test/features/admin_provider_test.dart`

**Interfaces:**
- Produces:
  - `ApiConstants.login = '/auth/login'`, `adminClasses = '/admin/classes'`, `adminClassStudents(int classId)`, dan `adminFaceEnrollment(int studentId)`.
  - `AdminClassSummary({id, name, totalStudents, faceEnrolled})` + `fromJson`. `AdminStudent({id, nis, fullName, faceEnrolled, DateTime? faceEnrolledAt})` + `fromJson`. Keduanya toleran terhadap angka berbentuk string.
  - `AdminProvider({ApiService? api})` dengan getter `classes`, `students`, `isLoading`, `isSaving`, dan `errorMessage`. Method: `Future<void> loadClasses()`, `Future<void> loadStudents(int classId, {String search = ''})`, `Future<bool> enroll(int studentId, List<List<double>> embeddings)` (mengirim `model_version: 'mobilefacenet-v1'`, `liveness_passed: true`, dan langsung mengembalikan `false` tanpa request bila `isSaving`), serta `Future<bool> deleteEnrollment(int studentId)`.
  - `AdminHomeScreen()` dan `AdminStudentListScreen({required AdminClassSummary schoolClass})`. Untuk siswa yang diketuk, layar daftar memanggil callback `onEnroll(AdminStudent)`. Callback ini sementara menampilkan snackbar "Segera hadir", lalu disambungkan di Task 8.

- [ ] **Step 1: Tulis tes yang gagal.**
  - Model: `fromJson` dari contoh JSON di kontrak (`"face_enrolled_at": "2026-11-20T09:12:00+07:00"` dan `null`, `"total_students": "30"`).
  - Provider: suntikkan `ApiService` palsu lewat konstruktor. Buat subclass yang meng-override `get`/`post`/`delete` dan mengembalikan `Response` Dio. Tes: `loadClasses` mengisi `classes`. `loadStudents` dengan data kosong menghasilkan list kosong dan `errorMessage == null`. `DioException` 500 mengisi `errorMessage`. Dua panggilan `enroll` bersamaan hanya menghasilkan **satu** `post`, dan panggilan kedua mengembalikan `false`. Body `enroll` berisi `model_version` `mobilefacenet-v1` dan `liveness_passed` `true`.
- [ ] **Step 2: Jalankan** `flutter test test/features/admin_models_test.dart test/features/admin_provider_test.dart`. Diharapkan FAIL karena file belum ada.
- [ ] **Step 3: Implementasikan model dan provider.** `ApiService` saat ini singleton dengan factory. Tambahkan konstruktor `@visibleForTesting ApiService.forTesting()`, atau jadikan `ApiService` bisa di-extend, supaya bisa dibuat versi palsunya di tes. Pilih cara yang paling kecil perubahannya dan konsisten dengan `test/core/api_service_session_test.dart`.
- [ ] **Step 4: Implementasikan dua layar** sesuai spec 8.3: progress bar per kelas, tarik untuk refresh, Keluar lewat `logout_confirm_dialog`, pencarian dengan debounce 400 ms, bottom sheet **Daftar ulang** / **Hapus data wajah** dengan konfirmasi, serta state kosong, loading, dan error dengan **Coba lagi**.
- [ ] **Step 5: Jalankan** `flutter analyze` dan `flutter test`. Diharapkan tidak ada masalah dan semua PASS.
- [ ] **Step 6: Commit (saran):** `feat(admin): tambah daftar kelas dan siswa untuk pendaftaran wajah`

### Task 5: Login terpadu dan pengalihan per peran

**Files:**
- Modify: `lib/features/auth/providers/auth_provider.dart`
- Modify: `lib/features/auth/screens/login_screen.dart`
- Modify: `lib/features/auth/screens/splash_screen.dart`
- Test: `test/features/splash_destination_test.dart`

**Interfaces:**
- Consumes: `ApiConstants.login` dan `AdminHomeScreen` dari Task 4.
- Produces: `Future<bool> AuthProvider.login({required String identifier, required String password})`, yang mengisi `userRole` dari `data.user.role`. `StartDestination.adminHome`. `loginTeacher` dan `loginParent` dihapus.

- [ ] **Step 1: Tulis tes yang gagal.** Di `splash_destination_test.dart`, tambahkan kasus `startDestinationFor(isLoggedIn: true, role: 'admin') == StartDestination.adminHome`.
- [ ] **Step 2: Jalankan.** Diharapkan FAIL karena `adminHome` belum ada.
- [ ] **Step 3: Implementasikan.** Tambahkan `adminHome` di splash dan map ke `AdminHomeScreen`. Buat `AuthProvider.login`, dengan pesan default kegagalan `NUPTK/NIS atau kata sandi salah.` Di `LoginScreen`, hapus `_nuptkMinLength` dan percabangan berdasarkan panjang identifier, lalu alihkan berdasarkan `auth.userRole` (teacher/parent/admin, dan peran tak dikenal tetap di layar login dengan pesan error).
- [ ] **Step 4: Jalankan** `flutter analyze` dan `flutter test`. Diharapkan PASS. Pastikan tidak ada lagi pemakaian `loginTeacher`/`loginParent` (`grep`).
- [ ] **Step 5: Commit (saran):** `feat(auth): pakai login terpadu dan arahkan admin ke beranda admin`

### Task 6: `FaceCapturePipeline` bersama

**Files:**
- Create: `lib/features/face_recognition/face_capture_pipeline.dart`
- Modify: `lib/features/face_recognition/prototype/face_prototype_screen.dart` (pakai pipeline, perilaku tetap)
- Test: `test/features/face_capture_pipeline_test.dart`

**Interfaces:**
- Produces:
  - `enum CaptureFailure { noFace, multipleFaces, unreadable }`
  - `class FaceCapture { final List<double> embedding; final Uint8List cropPng; final Face face; final int faceCount; final int detectMs, prepareMs, modelMs; }`
  - `class CaptureResult { final FaceCapture? capture; final CaptureFailure? failure; }`
  - `class FaceCapturePipeline { FaceCapturePipeline({required FaceEmbedder embedder, required FaceDetector detector}); Future<CaptureResult> fromPhoto(XFile photo, {bool requireSingleFace = true}); }`
  - Fungsi murni yang bisa dites: `CaptureFailure? checkFaceCount(int count, {required bool requireSingleFace})`, dan `T largestFace<T>(List<T> faces, double Function(T) area)`.

- [ ] **Step 1: Tulis tes yang gagal** untuk fungsi murni: `checkFaceCount(0, …)` → `noFace`. `checkFaceCount(2, requireSingleFace: true)` → `multipleFaces`. `checkFaceCount(2, requireSingleFace: false)` → `null`. `largestFace` memilih area terbesar.
- [ ] **Step 2: Jalankan.** Diharapkan FAIL.
- [ ] **Step 3: Implementasikan** dengan memindahkan isi `_analyze` prototipe apa adanya (decode → `bakeOrientation` → `cropFace` → `toInput` → `embed`). Prototipe memanggilnya dengan `requireSingleFace: false`, supaya perilakunya tetap seperti sebelumnya.
- [ ] **Step 4: Jalankan** `flutter analyze` dan `flutter test`. Diharapkan PASS.
- [ ] **Step 5: Commit (saran):** `refactor(wajah): pindahkan pipeline foto ke FaceCapturePipeline`

### Task 7: `EnrollmentFlow` (logika langkah, murni Dart)

**Files:**
- Create: `lib/features/admin/enrollment/enrollment_flow.dart`
- Test: `test/features/enrollment_flow_test.dart`

**Interfaces:**
- Consumes: `cosineSimilarity` dari `face_math.dart`.
- Produces:
  - `class FaceReading { final int faceCount; final double faceWidthRatio; final double? yaw; final double? pitch; final double? leftEyeOpen; final double? rightEyeOpen; }`
  - `enum EnrollmentStep { straight, left, right, blink, done }`
  - `enum FlowSignal { none, capture, livenessPassed }`
  - `class EnrollmentFlow { EnrollmentFlow({required bool frontCamera, DateTime Function() now = DateTime.now}); EnrollmentStep get step; String get instruction; String? get warning; FlowSignal onReading(FaceReading r); void onSampleAccepted(); void onSampleRejected(); void restart(); }`
  - `bool isTurnedToStudentLeft(double yaw, {required bool frontCamera})`, dengan pemetaan arah hanya di sini.
  - `bool samplesConsistent(List<List<double>> samples, {double minSimilarity = 0.5})`: sampel ke-1 dan ke-2 dibandingkan dengan sampel ke-0.
  - Konstanta (dalam satu kelas `EnrollmentTuning`): `straightMaxYaw = 10`, `straightMaxPitch = 15`, `turnMinYaw = 25`, `holdDuration = 500 ms`, `minFaceWidthRatio = 0.30`, `eyeOpen = 0.8`, `eyeClosed = 0.2`, `blinkWindow = 5 s`, `slowHintAfter = 20 s`.

- [ ] **Step 1: Tulis tes yang gagal** (pakai jam palsu yang bisa dimajukan):
  - Pose lurus harus bertahan 500 ms sebelum `FlowSignal.capture`. Pada 499 ms masih `none`.
  - `faceCount == 2` menghasilkan `none`, dengan `warning` "Pastikan hanya satu wajah di kamera". `faceWidthRatio 0.2` menghasilkan warning "Dekatkan kamera".
  - Setelah `capture`, tidak ada `capture` lagi sampai `onSampleAccepted()` atau `onSampleRejected()` dipanggil. `onSampleAccepted` memajukan langkah dari `straight` ke `left`, lalu `right`, lalu `blink`. `onSampleRejected` tetap di langkah yang sama.
  - `left` hanya terpicu bila `isTurnedToStudentLeft` bernilai `true`. Menoleh ke arah sebaliknya tidak memicu.
  - `isTurnedToStudentLeft` untuk `frontCamera: true` dan `false` memberi hasil yang berlawanan untuk yaw yang sama.
  - Kedip: terbuka → tertutup → terbuka dalam 5 detik menghasilkan `livenessPassed` dan step `done`. Tertutup yang terlalu lama (> 5 detik sejak mulai menutup) mereset deteksi kedip, bukan lolos.
  - `yaw`, `pitch`, atau peluang mata bernilai `null` → `none`, tanpa exception.
  - Setelah 20 detik di satu langkah, `warning` memuat "cahaya".
  - `samplesConsistent`: tiga vektor identik → `true`. Satu vektor ortogonal → `false`.
  - `restart()` kembali ke `straight`.
- [ ] **Step 2: Jalankan.** Diharapkan FAIL.
- [ ] **Step 3: Implementasikan.** Gunakan state machine sederhana. Untuk kedip, simpan sub-status `waitOpen → waitClosed → waitReopen` beserta waktu mulai.
- [ ] **Step 4: Jalankan** `flutter test test/features/enrollment_flow_test.dart`. Diharapkan PASS.
- [ ] **Step 5: Commit (saran):** `feat(admin): tambah logika alur pendaftaran wajah terpandu`

### Task 8: Layar pendaftaran terpandu dan penyambungan

**Files:**
- Create: `lib/features/admin/enrollment/face_enrollment_screen.dart`
- Create: `lib/features/admin/enrollment/camera_frame.dart` (konversi `CameraImage` ke `InputImage`)
- Modify: `lib/features/admin/screens/admin_student_list_screen.dart` (`onEnroll` membuka layar ini, lalu memuat ulang daftar bila hasilnya `true`)
- Test: `test/features/enrollment_save_test.dart`

**Interfaces:**
- Consumes: `FaceCapturePipeline` (Task 6), `EnrollmentFlow` dan `samplesConsistent` (Task 7), `AdminProvider.enroll` (Task 4).
- Produces: `FaceEnrollmentScreen({required AdminStudent student, required String className})`, yang mengembalikan `true` lewat `Navigator.pop` bila tersimpan. `InputImage? inputImageFromCameraImage(CameraImage image, CameraDescription camera)`.

- [ ] **Step 1: Tulis tes yang gagal** untuk logika simpan. Pisahkan `EnrollmentSaveController` (ChangeNotifier kecil di file layar, atau di file sendiri) yang memegang `List<FaceCapture>` dan memanggil `Future<bool> Function(List<List<double>>) save`. Tes: kalau `save` gagal (`false`), sampel masih ada dan `canRetry == true`. Kalau berhasil, `saved == true`. `save` tidak dipanggil dua kali bila `submit()` dipanggil dua kali bersamaan.
- [ ] **Step 2: Jalankan.** Diharapkan FAIL.
- [ ] **Step 3: Implementasikan `camera_frame.dart`.** `CameraController(..., imageFormatGroup: ImageFormatGroup.nv21)`. Rotasi dari `InputImageRotationValue.fromRawValue(camera.sensorOrientation)`. Kembalikan `null` bila format tidak didukung.
- [ ] **Step 4: Implementasikan layar** sesuai spec 8.4:
  - Kamera belakang menjadi default, dengan tombol ganti kamera yang membuat `EnrollmentFlow(frontCamera: ...)` baru.
  - `FaceDetector(enableClassification: true, performanceMode: fast)` untuk stream. Frame dilewati saat frame sebelumnya masih diproses.
  - Pada `FlowSignal.capture`: `stopImageStream` → `takePicture` → `pipeline.fromPhoto(requireSingleFace: true)`. Kalau berhasil, panggil `onSampleAccepted`. Kalau gagal, panggil `onSampleRejected` dan tampilkan pesan. Setelah itu `startImageStream`.
  - Setelah sampel ke-3, cek `samplesConsistent`. Kalau tidak lolos, `restart()` dan buang sampel, dengan pesan "Wajah berubah di tengah pendaftaran, ulangi dari awal".
  - `livenessPassed` → tampilan ringkasan 3 thumbnail dengan tombol **Simpan** dan **Ulangi**.
  - `WidgetsBindingObserver`: saat `paused` → dispose kamera. Saat `resumed` → buka kamera lagi dan `restart()`.
  - Izin kamera ditolak → pesan dan tombol Kembali.
- [ ] **Step 5: Sambungkan `onEnroll`** di daftar siswa. Daftar ulang juga membuka layar ini setelah konfirmasi.
- [ ] **Step 6: Jalankan** `flutter analyze` dan `flutter test`. Diharapkan PASS.
- [ ] **Step 7: Commit (saran):** `feat(admin): tambah layar pendaftaran wajah terpandu dengan cek kedip`

### Task 9: Uji perangkat dari awal sampai akhir

Tidak ada file baru, kecuali penyesuaian konstanta `EnrollmentTuning` atau pemetaan yaw bila uji menunjukkan perlu. Setiap perubahan dicatat di komentar konstanta.

- [ ] **Step 1:** Backend: `php artisan migrate`, lalu `php artisan serve --host=0.0.0.0`. Mobile: `flutter run --dart-define=API_URL=<alamat backend>/api`.
- [ ] **Step 2:** Login `admin` / `admin123` → beranda admin muncul. Login guru dan wali dari seeder → masing-masing ke berandanya.
- [ ] **Step 3:** Daftarkan satu siswa dengan kamera belakang. Pastikan "Toleh kiri" memang terpicu saat siswa menoleh ke kiri **siswa**. Kalau terbalik, perbaiki `isTurnedToStudentLeft` beserta tesnya.
- [ ] **Step 4:** Cek di database: `face_embedding` berisi 3 array dengan panjang 192, `face_model_version` = `mobilefacenet-v1`, dan `face_enrolled_at` terisi. Progres kelas bertambah 1.
- [ ] **Step 5:** Uji 2 wajah di frame (harus ditolak), matikan Wi-Fi saat Simpan (sampel tetap ada dan bisa dicoba lagi), dan masuk latar belakang di tengah alur (alur mulai dari awal).
- [ ] **Step 6:** Daftar ulang (data tertimpa) dan hapus (status kembali "Belum terdaftar").
- [ ] **Step 7:** Cek ulang batas 0,75 dengan kamera belakang memakai layar prototipe: 2 orang, masing-masing Cocokkan 5 kali, dan 1 orang tidak terdaftar 5 kali. Laporkan hasil Ringkasan.
- [ ] **Step 8:** Laporkan hasil ke pengguna, termasuk konstanta yang diubah.
