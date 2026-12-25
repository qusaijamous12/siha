import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:medicine_app/main.dart' as app;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Patient and doctor Firebase workflows', (tester) async {
    // Require the isolated emulator before launching the app under test.
    expect(const bool.fromEnvironment('FIREBASE_EMULATOR'), isTrue);
    final suffix = DateTime.now().millisecondsSinceEpoch;
    final email = 'patient-$suffix@saha.test';
    final name = 'Test Patient $suffix';
    final question = 'Question $suffix';
    final reply = 'Reply $suffix';
    const password = 'SahaPatientTest123!';
    const doctorName = 'Dr. Sam Haddad';

    Future<void> waitFor(Finder target, {bool absent = false}) async {
      for (
        var attempt = 0;
        attempt < 100 && target.evaluate().isEmpty != absent;
        attempt++
      ) {
        await tester.pump(const Duration(milliseconds: 250));
      }
      expect(target, absent ? findsNothing : findsOneWidget);
    }

    Future<void> tap(Finder target) async {
      if (target.evaluate().isEmpty &&
          find.byType(Scrollable).evaluate().isNotEmpty) {
        await tester.scrollUntilVisible(
          target,
          150,
          scrollable: find.byType(Scrollable).first,
        );
      }
      await waitFor(target);
      await tester.ensureVisible(target);
      await waitFor(target.hitTestable());
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    Finder tab(String label) =>
        find.widgetWithText(NavigationDestination, label);
    Finder button(String label) => find.widgetWithText(FilledButton, label);
    Finder field(String label) => find.byWidgetPredicate(
      (widget) => widget is TextField && widget.decoration?.labelText == label,
    );

    Future<void> enter(Finder target, String text) async {
      await waitFor(target);
      await tester.ensureVisible(target);
      await tester.enterText(target, text);
      await tester.pump();
    }

    Future<void> send(String text) async {
      await enter(find.byType(TextField), text);
      await tap(find.byTooltip('Send message'));
      await waitFor(find.text(text));
    }

    Future<void> signIn(String address, String secret) async {
      await waitFor(field('Email address'));
      await enter(field('Email address'), address);
      await enter(field('Password'), secret);
      await tap(button('Sign in'));
    }

    final shell = await app.initializeSahaApp();
    await FirebaseAuth.instanceFor(app: Firebase.app('demo-saha')).signOut();
    await tester.pumpWidget(shell);
    await waitFor(find.text('Create account'));
    await tap(find.text('Create account'));
    await enter(field('Full name'), name);
    await enter(field('Email address'), email);
    await enter(field('Password'), password);
    await tap(button('Create account'));
    await waitFor(find.text('Log your readings'));
    await tap(find.text('Diabetes'));
    await enter(field('Glucose reading'), '110');
    await tap(find.text('Save and compare'));
    await waitFor(find.text('Continue to the app'));
    await tap(find.text('Continue to the app'));
    await waitFor(tab('Doctors'));

    await tap(find.text('Add medicine'));
    await enter(field('Medicine name'), 'Test medicine');
    await enter(field('Dose or instructions'), 'Test dose');
    await tap(button('Save'));
    await waitFor(find.text('Test medicine'));
    await tap(tab('Doctors'));
    await waitFor(find.text(doctorName));
    await tap(find.text(doctorName));
    await tap(find.text('Book appointment'));
    final time = find
        .byWidgetPredicate(
          (widget) =>
              widget is ChoiceChip &&
              widget.label is Text &&
              RegExp(r'\d:\d{2}').hasMatch((widget.label as Text).data ?? ''),
        )
        .first;
    await waitFor(time);
    await tap(time);
    await tap(button('Confirm appointment'));
    await waitFor(find.text('Appointment booked'));
    await tap(find.text('Message'));
    await send(question);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tap(tab('Profile'));
    await tap(find.text('Sign out'));

    await signIn('doctor@saha.test', 'SahaDoctorTest123!');
    await waitFor(find.text('Doctor workspace'));
    await tap(find.text('Appointments'));
    await waitFor(find.text(name));
    await tap(find.byTooltip('Cancel appointment'));
    await tap(button('Cancel appointment'));
    await waitFor(
      find.byTooltip('Cancel appointment').hitTestable(),
      absent: true,
    );
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tap(find.text('Messages'));
    await waitFor(find.text(name));
    await tap(find.text(name));
    await waitFor(find.text(question));
    await send(reply);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tap(find.text('Sign out'));

    await signIn(email, password);
    await waitFor(find.text('Log your readings'));
    await tap(find.text('Skip for now'));
    await waitFor(tab('Messages'));
    await tap(tab('Messages'));
    await waitFor(find.text(reply));
    await tap(tab('My health'));
    await waitFor(find.text('Test medicine'));
    await tap(tab('Profile'));
    await tap(find.text('Sign out'));
    await waitFor(button('Sign in'));
  });
}
