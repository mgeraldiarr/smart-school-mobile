import 'package:flutter/material.dart';

/// Satu-satunya sumber warna aplikasi. Pakai konstanta di sini, jangan menulis
/// `Color(0x...)` di layar. Pengecualian: hiasan sekali pakai (gradasi
/// ilustrasi, bayangan) dan lapisan kamera di layar scan wajah.
class AppColors {
  // Tema Material (Sesuai Figma)
  static const Color primary = Color(0xFF1E3A8A); // Deep Navy
  static const Color primaryBlue = Color(0xFF2563EB); // Accent Blue
  static const Color primaryLight = Color(0xFFEFF6FF); // Soft Blue Tint

  // Biru utama: tombol, tautan, ikon aktif
  static const Color brandBlue = Color(0xFF1A6FCC); // Tombol & Aksen
  static const Color brandBlueDeep = Color(0xFF1650B0); // Judul Brand
  static const Color brandBlueBright = Color(0xFF3D9DF2); // Gradasi Logo
  static const Color brandTint = Color(0xFFEAF3FE); // Latar ikon & label biru
  static const Color brandBorder = Color(0xFFB5D1F8); // Garis kartu/tombol biru
  static const Color headerTint = Color(0xFFE8F2FD); // Latar Header Login

  // Gradasi header & kartu biru
  static const Color gradientStart = Color(0xFF1560C4);
  static const Color gradientEnd = Color(0xFF2B8FEB);

  // Status: warna dasar untuk ikon/titik, `...Text` (lebih gelap) untuk
  // tulisan dan tombol, `...Tint` untuk latar.
  static const Color successGreen = Color(0xFF10B981);
  static const Color successText = Color(0xFF2E7D32); // Hadir
  static const Color successTint = Color(0xFFE4F6EB);
  static const Color warningOrange = Color(0xFFF59E0B);
  static const Color warningText = Color(0xFFB45309);
  static const Color warningTint = Color(0xFFFEF0D8);
  static const Color dangerRed = Color(0xFFEF4444);
  static const Color dangerText = Color(0xFFC62828); // Alpa, hapus, keluar
  static const Color dangerTint = Color(0xFFFDE7E7);
  static const Color infoBlue = Color(0xFF0EA5E9);
  static const Color sickPurple = Color(0xFF7B1FA2); // Sakit
  static const Color permitOrange = Color(0xFFE65100); // Izin

  // Aksen tambahan (wali kelas, pembeda mapel)
  static const Color violet = Color(0xFF7A63CD);
  static const Color violetTint = Color(0xFFEFEBFB);

  // Netral & Background
  static const Color background = Color(0xFFF8FAFC); // Latar bawaan Scaffold
  static const Color pageBackground = Color(0xFFF5F8FD); // Latar halaman guru & wali
  static const Color surface = Colors.white; // Card White
  static const Color textDark = Color(0xFF0F172A); // Judul / Text Utama
  static const Color textMuted = Color(0xFF64748B); // Subtitle / Label
  static const Color textFaint = Color(0xFF94A3B8); // Jam, ikon panah, nonaktif
  static const Color border = Color(0xFFE2E8F0); // Garis Pembatas
}
