import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';

import 'theme/app_theme.dart';

/// Kunci aplikasi: PIN 4–6 digit (disimpan sebagai hash + salt di
/// secure storage) dengan opsi buka pakai sidik jari/wajah.
class AppLock extends ChangeNotifier {
  AppLock._();

  static final AppLock instance = AppLock._();

  static const _keyHash = 'app_lock_pin_hash';
  static const _keySalt = 'app_lock_pin_salt';
  static const _keyBiometric = 'app_lock_biometric';

  final _storage = const FlutterSecureStorage();
  final _localAuth = LocalAuthentication();

  bool _enabled = false;
  bool _biometricEnabled = false;

  bool get enabled => _enabled;
  bool get biometricEnabled => _biometricEnabled;

  Future<void> load() async {
    try {
      _enabled = await _storage.read(key: _keyHash) != null;
      _biometricEnabled =
          await _storage.read(key: _keyBiometric) == 'true';
    } catch (_) {
      _enabled = false;
      _biometricEnabled = false;
    }
    notifyListeners();
  }

  Future<void> setPin(String pin) async {
    final salt = _newSalt();
    await _storage.write(key: _keySalt, value: salt);
    await _storage.write(key: _keyHash, value: _hash(pin, salt));
    _enabled = true;
    notifyListeners();
  }

  Future<bool> verifyPin(String pin) async {
    try {
      final salt = await _storage.read(key: _keySalt);
      final hash = await _storage.read(key: _keyHash);
      if (salt == null || hash == null) return false;
      return _hash(pin, salt) == hash;
    } catch (_) {
      return false;
    }
  }

  Future<void> removePin() async {
    await _storage.delete(key: _keyHash);
    await _storage.delete(key: _keySalt);
    await _storage.delete(key: _keyBiometric);
    _enabled = false;
    _biometricEnabled = false;
    notifyListeners();
  }

  Future<bool> canUseBiometrics() async {
    try {
      return await _localAuth.isDeviceSupported() &&
          await _localAuth.canCheckBiometrics;
    } catch (_) {
      return false;
    }
  }

  Future<bool> authenticateBiometric() async {
    if (!_biometricEnabled) return false;
    return authenticateBiometricPreview();
  }

  /// Coba biometrik tanpa syarat flag aktif, untuk mengaktifkan opsi.
  Future<bool> authenticateBiometricPreview() async {
    try {
      return await _localAuth.authenticate(
        localizedReason: 'Aktifkan buka dengan biometrik',
        biometricOnly: true,
      );
    } catch (_) {
      return false;
    }
  }

  Future<void> setBiometricEnabled(bool value) async {
    _biometricEnabled = value;
    await _storage.write(key: _keyBiometric, value: '$value');
    notifyListeners();
  }

  static String _newSalt() {
    final rnd = Random.secure();
    final bytes = List<int>.generate(16, (_) => rnd.nextInt(256));
    return base64Url.encode(bytes);
  }

  static String _hash(String pin, String salt) =>
      sha256.convert(utf8.encode('$salt:$pin')).toString();
}

/// Pembungkus aplikasi: menampilkan layar kunci saat aplikasi baru
/// dibuka atau setelah lama di latar belakang.
class LockGate extends StatefulWidget {
  const LockGate({super.key, required this.child});

  final Widget child;

  @override
  State<LockGate> createState() => _LockGateState();
}

