import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/user_model.dart';

/// Exception khusus untuk menampilkan pesan error autentikasi dalam Bahasa Indonesia.
class AuthException implements Exception {
  final String message;

  const AuthException(this.message);

  @override
  String toString() => message;
}

/// Layanan autentikasi Firebase Authentication dan profil pengguna di Cloud Firestore.
class AuthService {
  static const Duration _requestTimeout = Duration(seconds: 15);
  static const String _usersCollection = 'users';
  static const String _timeoutMessage =
      'Koneksi internet bermasalah atau waktu tunggu habis. Silakan coba lagi.';

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;

  AuthService({
    FirebaseAuth? auth,
    FirebaseFirestore? firestore,
  })  : _auth = auth ?? FirebaseAuth.instance,
        _firestore = firestore ?? FirebaseFirestore.instance;

  /// Stream perubahan status login pengguna secara real-time.
  Stream<User?> get authStateChanges => _auth.authStateChanges();

  /// Pengguna yang sedang login saat ini (null jika belum login).
  User? get currentUser => _auth.currentUser;

  /// Mendaftarkan akun baru menggunakan email & password, lalu menyimpan profil ke Firestore.
  Future<UserModel> register({
    required String name,
    required String email,
    required String password,
  }) async {
    final trimmedName = name.trim();
    final trimmedEmail = email.trim();

    try {
      final credential = await _auth
          .createUserWithEmailAndPassword(
            email: trimmedEmail,
            password: password,
          )
          .timeout(_requestTimeout);

      final user = credential.user;
      if (user == null) {
        throw const AuthException(
          'Pendaftaran gagal. Data pengguna tidak ditemukan.',
        );
      }

      final userModel = UserModel(
        userId: user.uid,
        name: trimmedName,
        email: trimmedEmail,
      );

      // Simpan profil ke koleksi `users` dengan ID dokumen sama dengan UID Firebase Auth.
      await _firestore
          .collection(_usersCollection)
          .doc(user.uid)
          .set(userModel.toMap(useServerTimestamp: true))
          .timeout(_requestTimeout);

      return userModel;
    } on TimeoutException {
      throw const AuthException(_timeoutMessage);
    } on FirebaseAuthException catch (e) {
      throw AuthException(_mapAuthErrorMessage(e.code));
    } on FirebaseException catch (e) {
      throw AuthException(_mapFirestoreErrorMessage(e.code));
    } on AuthException {
      rethrow;
    } catch (_) {
      throw const AuthException(
        'Terjadi kesalahan saat mendaftarkan akun. Silakan coba lagi.',
      );
    }
  }

  /// Masuk ke aplikasi menggunakan email dan password yang sudah terdaftar.
  Future<User> login({
    required String email,
    required String password,
  }) async {
    final trimmedEmail = email.trim();

    try {
      final credential = await _auth
          .signInWithEmailAndPassword(
            email: trimmedEmail,
            password: password,
          )
          .timeout(_requestTimeout);

      final user = credential.user;
      if (user == null) {
        throw const AuthException(
          'Gagal masuk. Data pengguna tidak ditemukan.',
        );
      }

      return user;
    } on TimeoutException {
      throw const AuthException(_timeoutMessage);
    } on FirebaseAuthException catch (e) {
      throw AuthException(_mapAuthErrorMessage(e.code));
    } on AuthException {
      rethrow;
    } catch (_) {
      throw const AuthException(
        'Terjadi kesalahan saat mencoba masuk. Silakan coba lagi.',
      );
    }
  }

