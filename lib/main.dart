import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:path/path.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'features/activities/providers/activity_provider.dart';
import 'features/home/screens/home_screen.dart';
import 'features/finances/screens/modern_finance_screen.dart';
import 'features/finances/screens/transaction_details_screen.dart';
import 'shared/services/logger_service.dart';
import 'features/budgets/providers/trip_provider.dart';
import 'features/budgets/providers/expense_provider.dart';
import 'features/budgets/pages/budgets_list_page.dart';
import 'features/budgets/pages/trip_details_page.dart';
import 'features/budgets/providers/itinerary_provider.dart';
import 'features/budgets/providers/document_provider.dart';
import 'widgets/modern_background.dart';
import 'core/initialization/app_initializer.dart';
import 'core/theme/app_theme.dart';
import 'features/finances/models/financial_transaction.dart';
import 'features/finances/providers/transaction_provider.dart';
import 'features/auth/pages/auth_gate.dart';
import 'features/auth/providers/auth_provider.dart';
import 'features/profile/providers/user_provider.dart';
import 'features/daily_explorer/providers/daily_explorer_provider.dart';
import 'features/documents/providers/document_provider.dart' as library_docs;
import 'features/settings/providers/theme_provider.dart';
import 'features/daily_explorer/screens/daily_dashboard_screen.dart';
import 'features/documents/screens/documents_screen.dart';
import 'features/home/screens/analytics_screen.dart';
import 'features/settings/screens/settings_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LoggerService.initialize();

  // Load environment variables. A missing or empty .env must not crash the
  // app on start-up; every value read from it already has a fallback.
  try {
    await dotenv.load(fileName: '.env', isOptional: true);
  } catch (e) {
    LoggerService.logger.w('Could not load .env, using defaults: $e');
    dotenv.testLoad(fileInput: '');
  }

  // sqflite has no Linux or Windows plugin. On desktop, use the FFI build of
  // SQLite instead, so `flutter run -d linux` / `-d windows` work.
  if (!kIsWeb && (Platform.isLinux || Platform.isWindows)) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  }

  // Initialize database using AppInitializer
  final database = await openDatabase(
    join(await getDatabasesPath(), 'my_activity.db'),
    version: AppInitializer.databaseVersion,
    onCreate: (db, version) async {
      await AppInitializer.createTables(db);
    },
    onUpgrade: (db, oldVersion, newVersion) async {
      await AppInitializer.handleDatabaseUpgrade(db, oldVersion, newVersion);
    },
  );

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => ActivityProvider(database)),
        ChangeNotifierProvider(create: (_) => TransactionProvider(database)),
        ChangeNotifierProvider(create: (_) => TripProvider()),
        ChangeNotifierProvider(create: (_) => ExpenseProvider()),
        ChangeNotifierProvider(create: (_) => DocumentProvider()),
        ChangeNotifierProvider(create: (_) => ItineraryProvider()),
        ChangeNotifierProvider(create: (_) => AuthProvider()),
        // The profile follows whoever is signed in.
        ChangeNotifierProxyProvider<AuthProvider, UserProvider>(
          create: (_) => UserProvider(),
          update: (_, auth, profile) => profile!..attach(auth),
        ),
        ChangeNotifierProvider(create: (_) => DailyExplorerProvider()),
        // Documents screen (separate from the per-trip documents above).
        ChangeNotifierProvider(create: (_) => library_docs.DocumentProvider()),
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
      ],
      child: const MyApp(),
    ),
  );
}

class AppGradientBackground extends StatelessWidget {
  final Widget child;
  const AppGradientBackground({required this.child, super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [
            Color(0xFF4F8CFF), // Blue
            Color(0xFFB721FF), // Purple
            Color(0xFFFF3A44), // Red
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: child,
    );
  }
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'My Activity',
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: context.watch<ThemeProvider>().mode,
      // Nobody signed in: login screen. Signed in: the home screen.
      home: const AuthGate(
        child: ModernBackground(
          child: HomeScreen(),
        ),
      ),
      routes: {
        '/budgets': (context) => ModernBackground(
          child: BudgetsListPage(),
        ),
        '/finances': (context) => ModernBackground(
          child: const ModernFinanceScreen(),
        ),
        '/daily-explorer': (context) => ModernBackground(
          child: const DailyDashboardScreen(),
        ),
        '/documents': (context) => ModernBackground(
          child: const DocumentsScreen(),
        ),
        '/analytics': (context) => ModernBackground(
          child: const AnalyticsScreen(),
        ),
        '/settings': (context) => ModernBackground(
          child: const SettingsScreen(),
        ),
      },
      onGenerateRoute: (settings) {
        if (settings.name == '/transaction-details') {
          final transaction = settings.arguments as FinancialTransaction;
          return MaterialPageRoute(
            builder: (context) => ModernBackground(
              child: TransactionDetailsScreen(
                transaction: transaction,
              ),
            ),
          );
        }
        if (settings.name == '/trip-details') {
          final tripId = settings.arguments as int;
          return MaterialPageRoute(
            builder: (context) => ModernBackground(
              child: TripDetailsPage(tripId: tripId),
            ),
          );
        }
        return null;
      },
    );
  }
}
