import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/transaction_model.dart';

/// Exception khusus untuk pesan error Cloud Firestore dalam Bahasa Indonesia.
class FirestoreException implements Exception {
  final String message;

  const FirestoreException(this.message);

  @override
  String toString() => message;
}

/// Layanan baca data transaksi dan kategori dari Cloud Firestore.
///
/// Seluruh query wajib memfilter `user_id` milik pengguna yang sedang login.
class FirestoreService {
  static const Duration _requestTimeout = Duration(seconds: 15);
  static const String _transactionsCollection = 'transactions';
  static const String _categoriesCollection = 'categories';
  static const String _timeoutMessage =
      'Koneksi internet bermasalah atau waktu tunggu habis. Silakan coba lagi.';

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;

  FirestoreService({
    FirebaseAuth? auth,
    FirebaseFirestore? firestore,
  })  : _auth = auth ?? FirebaseAuth.instance,
        _firestore = firestore ?? FirebaseFirestore.instance;

  /// Memastikan query hanya dijalankan untuk pengguna yang sedang aktif.
  void _validateActiveUser(String userId) {
    final activeUser = _auth.currentUser;
    if (activeUser == null || activeUser.uid != userId) {
      throw const FirestoreException(
        'Sesi pengguna tidak valid. Silakan masuk kembali.',
      );
    }
  }

  /// Stream daftar transaksi milik pengguna secara real-time.
  /// Pengurutan dilakukan di sisi aplikasi (client-side) tanpa composite index.
  Stream<List<TransactionModel>> watchTransactions(String userId) {
    _validateActiveUser(userId);

    return _firestore
        .collection(_transactionsCollection)
        .where('user_id', isEqualTo: userId)
        .snapshots()
        .map((snapshot) {
          final items = snapshot.docs
              .map(
                (doc) => TransactionModel.fromMap(
                  doc.data(),
                  documentId: doc.id,
                ),
              )
              .toList();
          _sortByNewestDate(items);
          return items;
        })
        .handleError((Object error) {
          throw _convertError(error);
        });
  }

  /// Mengambil daftar transaksi sekali tarik (untuk pull-to-refresh / Coba Lagi).
  Future<List<TransactionModel>> getTransactions(String userId) async {
    _validateActiveUser(userId);

    try {
      final snapshot = await _firestore
          .collection(_transactionsCollection)
          .where('user_id', isEqualTo: userId)
          .get()
          .timeout(_requestTimeout);

      final items = snapshot.docs
          .map(
            (doc) => TransactionModel.fromMap(
              doc.data(),
              documentId: doc.id,
            ),
          )
          .toList();
      _sortByNewestDate(items);
      return items;
    } catch (error) {
      throw _convertError(error);
    }
  }

  /// Mengambil daftar nama kategori milik pengguna dari koleksi `categories`.
  Future<List<String>> getCategoryNames(String userId) async {
    _validateActiveUser(userId);

    try {
      final snapshot = await _firestore
          .collection(_categoriesCollection)
          .where('user_id', isEqualTo: userId)
          .get()
          .timeout(_requestTimeout);

      final names = <String>{};
      for (final doc in snapshot.docs) {
        final rawName = doc.data()['name'];
        if (rawName is String && rawName.trim().isNotEmpty) {
          names.add(rawName.trim());
        }
      }

      final sorted = names.toList()
        ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
      return sorted;
    } catch (error) {
      throw _convertError(error);
    }
  }

  /// Menambahkan transaksi baru ke koleksi `transactions`.
  Future<void> addTransaction(TransactionModel transaction) async {
    _validateActiveUser(transaction.userId);
    if (transaction.amount <= 0) {
      throw const FirestoreException('Nominal harus berupa angka lebih dari 0.');
    }

    try {
      await _firestore
          .collection(_transactionsCollection)
          .add(transaction.toMap(useServerTimestamp: true))
          .timeout(_requestTimeout);
    } catch (error) {
      throw _convertError(error);
    }
  }

