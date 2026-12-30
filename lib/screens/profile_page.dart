import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../models/user_model.dart';
import '../services/auth_service.dart';

/// Halaman Pengaturan Profil: lihat email, edit nama lengkap, dan Logout.
class ProfilePage extends StatefulWidget {
  final User user;
  final AuthService authService;
  final UserModel? initialProfile;

  const ProfilePage({
    super.key,
    required this.user,
    required this.authService,
    this.initialProfile,
  });

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();

  UserModel? _profile;
  String _savedName = '';
  bool _isLoadingProfile = false;
  bool _isSaving = false;
  bool _isLoggingOut = false;
  bool _hasUpdatedName = false;
  String? _profileError;

  bool get _isBusy => _isSaving || _isLoggingOut || _isLoadingProfile;

  @override
  void initState() {
    super.initState();
    _profile = widget.initialProfile;
    _savedName = _profile?.name.trim() ?? '';
    _nameController.text = _savedName;

    if (_profile == null) {
      _loadProfile();
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _loadProfile() async {
    setState(() {
      _isLoadingProfile = true;
      _profileError = null;
    });

    try {
      final profile = await widget.authService.getUserProfile(widget.user.uid);
      if (!mounted) return;
      setState(() {
        _profile = profile;
        _savedName = profile?.name.trim() ?? '';
        _nameController.text = _savedName;
      });
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() {
        _profileError = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _profileError = 'Gagal memuat profil pengguna. Silakan coba lagi.';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoadingProfile = false;
        });
      }
    }
  }

  String? _validateName(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return 'Nama lengkap wajib diisi.';
    }
    if (trimmed.length < 2) {
      return 'Nama lengkap minimal 2 karakter.';
    }
    return null;
  }

  Future<void> _handleSaveName() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    final newName = _nameController.text.trim();
    if (newName == _savedName) {
      _showInfoSnackBar('Tidak ada perubahan nama.');
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() => _isSaving = true);

    try {
      await widget.authService.updateUserName(
        userId: widget.user.uid,
        name: newName,
      );

      if (!mounted) return;
      setState(() {
        _savedName = newName;
        _hasUpdatedName = true;
        _profile = UserModel(
          userId: widget.user.uid,
          name: newName,
          email: _profile?.email.isNotEmpty == true
              ? _profile!.email
              : (widget.user.email ?? ''),
          createdAt: _profile?.createdAt,
        );
      });
      _showSuccessSnackBar('Nama lengkap berhasil diperbarui.');
    } on AuthException catch (e) {
      if (!mounted) return;
      _showErrorSnackBar(e.message);
    } catch (_) {
      if (!mounted) return;
      _showErrorSnackBar(
        'Gagal memperbarui nama lengkap. Silakan coba lagi.',
      );
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  Future<void> _confirmAndLogout() async {
    final shouldLogout = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final colorScheme = Theme.of(dialogContext).colorScheme;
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
                backgroundColor: colorScheme.error,
                foregroundColor: colorScheme.onError,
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
      if (!mounted) return;
      // Kembali ke root agar AuthGate otomatis menampilkan LoginPage.
      Navigator.of(context).popUntil((route) => route.isFirst);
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

  void _showInfoSnackBar(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          behavior: SnackBarBehavior.floating,
        ),
      );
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
    final displayEmail = _profile?.email.isNotEmpty == true
        ? _profile!.email
        : (widget.user.email ?? '-');

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          Navigator.of(context).pop(_hasUpdatedName);
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Pengaturan Profil'),
          leading: IconButton(
            onPressed: _isLoggingOut
                ? null
                : () => Navigator.of(context).pop(_hasUpdatedName),
            icon: const Icon(Icons.arrow_back_rounded),
            tooltip: 'Kembali',
          ),
        ),
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Form(
                          key: _formKey,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Center(
                                child: CircleAvatar(
                                  radius: 40,
                                  backgroundColor: colorScheme.primary
                                      .withValues(alpha: 0.12),
                                  child: Icon(
                                    Icons.person_rounded,
                                    size: 44,
                                    color: colorScheme.primary,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 20),
                              if (_isLoadingProfile) ...[
                                const Center(
                                  child: CircularProgressIndicator(),
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  'Memuat data profil...',
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.bodyMedium,
                                ),
                              ] else ...[
                                if (_profileError != null) ...[
                                  Container(
                                    padding: const EdgeInsets.all(12),
                                    margin: const EdgeInsets.only(bottom: 16),
                                    decoration: BoxDecoration(
                                      color: colorScheme.error
                                          .withValues(alpha: 0.08),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            _profileError!,
                                            style: theme.textTheme.bodySmall
                                                ?.copyWith(
                                              color: colorScheme.error,
                                            ),
                                          ),
                                        ),
                                        TextButton(
                                          onPressed: _loadProfile,
                                          child: const Text('Coba Lagi'),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                                TextFormField(
                                  initialValue: displayEmail,
                                  enabled: false,
                                  decoration: const InputDecoration(
                                    labelText: 'Email',
                                    prefixIcon: Icon(Icons.email_outlined),
                                  ),
                                ),
                                const SizedBox(height: 16),
                                TextFormField(
                                  controller: _nameController,
                                  enabled: !_isBusy,
                                  textCapitalization: TextCapitalization.words,
                                  textInputAction: TextInputAction.done,
                                  onFieldSubmitted: (_) {
                                    if (!_isBusy) {
                                      _handleSaveName();
                                    }
                                  },
                                  decoration: const InputDecoration(
                                    labelText: 'Nama Lengkap',
                                    hintText: 'Masukkan nama lengkap Anda',
                                    prefixIcon: Icon(Icons.person_outline),
                                  ),
                                  validator: _validateName,
                                ),
                                const SizedBox(height: 24),
                                ElevatedButton(
                                  onPressed: _isBusy ? null : _handleSaveName,
                                  child: _isSaving
                                      ? const SizedBox(
                                          width: 20,
                                          height: 20,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2.5,
                                          ),
                                        )
                                      : const Text('Simpan Perubahan'),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    OutlinedButton.icon(
                      onPressed: _isBusy ? null : _confirmAndLogout,
                      icon: _isLoggingOut
                          ? SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.5,
                                color: colorScheme.error,
                              ),
                            )
                          : Icon(
                              Icons.logout_rounded,
                              color: colorScheme.error,
                            ),
                      label: Text(
                        'Keluar',
                        style: TextStyle(
                          color: colorScheme.error,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                        side: BorderSide(color: colorScheme.error),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
