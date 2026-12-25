import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

import 'core/localization/app_strings.dart';
import 'core/network/care_gateway.dart';
import 'core/network/demo_gateway.dart';
import 'core/network/firebase_account_gateway.dart';
import 'core/network/firebase_care_gateway.dart';
import 'core/storage/firebase_check_in_store.dart';
import 'core/storage/local_check_in_store.dart';
import 'core/theme/app_theme.dart';
import 'feature/auth/controller/auth_controller.dart';
import 'feature/auth/model/account.dart';
import 'feature/auth/view/auth_view.dart';
import 'feature/chat/controller/chat_controller.dart';
import 'feature/check_in/controller/check_in_controller.dart';
import 'feature/check_in/view/check_in_view.dart';
import 'feature/doctors/controller/doctors_controller.dart';
import 'feature/doctors/view/doctor_workspace.dart';
import 'feature/health/controller/health_controller.dart';
import 'feature/home/controller/home_controller.dart';
import 'feature/home/view/home_view.dart';
import 'feature/profile/controller/profile_controller.dart';
import 'feature/profile/model/app_language.dart';

import 'firebase_options.dart';

Future<void> main() async => runApp(await initializeSahaApp());

Future<SahaApp> initializeSahaApp() async {
  WidgetsFlutterBinding.ensureInitialized();
  const emulated = kDebugMode && bool.fromEnvironment('FIREBASE_EMULATOR');
  final app = emulated
      ? await Firebase.initializeApp(
          name: 'demo-saha',
          options: FirebaseOptions(
            // Firebase Installations validates the key format on iOS even
            // when Auth and Firestore will connect to local emulators.
            apiKey: 'AIza00000000000000000000000000000000000',
            appId: defaultTargetPlatform == TargetPlatform.iOS
                ? '1:1234567890:ios:1234567890abcdef'
                : '1:1234567890:android:1234567890abcdef',
            messagingSenderId: '1234567890',
            projectId: 'demo-saha',
          ),
        )
      : await Firebase.initializeApp(
          options: DefaultFirebaseOptions.currentPlatform,
        );
  final auth = FirebaseAuth.instanceFor(app: app);
  final database = FirebaseFirestore.instanceFor(app: app);
  database.settings = const Settings(persistenceEnabled: false);
  if (emulated) {
    const configuredHost = String.fromEnvironment('FIREBASE_EMULATOR_HOST');
    final host = configuredHost.isNotEmpty
        ? configuredHost
        : defaultTargetPlatform == TargetPlatform.android
        ? '10.0.2.2'
        : '127.0.0.1';
    await auth.useAuthEmulator(host, 9099);
    database.useFirestoreEmulator(host, 8080);
  }
  return SahaApp(
    authGateway: FirebaseAccountGateway(auth, database),
    careGateway: FirebaseCareGateway(database),
    database: database,
  );
}

class SahaApp extends StatefulWidget {
  const SahaApp({
    super.key,
    this.now = DateTime.now,
    required this.authGateway,
    this.careGateway,
    this.database,
  });

  final AuthGateway authGateway;
  final CareGateway? careGateway;
  final FirebaseFirestore? database;

  final DateTime Function() now;

  @override
  State<SahaApp> createState() => _SahaAppState();
}

class _SahaAppState extends State<SahaApp> {
  late final ProfileController _profile;
  late final DemoGateway _demo;
  late final CheckInController _checkIn;
  late final Worker _prompt;
  final _navigator = GlobalKey<NavigatorState>();
  final _theme = AppTheme.light();

  @override
  void initState() {
    super.initState();
    _demo = DemoGateway(widget.now);
    CareGateway gateway(Account account) =>
        account.isDemo ? _demo : widget.careGateway ?? _demo;
    const storage = FlutterSecureStorage(
      iOptions: IOSOptions(
        accessibility: KeychainAccessibility.unlocked_this_device,
      ),
    );
    final auth = Get.put(AuthController(widget.authGateway));
    const localCheckIns = LocalCheckInStore(storage);
    final database = widget.database;
    _checkIn = Get.put(
      CheckInController(
        database == null
            ? localCheckIns
            : FirebaseCheckInStore(database, localCheckIns),
        auth,
        widget.now,
      ),
    );
    _prompt = ever(_checkIn.requested, (requested) {
      if (!requested) return;
      final binding = WidgetsBinding.instance;
      binding.addPostFrameCallback((_) => _showCheckIn());
      binding.ensureVisualUpdate();
    });
    Get.put(HomeController(auth));
    Get.put(HealthController(gateway, auth, widget.now));
    Get.put(DoctorsController(gateway, auth, widget.now));
    Get.put(ChatController(gateway, auth, widget.now));
    _profile = Get.put(ProfileController());
    Get.addTranslations(AppStrings().keys);
    Get.fallbackLocale = AppLanguage.english.locale;
    _profile.selectLanguage(AppLanguage.english);
    auth.restoreSession();
  }

  Future<void> _showCheckIn() async {
    final navigator = _navigator.currentState;
    if (!mounted ||
        navigator == null ||
        Get.find<AuthController>().account.value?.role != AccountRole.user) {
      return;
    }
    _checkIn.prepare();
    await navigator.push<void>(
      MaterialPageRoute(builder: (_) => const CheckInView()),
    );
    if (mounted) _checkIn.finishPrompt();
  }

  @override
  void dispose() {
    _prompt.dispose();
    Get.delete<CheckInController>();
    Get.delete<ProfileController>();
    Get.delete<ChatController>();
    Get.delete<DoctorsController>();
    Get.delete<HealthController>();
    Get.delete<HomeController>();
    Get.delete<AuthController>();
    _demo.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Obx(
    () => MaterialApp(
      debugShowCheckedModeBanner: false,
      navigatorKey: _navigator,
      onGenerateTitle: (_) => 'brand'.tr,
      theme: _theme,
      locale: _profile.language.value.locale,
      supportedLocales: AppStrings.locales,
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: const _SessionView(),
    ),
  );
}

class _SessionView extends StatelessWidget {
  const _SessionView();

  @override
  Widget build(BuildContext context) {
    final auth = Get.find<AuthController>();
    return Obx(() {
      if (auth.restoring.value) {
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }
      final account = auth.account.value;
      return switch (account) {
        null => const AuthView(),
        Account(role: AccountRole.doctor) => DoctorWorkspace(account),
        _ => HomeView(account),
      };
    });
  }
}