  /// Memperbarui data transaksi milik pengguna tanpa mengubah `user_id` dan `created_at`.
  Future<void> updateTransaction(TransactionModel transaction) async {
    _validateActiveUser(transaction.userId);
    if (transaction.id.isEmpty) {
      throw const FirestoreException('ID transaksi tidak valid.');
    }
    if (transaction.amount <= 0) {
      throw const FirestoreException('Nominal harus berupa angka lebih dari 0.');
    }

    try {
      final docRef =
          _firestore.collection(_transactionsCollection).doc(transaction.id);
      final snapshot = await docRef.get().timeout(_requestTimeout);

      if (!snapshot.exists) {
        throw const FirestoreException('Data transaksi tidak ditemukan.');
      }

      final ownerId = snapshot.data()?['user_id'] as String?;
      if (ownerId != transaction.userId) {
        throw const FirestoreException(
          'Anda tidak memiliki izin untuk mengubah transaksi ini.',
        );
      }

      await docRef.update({
        'title': transaction.title,
        'amount': transaction.amount,
        'type': transaction.type,
        'category_id': transaction.categoryId,
        'category_name': transaction.categoryName,
        'date': Timestamp.fromDate(transaction.date),
      }).timeout(_requestTimeout);
    } catch (error) {
      throw _convertError(error);
    }
  }

  /// Menghapus transaksi milik pengguna dari koleksi `transactions`.
  Future<void> deleteTransaction({
    required String userId,
    required String transactionId,
  }) async {
    _validateActiveUser(userId);
    if (transactionId.isEmpty) {
      throw const FirestoreException('ID transaksi tidak valid.');
    }

    try {
      final docRef =
          _firestore.collection(_transactionsCollection).doc(transactionId);
      final snapshot = await docRef.get().timeout(_requestTimeout);

      if (!snapshot.exists) {
        throw const FirestoreException('Data transaksi tidak ditemukan.');
      }

      final ownerId = snapshot.data()?['user_id'] as String?;
      if (ownerId != userId) {
        throw const FirestoreException(
          'Anda tidak memiliki izin untuk menghapus transaksi ini.',
        );
      }

      await docRef.delete().timeout(_requestTimeout);
    } catch (error) {
      throw _convertError(error);
    }
  }

  /// Mengurutkan transaksi dari tanggal terbaru ke terlama di sisi aplikasi.
  void _sortByNewestDate(List<TransactionModel> items) {
    items.sort((a, b) {
      final dateComparison = b.date.compareTo(a.date);
      if (dateComparison != 0) {
        return dateComparison;
      }
      final aCreated = a.createdAt ?? a.date;
      final bCreated = b.createdAt ?? b.date;
      return bCreated.compareTo(aCreated);
    });
  }

  FirestoreException _convertError(Object error) {
    if (error is FirestoreException) {
      return error;
    }
    if (error is TimeoutException) {
      return const FirestoreException(_timeoutMessage);
    }
    if (error is FirebaseException) {
      return FirestoreException(_mapFirestoreErrorMessage(error.code));
    }
    return const FirestoreException(
      'Gagal memuat data dari server. Silakan coba lagi.',
    );
  }

  /// Memetakan kode error Cloud Firestore ke pesan Bahasa Indonesia.
  String _mapFirestoreErrorMessage(String code) {
    switch (code) {
      case 'permission-denied':
        return 'Anda tidak memiliki izin untuk mengakses data transaksi ini.';
      case 'unavailable':
      case 'deadline-exceeded':
        return _timeoutMessage;
      case 'not-found':
        return 'Data transaksi tidak ditemukan.';
      case 'failed-precondition':
        return 'Konfigurasi database belum siap. Silakan coba lagi.';
      default:
        return 'Terjadi kesalahan saat mengakses database ($code).';
    }
  }
}
