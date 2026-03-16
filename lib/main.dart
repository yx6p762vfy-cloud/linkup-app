import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'services/platform/url_service.dart';
import 'screens/auth/login_screen.dart';
import 'screens/main_screen.dart';

@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp(
    options: kIsWeb ? const FirebaseOptions(
      apiKey: 'AIzaSyA8Hx-evQFtm4OZeeXORrshQigtGkdBhZ4',
      authDomain: 'linkup-93042.firebaseapp.com',
      projectId: 'linkup-93042',
      storageBucket: 'linkup-93042.firebasestorage.app',
      messagingSenderId: '787897893552',
      appId: '1:787897893552:web:c0c371e55516c332fdb175',
    ) : null,
  );
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp(
    options: kIsWeb ? const FirebaseOptions(
      apiKey: 'AIzaSyA8Hx-evQFtm4OZeeXORrshQigtGkdBhZ4',
      authDomain: 'linkup-93042.firebaseapp.com',
      projectId: 'linkup-93042',
      storageBucket: 'linkup-93042.firebasestorage.app',
      messagingSenderId: '787897893552',
      appId: '1:787897893552:web:c0c371e55516c332fdb175',
    ) : null,
  );
  FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);

  await Supabase.initialize(
    url: 'https://oxuetccdzeumkfnqovrg.supabase.co',
    anonKey: 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6Im94dWV0Y2NkemV1bWtmbnFvdnJnIiwicm9sZSI6ImFub24iLCJpYXQiOjE3NzI3MDIxNDMsImV4cCI6MjA4ODI3ODE0M30.lJW4LynLxXzZ--XhANwJCulEt856njJqeT9BmzoQlrQ',
  );

  runApp(const LinkUpApp());
}

class LinkUpApp extends StatelessWidget {
  const LinkUpApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'LinkUp',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF007AFF)),
        useMaterial3: true,
      ),
      home: const AuthWrapper(),
    );
  }
}

class AuthWrapper extends StatefulWidget {
  const AuthWrapper({super.key});

  @override
  State<AuthWrapper> createState() => _AuthWrapperState();
}

class _AuthWrapperState extends State<AuthWrapper> {
  final _supabase = Supabase.instance.client;

  @override
  void initState() {
    super.initState();
    if (kIsWeb) _handleStripeReturn();
    _initNotifications();
  }

  Future<void> _initNotifications() async {
    final messaging = FirebaseMessaging.instance;

    await messaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );

    final token = await messaging.getToken();
    if (token != null) await _saveToken(token);
    messaging.onTokenRefresh.listen(_saveToken);

    FirebaseMessaging.onMessage.listen((message) {
      if (message.notification != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('?? ${message.notification!.title ?? ''} — ${message.notification!.body ?? ''}'),
          backgroundColor: const Color.fromARGB(230, 30, 30, 40),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          margin: const EdgeInsets.all(16),
          duration: const Duration(seconds: 4),
        ));
      }
    });
  }

  Future<void> _saveToken(String token) async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) return;
    try {
      await _supabase.from('profiles').update({'fcm_token': token}).eq('id', userId);
    } catch (_) {}
  }

  Future<void> _handleStripeReturn() async {
    final url = getCurrentUrl();
    if (!url.contains('payment=success')) return;

    replaceUrl('/');

    final uri = Uri.parse(url);
    final sparks = int.tryParse(uri.queryParameters['sparks'] ?? '0') ?? 0;
    if (sparks <= 0) return;

    await Future.delayed(const Duration(milliseconds: 1000));
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text('? +$sparks Sparks ajoutés à ton compte !'),
      backgroundColor: const Color(0xFF30D158).withOpacity(0.95),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      margin: const EdgeInsets.all(16),
      duration: const Duration(seconds: 5),
    ));
  }

  @override
  Widget build(BuildContext context) {
    if (_supabase.auth.currentUser != null) {
      return const MainScreen();
    }
    return const LoginScreen();
  }
}

