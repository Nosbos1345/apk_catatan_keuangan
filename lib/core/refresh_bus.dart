import 'package:flutter/foundation.dart';

/// Sinyal global "data berubah" (mis. setelah restore backup) supaya
/// semua tab di [MainShell] memuat ulang tanpa perlu restart aplikasi.
class RefreshBus extends ChangeNotifier {
  void ping() => notifyListeners();
}

final refreshBus = RefreshBus();
