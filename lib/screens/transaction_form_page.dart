import 'package:flutter/material.dart';

import '../models/transaction_model.dart';
import '../services/firestore_service.dart';

/// Halaman form untuk Tambah Transaksi (Create) dan Edit Transaksi (Update).
class TransactionFormPage extends StatefulWidget {
  final String userId;
  final FirestoreService firestoreService;
  final TransactionModel? existingTransaction;
  final List<String> availableCategories;

  const TransactionFormPage({
    super.key,
    required this.userId,
    required this.firestoreService,
    this.existingTransaction,
    this.availableCategories = const [],
  });

  @override
  State<TransactionFormPage> createState() => _TransactionFormPageState();
}

class _TransactionFormPageState extends State<TransactionFormPage> {
  static final DateTime _firstAllowedDate = DateTime(2020, 1, 1);
  static final DateTime _lastAllowedDate = DateTime(2030, 12, 31);

  static const List<String> _defaultIncomeCategories = [
    'Gaji',
    'Uang Saku',
    'Bonus',
    'Lainnya',
  ];

  static const List<String> _defaultExpenseCategories = [
    'Makan',
    'Transportasi',
    'Belanja',
    'Tagihan',
    'Lainnya',
  ];

  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _amountController = TextEditingController();

  late String _selectedType;
  late DateTime _selectedDate;
  String? _selectedCategory;
  bool _isSaving = false;

  bool get _isEditMode => widget.existingTransaction != null;

  @override
  void initState() {
    super.initState();
    final existing = widget.existingTransaction;

    if (existing != null) {
      _titleController.text = existing.title;
      // Tampilkan nominal tanpa ".0" jika bilangan bulat agar lebih rapi saat diedit.
      _amountController.text = existing.amount % 1 == 0
          ? existing.amount.round().toString()
          : existing.amount.toString();
      _selectedType =
          existing.type == 'pemasukan' ? 'pemasukan' : 'pengeluaran';
      _selectedDate = _clampDate(existing.date);
      _selectedCategory = existing.categoryName.trim().isNotEmpty
          ? existing.categoryName.trim()
          : _buildCategoryOptions(_selectedType).first;
    } else {
      _selectedType = 'pengeluaran';
      _selectedDate = _clampDate(DateTime.now());
      _selectedCategory = _buildCategoryOptions(_selectedType).first;
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _amountController.dispose();
    super.dispose();
  }

  DateTime _clampDate(DateTime date) {
    final normalized = DateTime(date.year, date.month, date.day);
    if (normalized.isBefore(_firstAllowedDate)) {
      return _firstAllowedDate;
    }
    if (normalized.isAfter(_lastAllowedDate)) {
      return _lastAllowedDate;
    }
    return normalized;
  }

  /// Menyusun opsi kategori: default sesuai tipe + kategori Firestore + kategori lama (Edit).
  List<String> _buildCategoryOptions(String type) {
    final defaults = type == 'pemasukan'
        ? _defaultIncomeCategories
        : _defaultExpenseCategories;
    final options = <String>{
      ...defaults,
      ...widget.availableCategories
          .map((c) => c.trim())
          .where((c) => c.isNotEmpty),
    };

    // Pada mode Edit, pastikan kategori lama selalu tersedia agar dropdown tidak error.
    final existingCategory = widget.existingTransaction?.categoryName.trim();
    if (existingCategory != null && existingCategory.isNotEmpty) {
      options.add(existingCategory);
    }

    return options.toList();
  }

  String _generateCategoryId(String categoryName) {
    final normalized = categoryName
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    return normalized.isNotEmpty ? 'cat_$normalized' : 'cat_lainnya';
  }

  /// Membersihkan spasi dan pemisah ribuan sebelum parsing nominal.
  double? _parseAmount(String raw) {
    final cleaned = raw
        .trim()
        .replaceAll(RegExp(r'\s+'), '')
        .replaceAll('.', '')
        .replaceAll(',', '');
    if (cleaned.isEmpty) {
      return null;
    }
    return double.tryParse(cleaned);
  }

  String? _validateTitle(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Judul transaksi wajib diisi.';
    }
    return null;
  }