class _LockGateState extends State<LockGate>
    with WidgetsBindingObserver {
  static const _lockAfter = Duration(seconds: 60);

  late bool _locked;
  DateTime? _pausedAt;

  @override
  void initState() {
    super.initState();
    _locked = AppLock.instance.enabled;
    WidgetsBinding.instance.addObserver(this);
    AppLock.instance.addListener(_onLockChanged);
  }

  @override
  void dispose() {
    AppLock.instance.removeListener(_onLockChanged);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _onLockChanged() {
    if (!mounted) return;
    setState(() {
      if (!AppLock.instance.enabled) _locked = false;
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _pausedAt ??= DateTime.now();
    } else if (state == AppLifecycleState.resumed) {
      final pausedAt = _pausedAt;
      _pausedAt = null;
      if (AppLock.instance.enabled &&
          pausedAt != null &&
          DateTime.now().difference(pausedAt) > _lockAfter &&
          !_locked) {
        setState(() => _locked = true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_locked) return widget.child;
    return LockScreen(
      onUnlocked: () => setState(() => _locked = false),
    );
  }
}

class LockScreen extends StatefulWidget {
  const LockScreen({super.key, required this.onUnlocked});

  final VoidCallback onUnlocked;

  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  final _ctrl = TextEditingController();
  String? _error;
  int _attempts = 0;
  DateTime? _blockedUntil;
  Timer? _timer;
  bool _showPin = false;
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    _refreshTimer();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  void _refreshTimer() {
    _timer?.cancel();
    final blocked = _blockedUntil;
    if (blocked == null) return;
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      if (DateTime.now().isBefore(blocked)) {
        setState(() {});
      } else {
        t.cancel();
        setState(() {
          _blockedUntil = null;
          _attempts = 0;
          _error = null;
        });
      }
    });
  }

  int get _blockedSeconds {
    final until = _blockedUntil;
    if (until == null) return 0;
    final diff = until.difference(DateTime.now()).inSeconds;
    return diff < 0 ? 0 : diff;
  }

  Future<void> _submit() async {
    final pin = _ctrl.text.trim();
    if (pin.isEmpty || _blockedSeconds > 0 || _checking) return;
    setState(() => _checking = true);
    final ok = await AppLock.instance.verifyPin(pin);
    if (!mounted) return;
    if (ok) {
      widget.onUnlocked();
      return;
    }
    _attempts++;
    setState(() {
      _checking = false;
      _ctrl.clear();
      if (_attempts >= 5) {
        _blockedUntil =
            DateTime.now().add(const Duration(seconds: 30));
        _error = 'Terlalu banyak percobaan. Tunggu 30 detik.';
        _refreshTimer();
      } else {
        _error = 'PIN salah. Sisa ${5 - _attempts} percobaan.';
      }
    });
  }

  Future<void> _biometric() async {
    final ok = await AppLock.instance.authenticateBiometric();
    if (ok && mounted) widget.onUnlocked();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final blocked = _blockedSeconds;
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    color: AppColors.primarySoft,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Icon(Icons.lock_outline,
                      color: AppColors.primary, size: 34),
                ),
                const SizedBox(height: AppSpacing.md),
                Text('Catatan Keuangan terkunci',
                    style: text.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                Text('Masukkan PIN untuk membuka.',
                    style: text.bodySmall
                        ?.copyWith(color: AppColors.muted)),
                const SizedBox(height: AppSpacing.lg),
                TextField(
                  controller: _ctrl,
                  autofocus: true,
                  obscureText: !_showPin,
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontSize: 24, letterSpacing: 10),
                  decoration: InputDecoration(
                    counterText: '',
                    hintText: '••••',
                    suffixIcon: IconButton(
                      tooltip: _showPin ? 'Sembunyikan' : 'Tampilkan',
                      icon: Icon(_showPin
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined),
                      onPressed: () =>
                          setState(() => _showPin = !_showPin),
                    ),
                  ),
                  onSubmitted: (_) => _submit(),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    blocked > 0
                        ? 'Tunggu $blocked detik lagi.'
                        : _error!,
                    style: text.bodySmall
                        ?.copyWith(color: AppColors.expense),
                  ),
                ],
                const SizedBox(height: AppSpacing.md),
                FilledButton(
                  onPressed: blocked > 0 || _checking ? null : _submit,
                  child: const Text('Buka'),
                ),
                if (AppLock.instance.biometricEnabled) ...[
                  const SizedBox(height: 8),
                  TextButton.icon(
                    onPressed: _biometric,
                    icon: const Icon(Icons.fingerprint),
                    label: const Text('Buka dengan sidik jari'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
