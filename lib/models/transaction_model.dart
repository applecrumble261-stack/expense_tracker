import 'package:cloud_firestore/cloud_firestore.dart';

/// Model data transaksi harian yang disimpan di koleksi `transactions` Cloud Firestore.
class TransactionModel {
  final String id;
  final String userId;
  final String title;
  final double amount;
  final String type;
  final String categoryId;
  final String categoryName;
  final DateTime date;
  final DateTime? createdAt;

  const TransactionModel({
    required this.id,
    required this.userId,
    required this.title,
    required this.amount,
    required this.type,
    required this.categoryId,
    required this.categoryName,
    required this.date,
    this.createdAt,
  });

  /// Bernilai true jika transaksi adalah pemasukan.
  bool get isIncome => type == 'pemasukan';

  /// Bernilai true jika transaksi adalah pengeluaran.
  bool get isExpense => type == 'pengeluaran';

  /// Kunci bulan dengan format `YYYY-MM` untuk kebutuhan filter bulan.
  String get monthKey =>
      '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}';

  /// Mengonversi data dokumen Firestore (Map) menjadi objek [TransactionModel].
  factory TransactionModel.fromMap(
    Map<String, dynamic> map, {
    required String documentId,
  }) {
    final rawAmount = map['amount'];
    final double parsedAmount = rawAmount is num ? rawAmount.toDouble() : 0.0;

    final rawType = (map['type'] as String?)?.trim().toLowerCase() ?? '';
    final parsedDate = _parseDateTime(map['date']) ?? DateTime.now();
    final parsedCreatedAt = _parseDateTime(map['created_at']);

    return TransactionModel(
      id: documentId,
      userId: (map['user_id'] as String?) ?? '',
      title: (map['title'] as String?)?.trim() ?? '',
      amount: parsedAmount,
      type: rawType,
      categoryId: (map['category_id'] as String?) ?? '',
      categoryName: (map['category_name'] as String?)?.trim() ?? '',
      date: parsedDate,
      createdAt: parsedCreatedAt,
    );
  }

  /// Mengonversi objek [TransactionModel] menjadi Map untuk disimpan ke Cloud Firestore.
  Map<String, dynamic> toMap({bool useServerTimestamp = false}) {
    return {
      'user_id': userId,
      'title': title,
      'amount': amount,
      'type': type,
      'category_id': categoryId,
      'category_name': categoryName,
      'date': Timestamp.fromDate(date),
      'created_at': useServerTimestamp
          ? FieldValue.serverTimestamp()
          : (createdAt != null ? Timestamp.fromDate(createdAt!) : null),
    };
  }

  static DateTime? _parseDateTime(dynamic value) {
    if (value is Timestamp) {
      return value.toDate();
    }
    if (value is DateTime) {
      return value;
    }
    if (value is String) {
      return DateTime.tryParse(value);
    }
    return null;
  }
}

/// Memformat angka menjadi teks mata uang Rupiah sederhana tanpa paket eksternal.
/// Contoh: `50000` -> `Rp 50.000`, `-25000` -> `-Rp 25.000`.
String formatRupiah(double amount) {
  final isNegative = amount < 0;
  final rounded = amount.abs().round();
  final digits = rounded.toString();
  final buffer = StringBuffer();

  for (var i = 0; i < digits.length; i++) {
    final reverseIndex = digits.length - i;
    buffer.write(digits[i]);
    if (reverseIndex > 1 && reverseIndex % 3 == 1) {
      buffer.write('.');
    }
  }

  final formatted = 'Rp ${buffer.toString()}';
  return isNegative ? '-$formatted' : formatted;
}

const List<String> _shortMonthsId = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'Mei',
  'Jun',
  'Jul',
  'Agu',
  'Sep',
  'Okt',
  'Nov',
  'Des',
];

const List<String> _fullMonthsId = [
  'Januari',
  'Februari',
  'Maret',
  'April',
  'Mei',
  'Juni',
  'Juli',
  'Agustus',
  'September',
  'Oktober',
  'November',
  'Desember',
];

/// Memformat tanggal menjadi format pendek Indonesia, contoh: `29 Des 2026`.
String formatTanggalIndonesia(DateTime date) {
  final day = date.day;
  final month = _shortMonthsId[date.month - 1];
  final year = date.year;
  return '$day $month $year';
}

/// Memformat kunci bulan (`YYYY-MM`) menjadi label Indonesia, contoh: `Desember 2026`.
String formatBulanIndonesia(String monthKey) {
  final parts = monthKey.split('-');
  if (parts.length != 2) {
    return monthKey;
  }
  final year = int.tryParse(parts[0]);
  final month = int.tryParse(parts[1]);
  if (year == null || month == null || month < 1 || month > 12) {
    return monthKey;
  }
  return '${_fullMonthsId[month - 1]} $year';
}