  /// Mengambil data profil pengguna dari koleksi `users` berdasarkan `user_id` pengguna aktif.
  Future<UserModel?> getUserProfile(String userId) async {
    final activeUser = _auth.currentUser;
    if (activeUser == null || activeUser.uid != userId) {
      throw const AuthException(
        'Sesi pengguna tidak valid. Silakan masuk kembali.',
      );
    }

    try {
      // Query difilter berdasarkan `user_id` pengguna yang sedang login.
      final querySnapshot = await _firestore
          .collection(_usersCollection)
          .where('user_id', isEqualTo: userId)
          .limit(1)
          .get()
          .timeout(_requestTimeout);

      if (querySnapshot.docs.isEmpty) {
        return null;
      }

      final doc = querySnapshot.docs.first;
      return UserModel.fromMap(doc.data(), documentId: doc.id);
    } on TimeoutException {
      throw const AuthException(_timeoutMessage);
    } on FirebaseException catch (e) {
      throw AuthException(_mapFirestoreErrorMessage(e.code));
    } on AuthException {
      rethrow;
    } catch (_) {
      throw const AuthException(
        'Gagal memuat profil pengguna. Silakan coba lagi.',
      );
    }
  }

  /// Memperbarui field `name` pada dokumen profil pengguna di koleksi `users`.
  /// Tidak menimpa `user_id`, `email`, maupun `created_at`.
  Future<void> updateUserName({
    required String userId,
    required String name,
  }) async {
    final activeUser = _auth.currentUser;
    if (activeUser == null || activeUser.uid != userId) {
      throw const AuthException(
        'Sesi pengguna tidak valid. Silakan masuk kembali.',
      );
    }

    final trimmedName = name.trim();
    if (trimmedName.isEmpty) {
      throw const AuthException('Nama lengkap wajib diisi.');
    }
    if (trimmedName.length < 2) {
      throw const AuthException('Nama lengkap minimal 2 karakter.');
    }

    try {
      await _firestore
          .collection(_usersCollection)
          .doc(userId)
          .update({'name': trimmedName})
          .timeout(_requestTimeout);
    } on TimeoutException {
      throw const AuthException(_timeoutMessage);
    } on FirebaseException catch (e) {
      throw AuthException(_mapFirestoreErrorMessage(e.code));
    } on AuthException {
      rethrow;
    } catch (_) {
      throw const AuthException(
        'Gagal memperbarui nama lengkap. Silakan coba lagi.',
      );
    }
  }

  /// Mengakhiri sesi pengguna saat ini (Logout).
  Future<void> logout() async {
    try {
      await _auth.signOut().timeout(_requestTimeout);
    } on TimeoutException {
      throw const AuthException(_timeoutMessage);
    } on FirebaseAuthException catch (e) {
      throw AuthException(_mapAuthErrorMessage(e.code));
    } catch (_) {
      throw const AuthException(
        'Gagal keluar dari akun. Silakan coba lagi.',
      );
    }
  }

  /// Memetakan kode error Firebase Authentication ke pesan Bahasa Indonesia.
  String _mapAuthErrorMessage(String code) {
    switch (code) {
      case 'invalid-email':
        return 'Format email tidak valid.';
      case 'user-disabled':
        return 'Akun ini telah dinonaktifkan. Hubungi administrator.';
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
        return 'Email atau kata sandi salah.';
      case 'email-already-in-use':
        return 'Email sudah terdaftar. Silakan gunakan email lain atau masuk.';
      case 'weak-password':
        return 'Kata sandi terlalu lemah. Gunakan minimal 6 karakter.';
      case 'operation-not-allowed':
        return 'Metode login email/kata sandi belum diaktifkan di Firebase.';
      case 'too-many-requests':
        return 'Terlalu banyak percobaan. Silakan tunggu beberapa saat lagi.';
      case 'network-request-failed':
        return _timeoutMessage;
      default:
        return 'Autentikasi gagal ($code). Silakan coba lagi.';
    }
  }

  /// Memetakan kode error Cloud Firestore ke pesan Bahasa Indonesia.
  String _mapFirestoreErrorMessage(String code) {
    switch (code) {
      case 'permission-denied':
        return 'Anda tidak memiliki izin untuk mengakses data profil ini.';
      case 'unavailable':
      case 'deadline-exceeded':
        return _timeoutMessage;
      case 'not-found':
        return 'Data profil pengguna tidak ditemukan.';
      default:
        return 'Terjadi kesalahan saat mengakses database ($code).';
    }
  }
}
