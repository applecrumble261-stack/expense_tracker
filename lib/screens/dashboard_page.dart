import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../models/transaction_model.dart';
import '../models/user_model.dart';
import '../services/auth_service.dart';
import '../services/firestore_service.dart';
import '../widgets/summary_card.dart';
import '../widgets/transaction_tile.dart';
import 'transaction_form_page.dart';

/// Halaman Dashboard utama: ringkasan saldo, filter, dan daftar transaksi pengguna.
class DashboardPage extends StatefulWidget {
  final User user;
  final AuthService authService;
  final FirestoreService? firestoreService;

  const DashboardPage({
    super.key,
    required this.user,
    required this.authService,
    this.firestoreService,
  });

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  static const String _allFilterValue = 'semua';
  static const Duration _initialLoadTimeout = Duration(seconds: 15);

  late final FirestoreService _firestoreService;
  StreamSubscription<List<TransactionModel>>? _transactionsSubscription;
  Timer? _loadTimeoutTimer;

  // State profil pengguna (Fitur 1)
  UserModel? _profile;
  bool _isLoadingProfile = true;
  String? _profileError;
  bool _isLoggingOut = false;

  // State transaksi & kategori (Fitur 2)
  List<TransactionModel> _allTransactions = [];
  List<String> _remoteCategories = [];
  bool _isLoadingTransactions = true;
  String? _transactionsError;

  // State filter
  String _selectedType = _allFilterValue;
  String _selectedMonth = _allFilterValue;
  String _selectedCategory = _allFilterValue;

  @override
  void initState() {
    super.initState();
    _firestoreService = widget.firestoreService ?? FirestoreService();
    _loadUserProfile();
    _loadCategoryNames();
    _subscribeTransactions();
  }

  @override
  void dispose() {
    _loadTimeoutTimer?.cancel();
    _transactionsSubscription?.cancel();
    super.dispose();
  }

  bool get _hasActiveFilter =>
      _selectedType != _allFilterValue ||
      _selectedMonth != _allFilterValue ||
      _selectedCategory != _allFilterValue;

  List<String> get _availableMonths {
    final months = <String>{
      for (final tx in _allTransactions) tx.monthKey,
    }.toList()
      ..sort((a, b) => b.compareTo(a));
    return months;
  }

  List<String> get _availableCategories {
    final categories = <String>{
      ..._remoteCategories,
      for (final tx in _allTransactions)
        if (tx.categoryName.isNotEmpty) tx.categoryName,
    }.toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return categories;
  }

  List<TransactionModel> get _filteredTransactions {
    return _allTransactions.where((tx) {
      if (_selectedType != _allFilterValue && tx.type != _selectedType) {
        return false;
      }
      if (_selectedMonth != _allFilterValue && tx.monthKey != _selectedMonth) {
        return false;
      }
      if (_selectedCategory != _allFilterValue &&
          tx.categoryName != _selectedCategory) {
        return false;
      }
      return true;
    }).toList();
  }

