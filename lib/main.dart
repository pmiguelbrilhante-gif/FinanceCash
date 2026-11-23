import 'package:flutter/material.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:firebase_core/firebase_core.dart';
import 'firebase_options.dart';
import 'services/storage.dart';
import 'screens/onboarding_screen.dart';
import 'screens/home_screen.dart';
import 'services/notificacao_service.dart';
import 'services/auto_tracker_service.dart';

final ValueNotifier<ThemeMode> themeNotifier = ValueNotifier(ThemeMode.dark);

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('pt_BR', null);

  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  } catch (e) {
    debugPrint('Erro ao inicializar Firebase: $e');
  }

  try {
    await NotificacaoService.inicializar();
  } catch (e) {
    debugPrint('Erro ao inicializar NotificacaoService: $e');
  }

  AutoTrackerService.iniciar().catchError((e) {
    debugPrint('Erro ao iniciar AutoTrackerService: $e');
  });

  runApp(const FinanceCashApp());
}

class FinanceCashApp extends StatelessWidget {
  const FinanceCashApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: themeNotifier,
      builder: (_, currentMode, __) {
        return MaterialApp(
          title: 'FinanceCash',
          debugShowCheckedModeBanner: false,
          themeMode: currentMode,
          theme: ThemeData(
            useMaterial3: true,
            brightness: Brightness.light,
            colorScheme: ColorScheme.fromSeed(
                seedColor: const Color(0xFF1d4ed8), brightness: Brightness.light),
            scaffoldBackgroundColor: const Color(0xFFf8fafc),
          ),
          darkTheme: ThemeData(
            useMaterial3: true,
            brightness: Brightness.dark,
            scaffoldBackgroundColor: const Color(0xFF000000),
            colorScheme: const ColorScheme.dark(
              primary: Colors.white,
              onPrimary: Colors.black,
              secondary: Color(0xFFA1A1AA),
              surface: Color(0xFF121212),
              onSurface: Colors.white,
              surfaceContainer: Color(0xFF121212),
              surfaceContainerHighest: Color(0xFF1C1C1E),
              outline: Color(0xFF27272A),
            ),
            appBarTheme: const AppBarTheme(
              backgroundColor: Color(0xFF000000),
              foregroundColor: Colors.white,
              elevation: 0,
              scrolledUnderElevation: 0,
            ),
            cardTheme: CardThemeData(
              color: const Color(0xFF121212),
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: const BorderSide(color: Color(0xFF242426), width: 1),
              ),
            ),
            navigationBarTheme: NavigationBarThemeData(
              backgroundColor: const Color(0xFF0A0A0A),
              indicatorColor: const Color(0xFF27272A),
              iconTheme: WidgetStateProperty.resolveWith((states) {
                if (states.contains(WidgetState.selected)) {
                  return const IconThemeData(color: Colors.white);
                }
                return const IconThemeData(color: Color(0xFF8E8E93));
              }),
              labelTextStyle: WidgetStateProperty.resolveWith((states) {
                if (states.contains(WidgetState.selected)) {
                  return const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  );
                }
                return const TextStyle(
                  color: Color(0xFF8E8E93),
                  fontSize: 12,
                );
              }),
            ),
          ),
          home: const _Splash(),
        );
      },
    );
  }
}

class _Splash extends StatefulWidget {
  const _Splash();
  @override
  State<_Splash> createState() => _SplashState();
}

class _SplashState extends State<_Splash> {
  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    try {
      final first = await Storage.isFirstLaunch();
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
            builder: (_) => first ? const OnboardingScreen() : const HomeScreen()),
      );
    } catch (_) {
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => const HomeScreen()),
      );
    }
  }

  @override
  Widget build(BuildContext context) => const Scaffold(
        body: Center(child: Text('💰', style: TextStyle(fontSize: 60))),
      );
}