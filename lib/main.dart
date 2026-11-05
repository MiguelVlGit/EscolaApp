import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:http/http.dart' as http;
import 'package:intl/date_symbol_data_local.dart';

import 'api/api_client.dart';
import 'screens/home_screen.dart';
import 'screens/login_screen.dart';
import 'services/auth_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('pt_BR');
  runApp(const MyApp());
}

class MyApp extends StatefulWidget {
  /// Lets tests replace the network.
  final http.Client? httpClient;

  const MyApp({super.key, this.httpClient});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  late final ApiClient _client = ApiClient(httpClient: widget.httpClient);
  late final AuthService _auth = AuthService(_client);

  @override
  void dispose() {
    _auth.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'EscolaApp',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF2A4A9E),
        ),
        useMaterial3: true,
        inputDecorationTheme: const InputDecorationTheme(
          filled: false,
        ),
      ),
      locale: const Locale('pt', 'BR'),
      supportedLocales: const [Locale('pt', 'BR')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: ListenableBuilder(
        listenable: _auth,
        builder: (context, _) {
          final user = _auth.user;
          if (user == null) {
            return LoginScreen(
              auth: _auth,
              sessionExpired: _auth.sessionExpired,
            );
          }
          return HomeScreen(
            key: ValueKey(user.id),
            user: user,
            client: _client,
            onLogout: _auth.logout,
          );
        },
      ),
    );
  }
}
