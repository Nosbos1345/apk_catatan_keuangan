import 'package:flutter/material.dart';

class Wallet {
  const Wallet({required this.name, required this.balance});
  final String name;

  /// Saldo yang diatur manual lewat layar Kelola. Tidak ikut transaksi.
  final int balance;

  factory Wallet.fromMap(Map<String, Object?> map) => Wallet(
        name: map['name'] as String,
        balance: (map['balance'] as num).toInt(),
      );
}

class WalletBalance {
  const WalletBalance({required this.name, required this.balance});
  final String name;
  final int balance;
}

/// Icon + warna tiap dompet dikenal. Dompet buatan user pakai fallback
/// abu-abu supaya tetap kalem.
class WalletMeta {
  const WalletMeta(this.icon, this.color);
  final IconData icon;
  final Color color;
}

const _known = <String, WalletMeta>{
  'Tunai': WalletMeta(Icons.payments_outlined, Color(0xFF5F6F61)),
  'DANA': WalletMeta(
      Icons.account_balance_wallet_outlined, Color(0xFF5F7585)),
  'ShopeePay':
      WalletMeta(Icons.shopping_bag_outlined, Color(0xFF9A5F4C)),
  'GoPay':
      WalletMeta(Icons.electric_bike_outlined, Color(0xFF6E6A7E)),
  'OVO': WalletMeta(Icons.qr_code_2_outlined, Color(0xFF8F5A5E)),
};

const _fallback =
    WalletMeta(Icons.wallet_outlined, Color(0xFF7C7F7A));

WalletMeta walletMetaOf(String name) {
  for (final entry in _known.entries) {
    if (entry.key.toLowerCase() == name.toLowerCase()) {
      return entry.value;
    }
  }
  return _fallback;
}