  Future<void> _loadUserProfile() async {
    setState(() {
      _isLoadingProfile = true;
      _profileError = null;
    });

    try {
      final profile = await widget.authService.getUserProfile(widget.user.uid);
      if (!mounted) return;
      setState(() {
        _profile = profile;
      });
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() {
        _profileError = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _profileError = 'Gagal memuat profil pengguna.';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoadingProfile = false;
        });
      }
    }
  }

  Future<void> _loadCategoryNames() async {
    try {
      final names = await _firestoreService.getCategoryNames(widget.user.uid);
      if (!mounted) return;
      setState(() {
        _remoteCategories = names;
        if (_selectedCategory != _allFilterValue &&
            !_availableCategories.contains(_selectedCategory)) {
          _selectedCategory = _allFilterValue;
        }
      });
    } catch (_) {
      // Filter kategori tetap dapat memakai kategori dari data transaksi.
    }
  }

  void _subscribeTransactions() {
    _loadTimeoutTimer?.cancel();
    _transactionsSubscription?.cancel();

    setState(() {
      _isLoadingTransactions = true;
      _transactionsError = null;
    });

    // Pastikan loading tidak berjalan terus-menerus bila koneksi bermasalah.
    _loadTimeoutTimer = Timer(_initialLoadTimeout, () {
      if (!mounted || !_isLoadingTransactions) return;
      setState(() {
        _isLoadingTransactions = false;
        _transactionsError =
            'Koneksi internet bermasalah atau waktu tunggu habis. Silakan coba lagi.';
      });
    });

    try {
      _transactionsSubscription = _firestoreService
          .watchTransactions(widget.user.uid)
          .listen(
            (items) {
              _loadTimeoutTimer?.cancel();
              if (!mounted) return;
              setState(() {
                _allTransactions = items;
                _isLoadingTransactions = false;
                _transactionsError = null;
                _sanitizeSelectedFilters();
              });
            },
            onError: (Object error) {
              _loadTimeoutTimer?.cancel();
              if (!mounted) return;
              setState(() {
                _isLoadingTransactions = false;
                _transactionsError = error is FirestoreException
                    ? error.message
                    : 'Gagal memuat data transaksi. Silakan coba lagi.';
              });
            },
          );
    } on FirestoreException catch (e) {
      _loadTimeoutTimer?.cancel();
      if (!mounted) return;
      setState(() {
        _isLoadingTransactions = false;
        _transactionsError = e.message;
      });
    }
  }

  void _sanitizeSelectedFilters() {
    if (_selectedMonth != _allFilterValue &&
        !_availableMonths.contains(_selectedMonth)) {
      _selectedMonth = _allFilterValue;
    }
    if (_selectedCategory != _allFilterValue &&
        !_availableCategories.contains(_selectedCategory)) {
      _selectedCategory = _allFilterValue;
    }
  }

  Future<void> _handleRefresh() async {
    await Future.wait([
      _loadUserProfile(),
      _loadCategoryNames(),
    ]);

    try {
      final freshItems =
          await _firestoreService.getTransactions(widget.user.uid);
      if (!mounted) return;
      setState(() {
        _allTransactions = freshItems;
        _transactionsError = null;
        _isLoadingTransactions = false;
        _sanitizeSelectedFilters();
      });
    } on FirestoreException catch (e) {
      if (!mounted) return;
      setState(() {
        _transactionsError = e.message;
        _isLoadingTransactions = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _transactionsError = 'Gagal memuat ulang data transaksi.';
        _isLoadingTransactions = false;
      });
    }
  }

  void _resetFilters() {
    setState(() {
      _selectedType = _allFilterValue;
      _selectedMonth = _allFilterValue;
      _selectedCategory = _allFilterValue;
    });
  }

  Future<void> _openTransactionForm({TransactionModel? existing}) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => TransactionFormPage(
          userId: widget.user.uid,
          firestoreService: _firestoreService,
          existingTransaction: existing,
          availableCategories: _availableCategories,
        ),
      ),
    );

    if (saved == true && mounted) {
      _showSuccessSnackBar(
        existing != null
            ? 'Transaksi berhasil diperbarui.'
            : 'Transaksi berhasil ditambahkan.',
      );
    }
  }

  Future<void> _confirmAndDeleteTransaction(
    TransactionModel transaction,
  ) async {
    final colorScheme = Theme.of(context).colorScheme;
    final titleLabel =
        transaction.title.isNotEmpty ? transaction.title : 'Tanpa Judul';

    final shouldDelete = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Konfirmasi Hapus'),
          content: Text(
            'Apakah Anda yakin ingin menghapus transaksi "$titleLabel"?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Batal'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              style: ElevatedButton.styleFrom(
                backgroundColor: colorScheme.error,
                foregroundColor: colorScheme.onError,
                minimumSize: const Size(88, 40),
              ),
              child: const Text('Hapus'),
            ),
          ],
        );
      },
    );

    if (shouldDelete != true || !mounted) {
      return;
    }

    try {
      await _firestoreService.deleteTransaction(
        userId: widget.user.uid,
        transactionId: transaction.id,
      );
      if (!mounted) return;
      _showSuccessSnackBar('Transaksi berhasil dihapus.');
    } on FirestoreException catch (e) {
      if (!mounted) return;
      _showErrorSnackBar(e.message);
    } catch (_) {
      if (!mounted) return;
      _showErrorSnackBar('Gagal menghapus transaksi. Silakan coba lagi.');
    }
  }

  void _showSuccessSnackBar(String message) {
    final colorScheme = Theme.of(context).colorScheme;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: colorScheme.secondary,
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  Future<void> _confirmAndLogout() async {
    final shouldLogout = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Konfirmasi Keluar'),
          content: const Text('Apakah Anda yakin ingin keluar?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Batal'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              style: ElevatedButton.styleFrom(
                minimumSize: const Size(88, 40),
              ),
              child: const Text('Keluar'),
            ),
          ],
        );
      },
    );

    if (shouldLogout != true || !mounted) {
      return;
    }

    setState(() => _isLoggingOut = true);

    try {
      await widget.authService.logout();
    } on AuthException catch (e) {
      if (!mounted) return;
      _showErrorSnackBar(e.message);
    } catch (_) {
      if (!mounted) return;
      _showErrorSnackBar('Gagal keluar dari akun. Silakan coba lagi.');
    } finally {
      if (mounted) {
        setState(() => _isLoggingOut = false);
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
    final filtered = _filteredTransactions;

    double totalIncome = 0;
    double totalExpense = 0;
    for (final tx in filtered) {
      if (tx.isIncome) {
        totalIncome += tx.amount;
      } else if (tx.isExpense) {
        totalExpense += tx.amount;
      }
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Expense Tracker'),
        actions: [
          IconButton(
            onPressed: _isLoggingOut ? null : _confirmAndLogout,
            icon: _isLoggingOut
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.logout_rounded),
            tooltip: 'Keluar',
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _isLoggingOut ? null : () => _openTransactionForm(),
        backgroundColor: theme.colorScheme.primary,
        foregroundColor: theme.colorScheme.onPrimary,
        tooltip: 'Tambah Transaksi',
        child: const Icon(Icons.add_rounded),
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _handleRefresh,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
                children: [
                  _buildGreetingHeader(theme),
                  const SizedBox(height: 16),
                  SummaryCard(
                    totalIncome: totalIncome,
                    totalExpense: totalExpense,
                  ),
                  const SizedBox(height: 20),
                  _buildFilterSection(theme),
                  const SizedBox(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Daftar Transaksi Terbaru',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      if (!_isLoadingTransactions && _transactionsError == null)
                        Text(
                          '${filtered.length} transaksi',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurface
                                .withValues(alpha: 0.65),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _buildTransactionContent(theme, filtered),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildGreetingHeader(ThemeData theme) {
    final colorScheme = theme.colorScheme;
    final displayName = _profile?.name.trim() ?? '';
    final displayEmail = _profile?.email.isNotEmpty == true
        ? _profile!.email
        : (widget.user.email ?? '');

    final greeting = _isLoadingProfile
        ? 'Memuat profil...'
        : (displayName.isNotEmpty ? 'Halo, $displayName!' : 'Halo!');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          greeting,
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.bold,
            color: colorScheme.onSurface,
          ),
        ),
        if (displayEmail.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(
            displayEmail,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurface.withValues(alpha: 0.65),
            ),
          ),
        ],
        if (_profileError != null) ...[
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Text(
                  _profileError!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.error,
                  ),
                ),
              ),
              TextButton(
                onPressed: _loadUserProfile,
                child: const Text('Coba Lagi'),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildFilterSection(ThemeData theme) {
    final colorScheme = theme.colorScheme;
    final months = _availableMonths;
    final categories = _availableCategories;

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Filter Transaksi',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                if (_hasActiveFilter)
                  TextButton.icon(
                    onPressed: _resetFilters,
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: const Text('Reset Filter'),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _buildTypeChip('Semua', _allFilterValue, colorScheme),
                  const SizedBox(width: 8),
                  _buildTypeChip('Pemasukan', 'pemasukan', colorScheme),
                  const SizedBox(width: 8),
                  _buildTypeChip('Pengeluaran', 'pengeluaran', colorScheme),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    key: ValueKey('month_$_selectedMonth'),
                    initialValue: _selectedMonth,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Bulan',
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                    ),
                    items: [
                      const DropdownMenuItem(
                        value: _allFilterValue,
                        child: Text(
                          'Semua Bulan',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      ...months.map(
                        (monthKey) => DropdownMenuItem(
                          value: monthKey,
                          child: Text(
                            formatBulanIndonesia(monthKey),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ],
                    onChanged: (value) {
                      if (value == null) return;
                      setState(() => _selectedMonth = value);
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    key: ValueKey('category_$_selectedCategory'),
                    initialValue: _selectedCategory,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Kategori',
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                    ),
                    items: [
                      const DropdownMenuItem(
                        value: _allFilterValue,
                        child: Text(
                          'Semua Kategori',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      ...categories.map(
                        (name) => DropdownMenuItem(
                          value: name,
                          child: Text(
                            name,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ],
                    onChanged: (value) {
                      if (value == null) return;
                      setState(() => _selectedCategory = value);
                    },
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTypeChip(
    String label,
    String value,
    ColorScheme colorScheme,
  ) {
    final isSelected = _selectedType == value;
    return ChoiceChip(
      label: Text(label),
      selected: isSelected,
      selectedColor: colorScheme.primary.withValues(alpha: 0.15),
      labelStyle: TextStyle(
        color: isSelected ? colorScheme.primary : colorScheme.onSurface,
        fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
      ),
      side: BorderSide(
        color: isSelected
            ? colorScheme.primary
            : colorScheme.onSurface.withValues(alpha: 0.2),
      ),
      onSelected: (_) {
        setState(() => _selectedType = value);
      },
    );
  }

  Widget _buildTransactionContent(
    ThemeData theme,
    List<TransactionModel> filtered,
  ) {
    final colorScheme = theme.colorScheme;

    if (_isLoadingTransactions) {
      return Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 20),
          child: Column(
            children: [
              const CircularProgressIndicator(),
              const SizedBox(height: 14),
              Text(
                'Memuat data transaksi...',
                style: theme.textTheme.bodyMedium,
              ),
            ],
          ),
        ),
      );
    }

    if (_transactionsError != null) {
      return Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 20),
          child: Column(
            children: [
              Icon(
                Icons.cloud_off_rounded,
                size: 48,
                color: colorScheme.error,
              ),
              const SizedBox(height: 12),
              Text(
                'Gagal Memuat Transaksi',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                _transactionsError!,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurface.withValues(alpha: 0.7),
                ),
              ),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: _subscribeTransactions,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Coba Lagi'),
                style: ElevatedButton.styleFrom(
                  minimumSize: const Size(160, 44),
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (_allTransactions.isEmpty) {
      return Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 20),
          child: Column(
            children: [
              Icon(
                Icons.receipt_long_outlined,
                size: 48,
                color: colorScheme.primary.withValues(alpha: 0.7),
              ),
              const SizedBox(height: 12),
              Text(
                'Belum ada transaksi',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Tekan tombol + di pojok kanan bawah untuk mulai mencatat pemasukan atau pengeluaran pertama Anda.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurface.withValues(alpha: 0.65),
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (filtered.isEmpty) {
      return Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 20),
          child: Column(
            children: [
              Icon(
                Icons.filter_list_off_rounded,
                size: 48,
                color: colorScheme.primary.withValues(alpha: 0.7),
              ),
              const SizedBox(height: 12),
              Text(
                'Tidak ada transaksi yang sesuai filter.',
                textAlign: TextAlign.center,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 12),
              TextButton.icon(
                onPressed: _resetFilters,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Reset Filter'),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      children: [
        for (var i = 0; i < filtered.length; i++) ...[
          TransactionTile(
            transaction: filtered[i],
            onTap: () => _openTransactionForm(existing: filtered[i]),
            onDelete: () => _confirmAndDeleteTransaction(filtered[i]),
          ),
          if (i < filtered.length - 1) const SizedBox(height: 10),
        ],
      ],
    );
  }
}
