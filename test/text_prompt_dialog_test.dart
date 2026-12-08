import 'package:catatan_keuangan/core/theme/app_theme.dart';
import 'package:catatan_keuangan/ui/widgets/text_prompt_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Regresi: controller tidak boleh di-dispose selagi TextField masih
/// dipakai animasi tutup dialog (dulu memicu `_dependents.isEmpty`).
void main() {
  Future<void> pumpLauncher(
    WidgetTester tester,
    void Function(String?) onResult, {
    String? Function(String)? validator,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                onResult(await TextPromptDialog.show(
                  context,
                  title: 'Buat PIN',
                  obscureText: true,
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  validator: validator,
                ));
              },
              child: const Text('Buka'),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('teks dikembalikan setelah dialog ditutup', (tester) async {
    String? result;
    await pumpLauncher(tester, (value) => result = value);

    await tester.tap(find.text('Buka'));
    await tester.pumpAndSettle();
    expect(find.text('Buat PIN'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField), '1234');
    await tester.tap(find.text('Lanjut'));
    await tester.pumpAndSettle();

    expect(result, '1234');
    expect(find.text('Buat PIN'), findsNothing);
  });

  testWidgets('validasi menahan dialog saat input tidak valid',
      (tester) async {
    String? result;
    await pumpLauncher(
      tester,
      (value) => result = value,
      validator: (v) => v.trim().length < 4 ? 'PIN minimal 4 digit' : null,
    );

    await tester.tap(find.text('Buka'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lanjut'));
    await tester.pumpAndSettle();

    expect(result, isNull);
    expect(find.text('PIN minimal 4 digit'), findsOneWidget);
    expect(find.text('Buat PIN'), findsOneWidget);
  });
}
