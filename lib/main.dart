import 'package:flutter/material.dart';

import 'src/services/store.dart';
import 'src/state/app_state.dart';
import 'src/state/game_state.dart';
import 'src/state/process_state.dart';
import 'src/ui/shell.dart';
import 'src/ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = await Store.open();
  runApp(
    CleanerProApp(
      state: AppState(store),
      monitor: ProcessMonitor(store),
      game: GameMode(store),
    ),
  );
}

class CleanerProApp extends StatelessWidget {
  const CleanerProApp({
    super.key,
    required this.state,
    required this.monitor,
    required this.game,
  });

  final AppState state;
  final ProcessMonitor monitor;
  final GameMode game;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Cleaner Pro',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      home: Shell(state: state, monitor: monitor, game: game),
    );
  }
}