  String? _validateAmount(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Nominal wajib diisi.';
    }
    final parsed = _parseAmount(value);
    if (parsed == null || parsed <= 0) {
      return 'Nominal harus berupa angka lebih dari 0.';
    }
    return null;
  }

  String? _validateCategory(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Kategori wajib dipilih.';
    }
    return null;
  }

  Future<void> _pickDate() async {
    if (_isSaving) return;
    FocusScope.of(context).unfocus();

    final picked = await showDatePicker(
      context: context,
      initialDate: _clampDate(_selectedDate),
      firstDate: _firstAllowedDate,
      lastDate: _lastAllowedDate,
      helpText: 'Pilih Tanggal Transaksi',
      cancelText: 'Batal',
      confirmText: 'Pilih',
    );

    if (picked != null && mounted) {
      setState(() {
        _selectedDate = DateTime(picked.year, picked.month, picked.day);
      });
    }
  }

  void _onTypeChanged(String newType) {
    if (_isSaving || _selectedType == newType) return;
    setState(() {
      _selectedType = newType;
      final options = _buildCategoryOptions(newType);
      if (_selectedCategory == null || !options.contains(_selectedCategory)) {
        _selectedCategory = options.isNotEmpty ? options.first : null;
      } else if (!_isEditMode) {
        _selectedCategory = options.first;
      }
    });
  }

  Future<void> _handleSave() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    if (_selectedType != 'pemasukan' && _selectedType != 'pengeluaran') {
      _showErrorSnackBar('Tipe transaksi wajib dipilih.');
      return;
    }

    final parsedAmount = _parseAmount(_amountController.text);
    if (parsedAmount == null || parsedAmount <= 0) {
      _showErrorSnackBar('Nominal harus berupa angka lebih dari 0.');
      return;
    }

    final categoryName = _selectedCategory?.trim() ?? '';
    if (categoryName.isEmpty) {
      _showErrorSnackBar('Kategori wajib dipilih.');
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() => _isSaving = true);

    final existing = widget.existingTransaction;
    final categoryId =
        (existing != null && existing.categoryName == categoryName && existing.categoryId.isNotEmpty)
            ? existing.categoryId
            : _generateCategoryId(categoryName);

    final transaction = TransactionModel(
      id: existing?.id ?? '',
      userId: widget.userId,
      title: _titleController.text.trim(),
      amount: parsedAmount,
      type: _selectedType,
      categoryId: categoryId,
      categoryName: categoryName,
      date: _selectedDate,
      createdAt: existing?.createdAt,
    );

    try {
      if (_isEditMode) {
        await widget.firestoreService.updateTransaction(transaction);
      } else {
        await widget.firestoreService.addTransaction(transaction);
      }

      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on FirestoreException catch (e) {
      if (!mounted) return;
      _showErrorSnackBar(e.message);
    } catch (_) {
      if (!mounted) return;
      _showErrorSnackBar(
        'Gagal menyimpan transaksi. Periksa koneksi internet Anda lalu coba lagi.',
      );
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  void _showErrorSnackBar(String message) {
    final colorScheme = Theme.of(context).colorScheme;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: colorScheme.error,
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final categoryOptions = _buildCategoryOptions(_selectedType);
    final safeCategoryValue = categoryOptions.contains(_selectedCategory)
        ? _selectedCategory
        : (categoryOptions.isNotEmpty ? categoryOptions.first : null);

    return Scaffold(
      appBar: AppBar(
        title: Text(_isEditMode ? 'Edit Transaksi' : 'Tambah Transaksi'),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Tipe Transaksi',
                          style: theme.textTheme.labelLarge?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: _TypeOptionButton(
                                label: 'Pengeluaran',
                                icon: Icons.arrow_upward_rounded,
                                isSelected: _selectedType == 'pengeluaran',
                                activeColor: colorScheme.error,
                                enabled: !_isSaving,
                                onTap: () => _onTypeChanged('pengeluaran'),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: _TypeOptionButton(
                                label: 'Pemasukan',
                                icon: Icons.arrow_downward_rounded,
                                isSelected: _selectedType == 'pemasukan',
                                activeColor: colorScheme.secondary,
                                enabled: !_isSaving,
                                onTap: () => _onTypeChanged('pemasukan'),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 18),
                        TextFormField(
                          controller: _titleController,
                          enabled: !_isSaving,
                          textCapitalization: TextCapitalization.sentences,
                          textInputAction: TextInputAction.next,
                          decoration: const InputDecoration(
                            labelText: 'Judul Transaksi',
                            hintText: 'Contoh: Makan Siang Kampus',
                            prefixIcon: Icon(Icons.edit_note_rounded),
                          ),
                          validator: _validateTitle,
                        ),
                        const SizedBox(height: 16),
                        TextFormField(
                          controller: _amountController,
                          enabled: !_isSaving,
                          keyboardType: TextInputType.number,
                          textInputAction: TextInputAction.done,
                          decoration: const InputDecoration(
                            labelText: 'Nominal (Rp)',
                            hintText: 'Contoh: 25000',
                            prefixIcon: Icon(Icons.payments_outlined),
                          ),
                          validator: _validateAmount,
                        ),
                        const SizedBox(height: 16),
                        DropdownButtonFormField<String>(
                          key: ValueKey('form_cat_${_selectedType}_$safeCategoryValue'),
                          initialValue: safeCategoryValue,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Kategori',
                            prefixIcon: Icon(Icons.category_outlined),
                          ),
                          items: categoryOptions
                              .map(
                                (category) => DropdownMenuItem(
                                  value: category,
                                  child: Text(
                                    category,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              )
                              .toList(),
                          onChanged: _isSaving
                              ? null
                              : (value) {
                                  setState(() => _selectedCategory = value);
                                },
                          validator: _validateCategory,
                        ),
                        const SizedBox(height: 16),
                        InkWell(
                          onTap: _isSaving ? null : _pickDate,
                          borderRadius: BorderRadius.circular(12),
                          child: InputDecorator(
                            decoration: const InputDecoration(
                              labelText: 'Tanggal Transaksi',
                              prefixIcon: Icon(Icons.calendar_today_outlined),
                              suffixIcon: Icon(Icons.arrow_drop_down_rounded),
                            ),
                            child: Text(
                              formatTanggalIndonesia(_selectedDate),
                              style: theme.textTheme.bodyLarge,
                            ),
                          ),
                        ),
                        const SizedBox(height: 24),
                        ElevatedButton(
                          onPressed: _isSaving ? null : _handleSave,
                          child: _isSaving
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.5,
                                  ),
                                )
                              : Text(
                                  _isEditMode ? 'Simpan Perubahan' : 'Simpan',
                                ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TypeOptionButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool isSelected;
  final Color activeColor;
  final bool enabled;
  final VoidCallback onTap;

  const _TypeOptionButton({
    required this.label,
    required this.icon,
    required this.isSelected,
    required this.activeColor,
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final borderColor = isSelected
        ? activeColor
        : colorScheme.onSurface.withValues(alpha: 0.2);
    final bgColor = isSelected
        ? activeColor.withValues(alpha: 0.12)
        : colorScheme.surface;
    final fgColor = isSelected
        ? activeColor
        : colorScheme.onSurface.withValues(alpha: 0.75);

    return InkWell(
      onTap: enabled ? onTap : null,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: borderColor,
            width: isSelected ? 1.5 : 1,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 18, color: fgColor),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: fgColor,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
