/// Siswa lain yang wajahnya mirip dengan wajah yang akan didaftarkan
/// (409 dari POST /admin/students/{id}/face-enrollment).
class FaceDuplicate {
  final String name;
  final String className;
  final double similarity;

  const FaceDuplicate({required this.name, required this.className, required this.similarity});

  factory FaceDuplicate.fromJson(Map<String, dynamic> json) => FaceDuplicate(
    name: json['name']?.toString() ?? '-',
    className: json['class']?.toString() ?? '-',
    similarity: (json['similarity'] as num?)?.toDouble() ?? 0,
  );

  /// "Budi Santoso (8-A), kemiripan 93%".
  String get label => '$name ($className), kemiripan ${(similarity * 100).round()}%';
}
