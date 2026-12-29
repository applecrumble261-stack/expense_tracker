import 'package:cloud_firestore/cloud_firestore.dart';

/// Model data profil pengguna yang disimpan di koleksi `users` Cloud Firestore.
class UserModel {
  final String userId;
  final String name;
  final String email;
  final DateTime? createdAt;

  const UserModel({
    required this.userId,
    required this.name,
    required this.email,
    this.createdAt,
  });

  /// Mengonversi data dokumen Firestore (Map) menjadi objek [UserModel].
  factory UserModel.fromMap(Map<String, dynamic> map, {String? documentId}) {
    final rawCreatedAt = map['created_at'];
    DateTime? parsedCreatedAt;

    if (rawCreatedAt is Timestamp) {
      parsedCreatedAt = rawCreatedAt.toDate();
    } else if (rawCreatedAt is DateTime) {
      parsedCreatedAt = rawCreatedAt;
    }

    return UserModel(
      userId: (map['user_id'] as String?) ?? documentId ?? '',
      name: (map['name'] as String?) ?? '',
      email: (map['email'] as String?) ?? '',
      createdAt: parsedCreatedAt,
    );
  }

  /// Mengonversi objek [UserModel] menjadi Map untuk disimpan ke Cloud Firestore.
  ///
  /// Saat [useServerTimestamp] bernilai true, `created_at` menggunakan waktu
  /// server Firestore agar konsisten di semua perangkat.
  Map<String, dynamic> toMap({bool useServerTimestamp = false}) {
    return {
      'user_id': userId,
      'name': name,
      'email': email,
      'created_at': useServerTimestamp
          ? FieldValue.serverTimestamp()
          : (createdAt != null ? Timestamp.fromDate(createdAt!) : null),
    };
  }
}
