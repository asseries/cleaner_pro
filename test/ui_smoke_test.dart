import 'package:cleaner_pro/main.dart';
import 'package:cleaner_pro/src/services/store.dart';
import 'package:cleaner_pro/src/state/app_state.dart';
import 'package:cleaner_pro/src/state/game_state.dart';
import 'package:cleaner_pro/src/state/process_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Sahifalar chizilganda overflow yoki istisno bo'lmasligini tekshiradi.
/// Kichik o'lcham — MainFlutterWindow dagi `minSize` bilan bir xil.
void main() {
  for (final size in const [Size(1440, 900), Size(1080, 720)]) {
    testWidgets('barcha sahifalar ${size.width.round()}px da chiziladi', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final store = await Store.open();
      final monitor = ProcessMonitor(store);
      // `ps` haqiqiy jarayon — soxta taymer muhitida emas, haqiqiy vaqtda
      // o'qilishi kerak.
      await tester.runAsync(monitor.refresh);
      expect(monitor.procs, isNotEmpty);

      final game = GameMode(store);
      await tester.runAsync(game.refresh);
      expect(game.hits, isNotEmpty);

      await tester.pumpWidget(
        CleanerProApp(state: AppState(store), monitor: monitor, game: game),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull, reason: 'Smart Scan sahifasi');

      for (final title in const [
        'Loyihalar',
        'Developer Junk',
        'Tizim axlati',
        'Katta & Eski',
        'Maxfiylik',
        'Chiqindi qutisi',
        'Jarayonlar',
        'Game Mode',
      ]) {
        await tester.tap(find.text(title).first);
        await tester.pump(const Duration(milliseconds: 400));
        expect(tester.takeException(), isNull, reason: '$title sahifasi');
      }

      // Game Mode sahifasi ochiq — nishonlar ro'yxati chizilgan bo'lishi kerak.
      expect(find.text('RAM bo\'shatish'), findsOneWidget);
      expect(find.text('Gradle daemon'), findsOneWidget);
      expect(find.byType(ListView), findsWidgets);
      expect(tester.takeException(), isNull);

      // Jarayonlar sahifasiga qaytib, jadval ham chizilishini tekshiramiz.
      await tester.tap(find.text('Jarayonlar').first);
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Smart belgilash'), findsOneWidget);
      expect(find.textContaining('ta jarayon'), findsWidgets);
      expect(tester.takeException(), isNull);

      // Taymerlar yopilishi uchun sahifani olib tashlaymiz.
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 100));
      monitor.dispose();
      game.dispose();
    });
  }
}
