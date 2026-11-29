import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:qualitrack_mobile/compliance/domain/entities/alert_severity.dart';
import 'package:qualitrack_mobile/compliance/domain/entities/alert_status.dart';
import 'package:qualitrack_mobile/compliance/domain/entities/deviation_alert.dart';
import 'package:qualitrack_mobile/compliance/presentation/bloc/alert_detail_bloc.dart';
import 'package:qualitrack_mobile/compliance/presentation/bloc/alerts_bloc.dart';
import 'package:qualitrack_mobile/compliance/presentation/bloc/notifications_bloc.dart';
import 'package:qualitrack_mobile/compliance/presentation/bloc/unread_notifications_controller.dart';
import 'package:qualitrack_mobile/compliance/presentation/screens/alert_detail_screen.dart';
import 'package:qualitrack_mobile/compliance/presentation/screens/alerts_screen.dart';
import 'package:qualitrack_mobile/compliance/presentation/screens/notifications_screen.dart';
import 'package:qualitrack_mobile/compliance/presentation/widgets/alert_widgets.dart';
import 'package:qualitrack_mobile/compliance/domain/entities/app_notification.dart';
import 'package:qualitrack_mobile/compliance/domain/entities/notification_type.dart';
import 'package:qualitrack_mobile/equipment/presentation/widgets/equipment_labels.dart';
import 'package:qualitrack_mobile/inventory/presentation/widgets/inventory_labels.dart';
import 'package:qualitrack_mobile/common/presentation/labels.dart';
import 'package:qualitrack_mobile/common/presentation/widgets/range_bar.dart';
import 'package:qualitrack_mobile/common/presentation/widgets/status_badge.dart';
import 'package:qualitrack_mobile/iam/presentation/bloc/change_password_bloc.dart';
import 'package:qualitrack_mobile/iam/presentation/bloc/password_recovery_bloc.dart';
import 'package:qualitrack_mobile/iam/presentation/bloc/sign_in_bloc.dart';
import 'package:qualitrack_mobile/iam/presentation/screens/change_password_screen.dart';
import 'package:qualitrack_mobile/iam/presentation/screens/password_recovery_screen.dart';
import 'package:qualitrack_mobile/iam/presentation/screens/sign_in_screen.dart';
import 'package:qualitrack_mobile/common/domain/failure.dart';
import 'package:qualitrack_mobile/common/presentation/i18n/app_localizations.dart';
import 'package:qualitrack_mobile/common/presentation/remote_state.dart';
import 'package:qualitrack_mobile/common/presentation/theme/app_colors.dart';
import 'package:qualitrack_mobile/common/presentation/formatting/formatters.dart';
import 'package:qualitrack_mobile/common/presentation/formatting/relative_time.dart';
import 'package:qualitrack_mobile/common/presentation/view_status.dart';
import 'package:qualitrack_mobile/common/presentation/widgets/state_views.dart';
import 'package:qualitrack_mobile/tracking/domain/entities/metric_threshold.dart';
import 'package:qualitrack_mobile/tracking/domain/entities/monitored_metric.dart';
import 'package:qualitrack_mobile/tracking/presentation/screens/telemetry_dashboard_screen.dart';

import '../helpers/fixtures.dart';
import '../helpers/mocks.dart';
import '../helpers/pump_app.dart';

class MockSignInBloc extends MockBloc<SignInEvent, SignInState> implements SignInBloc {}

class MockPasswordRecoveryBloc extends MockBloc<PasswordRecoveryEvent, PasswordRecoveryState>
    implements PasswordRecoveryBloc {}

class MockChangePasswordBloc extends MockBloc<PasswordChangeSubmitted, ChangePasswordState>
    implements ChangePasswordBloc {}

class MockAlertsBloc extends MockBloc<AlertsEvent, AlertsState> implements AlertsBloc {}

class MockAlertDetailBloc extends MockBloc<AlertDetailEvent, AlertDetailState> implements AlertDetailBloc {}

class MockNotificationsBloc extends MockBloc<NotificationsEvent, NotificationsState> implements NotificationsBloc {}

void main() {
  setUpAll(() {
    registerFallbackValue(const SignInSubmitted(username: '', password: ''));
    registerFallbackValue(const PasswordChangeSubmitted(currentPassword: '', newPassword: ''));
    registerFallbackValue(const PasswordRecoveryRequested(account: ''));
    registerFallbackValue(const AlertsRequested());
    registerFallbackValue(const AlertDetailRequested());
  });

  group('Sign In', () {
    late MockSignInBloc bloc;

    setUp(() {
      bloc = MockSignInBloc();
      when(() => bloc.state).thenReturn(const SignInState());
    });

    Future<void> pump(WidgetTester tester, {Locale locale = const Locale('en')}) => tester.pumpLocalized(
      BlocProvider<SignInBloc>.value(value: bloc, child: const SignInScreen()),
      locale: locale,
    );

    testWidgets('validates required fields and has no sign-up entry', (tester) async {
      await pump(tester);
      await tester.tap(find.byKey(const Key('signIn.submit')));
      await tester.pump();

      expect(find.text('Username is required'), findsOneWidget);
      expect(find.text('Password is required'), findsOneWidget);
      expect(find.textContaining("Don't have an account"), findsNothing);
      verifyNever(() => bloc.add(any()));
    });

    testWidgets('submits credentials and toggles password visibility', (tester) async {
      await pump(tester);
      await tester.enterText(find.byKey(const Key('signIn.username')), 'qa@lab.test');
      await tester.enterText(find.byKey(const Key('signIn.password')), 'secret');

      await tester.tap(find.byTooltip('Show password'));
      await tester.pump();
      expect(find.byTooltip('Hide password'), findsOneWidget);

      await tester.tap(find.byKey(const Key('signIn.submit')));
      await tester.pump();
      verify(() => bloc.add(const SignInSubmitted(username: 'qa@lab.test', password: 'secret'))).called(1);
    });

    testWidgets('shows backend errors and is localized in Spanish', (tester) async {
      whenListen(
        bloc,
        Stream.fromIterable(const [
          SignInState(status: SignInStatus.submitting),
          SignInState(status: SignInStatus.failure, failure: NetworkFailure()),
        ]),
        initialState: const SignInState(),
      );
      await pump(tester, locale: const Locale('es'));
      await tester.pump();
      expect(find.text('Iniciar sesión'), findsWidgets);
      expect(find.text('Usuario'), findsOneWidget);
    });

    testWidgets('offers to recover the password and opens the recovery screen', (tester) async {
      final recovery = MockPasswordRecoveryBloc();
      when(() => recovery.state).thenReturn(const PasswordRecoveryState());
      final router = GoRouter(
        initialLocation: '/sign-in',
        routes: [
          GoRoute(
            path: '/sign-in',
            builder: (context, state) => BlocProvider<SignInBloc>.value(value: bloc, child: const SignInScreen()),
          ),
          GoRoute(
            path: '/password-recovery',
            builder: (context, state) =>
                BlocProvider<PasswordRecoveryBloc>.value(value: recovery, child: const PasswordRecoveryScreen()),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpLocalizedRouter(router, size: const Size(360, 800));

      await tester.tap(find.text('Forgot your password?'));
      await tester.pumpAndSettle();
      expect(find.byType(PasswordRecoveryScreen), findsOneWidget);
    });
  });

  group('Password recovery', () {
    late MockPasswordRecoveryBloc bloc;

    setUp(() => bloc = MockPasswordRecoveryBloc());

    Future<void> pump(WidgetTester tester, {Locale locale = const Locale('en')}) => tester.pumpLocalized(
      BlocProvider<PasswordRecoveryBloc>.value(value: bloc, child: const PasswordRecoveryScreen()),
      locale: locale,
    );

    testWidgets('asks for the account and sends it', (tester) async {
      when(() => bloc.state).thenReturn(const PasswordRecoveryState());
      await pump(tester);

      await tester.enterText(find.byKey(const Key('recovery.account')), 'ana@lab.test');
      await tester.tap(find.byKey(const Key('recovery.send')));
      await tester.pump();
      verify(() => bloc.add(const PasswordRecoveryRequested(account: 'ana@lab.test'))).called(1);
    });

    testWidgets('says neutrally where the code went and asks for its 6 digits', (tester) async {
      when(() => bloc.state).thenReturn(
        const PasswordRecoveryState(step: PasswordRecoveryStep.reset, account: 'ana@lab.test', codeValidityMinutes: 15),
      );
      await pump(tester, locale: const Locale('es'));

      expect(
        find.text('Si la cuenta ana@lab.test tiene correo, te enviamos un código de 6 dígitos. Vence en 15 minutos.'),
        findsOneWidget,
      );
      final code = tester.widget<TextField>(
        find.descendant(of: find.byKey(const Key('recovery.code')), matching: find.byType(TextField)),
      );
      expect(code.maxLength, 6);
      expect(code.keyboardType, TextInputType.number);
    });

    testWidgets('a wrong or expired code shows a translated error on the same step', (tester) async {
      when(() => bloc.state).thenReturn(
        const PasswordRecoveryState(
          step: PasswordRecoveryStep.reset,
          account: 'ana',
          codeValidityMinutes: 15,
          failure: BadRequestFailure(message: 'The verification code is not valid or has expired'),
        ),
      );
      await pump(tester, locale: const Locale('es'));

      expect(find.text('El código no es válido o venció. Revísalo o pide uno nuevo.'), findsOneWidget);
      expect(find.byKey(const Key('recovery.code')), findsOneWidget);
    });

    testWidgets('once the password is changed it goes back to sign in and says so', (tester) async {
      whenListen(
        bloc,
        Stream.fromIterable(const [
          PasswordRecoveryState(step: PasswordRecoveryStep.done, account: 'ana', codeValidityMinutes: 15),
        ]),
        initialState: const PasswordRecoveryState(step: PasswordRecoveryStep.reset, account: 'ana', codeValidityMinutes: 15),
      );
      final router = GoRouter(
        initialLocation: '/password-recovery',
        routes: [
          GoRoute(path: '/sign-in', builder: (context, state) => const Scaffold(body: Text('sign in'))),
          GoRoute(
            path: '/password-recovery',
            builder: (context, state) =>
                BlocProvider<PasswordRecoveryBloc>.value(value: bloc, child: const PasswordRecoveryScreen()),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpLocalizedRouter(router);
      await tester.pumpAndSettle();

      expect(find.text('sign in'), findsOneWidget);
      expect(find.text('Your password was changed. Sign in with the new one.'), findsOneWidget);
    });

    testWidgets('sends the code and the new password only when both are valid', (tester) async {
      when(() => bloc.state).thenReturn(
        const PasswordRecoveryState(step: PasswordRecoveryStep.reset, account: 'ana', codeValidityMinutes: 15),
      );
      await pump(tester);

      await tester.enterText(find.byKey(const Key('recovery.code')), '123');
      await tester.enterText(find.byKey(const Key('recovery.newPassword')), 'short');
      await tester.tap(find.byKey(const Key('recovery.reset')));
      await tester.pump();
      expect(find.text('Enter the 6 digits of the code'), findsOneWidget);
      verifyNever(() => bloc.add(any()));

      await tester.enterText(find.byKey(const Key('recovery.code')), '123456');
      await tester.enterText(find.byKey(const Key('recovery.newPassword')), 'nueva1234');
      await tester.tap(find.byKey(const Key('recovery.reset')));
      await tester.pump();
      verify(() => bloc.add(const PasswordResetSubmitted(code: '123456', newPassword: 'nueva1234'))).called(1);
    });
  });

  group('Forced password change', () {
    late MockChangePasswordBloc bloc;

    setUp(() {
      bloc = MockChangePasswordBloc();
      when(() => bloc.state).thenReturn(const ChangePasswordState());
    });

    Future<void> pump(WidgetTester tester) => tester.pumpLocalized(
      BlocProvider<ChangePasswordBloc>.value(
        value: bloc,
        child: ChangePasswordScreen(forced: true, onChanged: () async {}, onSignOut: () async {}),
      ),
      size: const Size(390, 844),
    );

    testWidgets('explains the rule and checks the confirmation', (tester) async {
      await pump(tester);
      expect(find.text('Choose your password'), findsOneWidget);

      await tester.enterText(find.byKey(const Key('changePassword.current')), 'temp1234');
      await tester.enterText(find.byKey(const Key('changePassword.new')), 'short');
      await tester.enterText(find.byKey(const Key('changePassword.confirm')), 'other');
      await tester.ensureVisible(find.byKey(const Key('changePassword.submit')));
      await tester.tap(find.byKey(const Key('changePassword.submit')));
      await tester.pump();

      expect(find.text('Between 8 and 72 characters, with letters and numbers.'), findsWidgets);
      expect(find.text('The passwords do not match.'), findsOneWidget);
      verifyNever(() => bloc.add(any()));
    });

    testWidgets('submits a valid change', (tester) async {
      await pump(tester);
      await tester.enterText(find.byKey(const Key('changePassword.current')), 'temp1234');
      await tester.enterText(find.byKey(const Key('changePassword.new')), 'mine5678');
      await tester.enterText(find.byKey(const Key('changePassword.confirm')), 'mine5678');
      await tester.ensureVisible(find.byKey(const Key('changePassword.submit')));
      await tester.tap(find.byKey(const Key('changePassword.submit')));
      await tester.pump();

      verify(() => bloc.add(const PasswordChangeSubmitted(currentPassword: 'temp1234', newPassword: 'mine5678'))).called(1);
    });
  });

  group('Labels', () {
    testWidgets('IoT devices are named by their role and open ranges by their bound', (tester) async {
      late BuildContext context;
      await tester.pumpLocalized(
        Builder(
          builder: (c) {
            context = c;
            return const SizedBox();
          },
        ),
      );

      expect(equipmentFixture().typeLabel(context.i18n), 'Container monitor');
      expect(equipmentFixture(deviceType: null).typeLabel(context.i18n), 'Chamber');
      expect(equipmentFixture(deviceType: null, type: 'HPLC System').typeLabel(context.i18n), 'HPLC System');
      expect(unitLabel(context.i18n, 'UNITS'), 'units');
      expect(unitLabel(context.i18n, 'units', quantity: 1), 'unit');
      expect(unitLabel(context.i18n, 'kg', quantity: 1), 'kg');
      expect(unitLabel(context.i18n, null), '');
      expect(equipmentTypeLabel(context.i18n, 'Spectrometer'), 'Spectrometer');
      expect(
        rangeText(
          context,
          const MetricThreshold(
            metric: MonitoredMetric.luminosity,
            unit: 'lux',
            normalMax: 300,
            criticalMin: 2,
            criticalMax: 500,
          ),
        ),
        'normal ≤ 300 lux · critical 2–500 lux',
      );
      expect(
        rangeText(context, const MetricThreshold(metric: MonitoredMetric.temperature, unit: '°C', normalMin: 2)),
        'normal ≥ 2 °C',
      );
    });

    test('Formatters.range writes a closed or an open range', () {
      expect(Formatters.range(2, 8, '°C', 'en'), '2–8 °C');
      expect(Formatters.range(null, 800, 'ppm', 'en'), '≤ 800 ppm');
      expect(Formatters.range(2, null, '°C', 'en'), '≥ 2 °C');
    });
  });

  testWidgets('backend codes read in the language of the app, never raw', (tester) async {
    late BuildContext context;
    await tester.pumpLocalized(
      Builder(
        builder: (c) {
          context = c;
          return const SizedBox();
        },
      ),
      locale: const Locale('es'),
    );
    final i18n = context.i18n;
    expect(codeLabel(i18n, 'ACTIVE'), 'Activo');
    expect(codeLabel(i18n, 'MONTHLY'), 'Mensual');
    expect(codeLabel(i18n, 'PENDING_PAYMENT'), 'Pago pendiente');
    expect(codeLabel(i18n, 'PREVENTIVE'), 'Preventivo');
    // An unknown code is humanized, not shown as it arrives.
    expect(codeLabel(i18n, 'SOME_NEW_CODE'), 'Some new code');
    expect(regulationLabel('BPM_DIGEMID'), 'BPM DIGEMID');
    // Below the minimum is a warning (amber), as on the Home.
    expect(materialFixture().stockTone, BadgeTone.warning);
  });

  testWidgets('the telemetry help explains the states, the chart and the connection', (tester) async {
    await tester.pumpLocalized(
      Scaffold(
        body: Builder(
          builder: (context) => TextButton(onPressed: () => showTelemetryHelp(context), child: const Text('help')),
        ),
      ),
      locale: const Locale('es'),
      // A tall phone shows the whole sheet; a short one scrolls it.
      size: const Size(412, 915),
    );
    await tester.tap(find.text('help'));
    await tester.pumpAndSettle();

    expect(find.text('Cómo leer la telemetría'), findsOneWidget);
    for (final state in ['Normal', 'Advertencia', 'Crítico', 'Requiere revisión']) {
      expect(find.text(state), findsOneWidget, reason: state);
    }
    expect(find.textContaining('franja verde'), findsOneWidget);
  });

  group('State views', () {
    testWidgets('empty state shows the default message', (tester) async {
      await tester.pumpLocalized(const Scaffold(body: EmptyView()));
      expect(find.text('No information available'), findsOneWidget);
    });

    testWidgets('error state shows a readable message and retries', (tester) async {
      var retried = false;
      await tester.pumpLocalized(
        Scaffold(body: ErrorView(failure: const TimeoutFailure(), onRetry: () => retried = true)),
      );
      expect(find.textContaining('DioException'), findsNothing);
      expect(find.textContaining('took too long'), findsOneWidget);
      await tester.tap(find.text('Retry'));
      expect(retried, isTrue);
    });

    testWidgets('the error title names the cause', (tester) async {
      await tester.pumpLocalized(const Scaffold(body: ErrorView(failure: NetworkFailure())), locale: const Locale('es'));
      expect(find.text('Sin conexión'), findsOneWidget);
      expect(find.text('Algo salió mal'), findsNothing);

      await tester.pumpLocalized(const Scaffold(body: ErrorView(failure: ForbiddenFailure())));
      expect(find.text('Access restricted'), findsOneWidget);
      expect(find.byIcon(Icons.lock_outline_rounded), findsOneWidget);

      await tester.pumpLocalized(const Scaffold(body: ErrorView(failure: ParsingFailure())));
      expect(find.text('The information could not be loaded'), findsOneWidget);
    });

    testWidgets('recent times read as elapsed time, older ones as a date', (tester) async {
      late BuildContext context;
      await tester.pumpLocalized(
        Builder(
          builder: (c) {
            context = c;
            return const SizedBox();
          },
        ),
        locale: const Locale('es'),
      );
      final now = DateTime(2026, 11, 12, 10);
      expect(relativeTime(context, now.subtract(const Duration(seconds: 20)), now: now), 'Hace un momento');
      // A device clock ahead of the phone is still "just now".
      expect(relativeTime(context, now.add(const Duration(seconds: 30)), now: now), 'Hace un momento');
      expect(relativeTime(context, now.subtract(const Duration(minutes: 5)), now: now), 'Hace 5 min');
      expect(relativeTime(context, now.subtract(const Duration(hours: 3)), now: now), 'Hace 3 h');
      expect(relativeTime(context, now.subtract(const Duration(days: 2)), now: now), isNot(startsWith('Hace')));
      expect(relativeTime(context, null, now: now), '—');
    });

    testWidgets('elapsedPhrase counts minutes, hours and days', (tester) async {
      late AppLocalizations i18n;
      await tester.pumpLocalized(
        Builder(
          builder: (c) {
            i18n = AppLocalizations.of(c);
            return const SizedBox();
          },
        ),
      );
      final now = DateTime(2026, 11, 23, 12);
      expect(elapsedPhrase(i18n, DateTime(2026, 11, 23, 11, 30), now: now), '30 min');
      expect(elapsedPhrase(i18n, DateTime(2026, 11, 23, 2), now: now), '10 h');
      expect(elapsedPhrase(i18n, DateTime(2026, 11, 22), now: now), '1 day');
      expect(elapsedPhrase(i18n, DateTime(2026, 10, 5), now: now), '49 days');
      // Under a minute, or a device clock ahead of the phone, still reads as a minute.
      expect(elapsedPhrase(i18n, now.add(const Duration(seconds: 30)), now: now), '1 min');
    });
  });

  group('Alerts', () {
    late UnreadNotificationsController bell;
    // The temperature range of the profile of the alert fixtures' device.
    const range = MetricThreshold(
      metric: MonitoredMetric.temperature,
      unit: '°C',
      normalMin: 15,
      normalMax: 30,
      criticalMin: 10,
      criticalMax: 36,
    );

    setUp(() {
      final repo = MockComplianceRepository();
      when(() => repo.getUnreadCount()).thenAnswer((_) async => 2);
      bell = UnreadNotificationsController(complianceService: complianceFacade(repo));
    });

    tearDown(() => bell.dispose());

    testWidgets('renders the summary and the names without a bell or overflow at 360x640', (tester) async {
      await bell.refresh();
      final bloc = MockAlertsBloc();
      when(() => bloc.state).thenReturn(
        AlertsState(
          filter: AlertFilter.all,
          remote: RemoteState(
            status: ViewStatus.success,
            data: AlertsData(
              alerts: [alertFixture(id: 1), alertFixture(id: 2, status: AlertStatus.resolved, severity: AlertSeverity.low)],
              deviceNames: const {10: 'Stability Chamber with a very long descriptive name'},
              environmentNames: const {3: 'Cold storage'},
              // Only the first alert's device profile was read.
              thresholds: const {1: range},
            ),
          ),
        ),
      );

      await tester.pumpLocalized(BlocProvider<AlertsBloc>.value(value: bloc, child: const AlertsScreen()));

      expect(find.byType(RangeBar), findsOneWidget);
      expect(find.text('Temperature'), findsWidgets);
      expect(find.textContaining('Cold storage'), findsWidgets);
      expect(find.textContaining('38.6'), findsWidgets);
      expect(find.bySemanticsLabel('Showing: All, 2 of 2'), findsOneWidget);
      expect(
        find.bySemanticsLabel(
          RegExp(
            r'^Critical, Temperature, 38\.6 °C, Limit 30 °C, normal 15–30 °C, '
            r'Stability Chamber with a very long descriptive name · Cold storage, Unresolved, ',
          ),
        ),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.notifications_outlined), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the FAB menu lists the filters with their counts and applies the chosen one', (tester) async {
      await bell.refresh();
      final bloc = MockAlertsBloc();
      when(() => bloc.state).thenReturn(
        AlertsState(
          filter: AlertFilter.open,
          remote: RemoteState(
            status: ViewStatus.success,
            data: AlertsData(
              alerts: [alertFixture(id: 1), alertFixture(id: 2, status: AlertStatus.resolved, severity: AlertSeverity.low)],
              deviceNames: const {},
              environmentNames: const {},
            ),
          ),
        ),
      );

      await tester.pumpLocalized(BlocProvider<AlertsBloc>.value(value: bloc, child: const AlertsScreen()));
      expect(find.text('SHOWING: OPEN'), findsOneWidget);
      expect(find.text('Resolved'), findsNothing);

      await tester.tap(find.text('Filter'));
      await tester.pumpAndSettle();
      expect(find.text('Resolved'), findsOneWidget);
      expect(find.bySemanticsLabel('Resolved, 1'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Resolved'));
      await tester.pumpAndSettle();
      verify(() => bloc.add(const AlertsFilterChanged(AlertFilter.resolved))).called(1);
      expect(find.text('Resolved'), findsNothing);
    });

    testWidgets('the summary shows the whole filter name beside the Filter button in Spanish at 375 dp', (tester) async {
      await bell.refresh();
      final bloc = MockAlertsBloc();
      when(() => bloc.state).thenReturn(
        AlertsState(
          filter: AlertFilter.critical,
          remote: RemoteState(
            status: ViewStatus.success,
            data: AlertsData(alerts: [alertFixture(id: 1)], deviceNames: const {}, environmentNames: const {}),
          ),
        ),
      );

      await tester.pumpLocalized(
        BlocProvider<AlertsBloc>.value(value: bloc, child: const AlertsScreen()),
        locale: const Locale('es'),
        size: const Size(375, 812),
      );

      final label = find.text('MOSTRANDO: CRÍTICAS ABIERTAS');
      expect(label, findsOneWidget);
      final paragraph = tester.renderObject<RenderParagraph>(find.descendant(of: label, matching: find.byType(RichText)));
      expect(paragraph.didExceedMaxLines, isFalse);
    });

    testWidgets('the variable buttons narrow the list and its counts to one variable', (tester) async {
      await bell.refresh();
      final bloc = MockAlertsBloc();
      final alerts = [
        alertFixture(id: 1),
        alertFixture(id: 2, parameterName: 'HUMIDITY', unit: '%RH', recordedValue: 71, thresholdValue: 70),
      ];
      AlertsState withVariable(MonitoredMetric? variable) => AlertsState(
        variable: variable,
        remote: RemoteState(
          status: ViewStatus.success,
          data: AlertsData(alerts: alerts, deviceNames: const {}, environmentNames: const {}),
        ),
      );
      final screen = BlocProvider<AlertsBloc>.value(value: bloc, child: const AlertsScreen());
      when(() => bloc.state).thenReturn(withVariable(null));

      await tester.pumpLocalized(screen);

      final buttons = find.byKey(const Key('alerts.variables'));
      for (final label in ['All', 'Air quality', 'Humidity', 'Temperature', 'Luminosity']) {
        expect(find.descendant(of: buttons, matching: find.text(label)), findsOneWidget, reason: label);
      }
      expect(find.bySemanticsLabel('Showing: Open, 2 of 2'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // The buttons scroll sideways on a small phone.
      final humidity = find.descendant(of: buttons, matching: find.text('Humidity'));
      await tester.ensureVisible(humidity);
      await tester.pumpAndSettle();
      await tester.tap(humidity);
      verify(() => bloc.add(const AlertsVariableChanged(MonitoredMetric.humidity))).called(1);
      // Luminosity alerts come from the containers and, since the platform 2.1.0, from the environment.
      final luminosity = find.descendant(of: buttons, matching: find.text('Luminosity'));
      await tester.ensureVisible(luminosity);
      await tester.pumpAndSettle();
      await tester.tap(luminosity);
      verify(() => bloc.add(const AlertsVariableChanged(MonitoredMetric.luminosity))).called(1);

      when(() => bloc.state).thenReturn(withVariable(MonitoredMetric.humidity));
      await tester.pumpWidget(const SizedBox());
      await tester.pumpLocalized(screen);

      expect(find.bySemanticsLabel('Showing: Open · Humidity, 1 of 1'), findsOneWidget);
      expect(find.byType(AlertCard), findsOneWidget);
      expect(find.text('71 %RH'), findsOneWidget);
    });

    testWidgets('the search matches the variable, the device and the area', (tester) async {
      await bell.refresh();
      final bloc = MockAlertsBloc();
      AlertsState withQuery(String query) => AlertsState(
        filter: AlertFilter.all,
        query: query,
        remote: RemoteState(
          status: ViewStatus.success,
          data: AlertsData(
            alerts: [alertFixture(id: 1)],
            deviceNames: const {10: 'Stability Chamber'},
            environmentNames: const {3: 'Cold storage'},
          ),
        ),
      );

      for (final query in ['temperat', 'chamber', 'COLD']) {
        when(() => bloc.state).thenReturn(withQuery(query));
        await tester.pumpWidget(const SizedBox());
        await tester.pumpLocalized(BlocProvider<AlertsBloc>.value(value: bloc, child: const AlertsScreen()));
        expect(find.bySemanticsLabel('Showing: All, 1 of 1'), findsOneWidget, reason: query);
      }

      when(() => bloc.state).thenReturn(withQuery('humidity'));
      await tester.pumpWidget(const SizedBox());
      await tester.pumpLocalized(BlocProvider<AlertsBloc>.value(value: bloc, child: const AlertsScreen()));
      expect(find.bySemanticsLabel('Showing: All, 0 of 1'), findsOneWidget);
      expect(find.text('No results match the current filters'), findsOneWidget);
    });

    testWidgets('an alert card shows its value against the limit', (tester) async {
      await tester.pumpLocalized(Scaffold(body: AlertCard(alert: alertFixture())));

      expect(find.text('Limit ${formatAlertValue(30, '°C', 'en')}'), findsOneWidget);
      // Screen readers hear the limit right after the value.
      expect(find.bySemanticsLabel(RegExp(r'38\.6 °C, Limit 30 °C, ')), findsOneWidget);
      // Without the profile of its device there are no zones to draw.
      expect(find.byType(RangeBar), findsNothing);
    });

    testWidgets("an alert card draws its value against the zones of its device's profile", (tester) async {
      await tester.pumpLocalized(Scaffold(body: AlertCard(alert: alertFixture(), threshold: range)));

      final bar = tester.widget<RangeBar>(find.byType(RangeBar));
      expect([for (final zone in bar.scale.zones) zone.kind], [
        RangeZoneKind.critical,
        RangeZoneKind.warning,
        RangeZoneKind.normal,
        RangeZoneKind.warning,
        RangeZoneKind.critical,
      ]);
      expect(bar.markTone, BadgeTone.critical);
      // The limit stays in text; screen readers also hear the normal range the bar shows.
      expect(find.text('Limit 30 °C'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp(r'38\.6 °C, Limit 30 °C, normal 15–30 °C, ')), findsOneWidget);
      expect(tester.takeException(), isNull);

      // A resolved alert marks its value in navy, as it writes it in the text color.
      await tester.pumpLocalized(
        Scaffold(body: AlertCard(alert: alertFixture(status: AlertStatus.resolved), threshold: range)),
      );
      expect(tester.widget<RangeBar>(find.byType(RangeBar)).markTone, isNull);
    });

    testWidgets('an alert card draws no bar for a profile without a normal range', (tester) async {
      const onlyCritical = MetricThreshold(metric: MonitoredMetric.temperature, unit: '°C', criticalMax: 36);
      await tester.pumpLocalized(Scaffold(body: AlertCard(alert: alertFixture(), threshold: onlyCritical)));

      expect(find.byType(RangeBar), findsNothing);
      expect(find.bySemanticsLabel(RegExp('normal')), findsNothing);
    });

    testWidgets('an alert without a limit leaves the limit out', (tester) async {
      await tester.pumpLocalized(Scaffold(body: AlertCard(alert: alertFixture(thresholdValue: null))));

      expect(find.textContaining('Limit'), findsNothing);
      expect(find.bySemanticsLabel(RegExp('Limit')), findsNothing);
    });

    testWidgets('an alert card says what its count counts', (tester) async {
      await tester.pumpLocalized(Scaffold(body: AlertCard(alert: alertFixture(deviationCount: 5))));

      expect(find.text('5 deviations'), findsOneWidget);
    });

    testWidgets('an alert card gives its location two lines', (tester) async {
      await tester.pumpLocalized(
        Scaffold(
          body: AlertCard(
            alert: alertFixture(),
            deviceName: 'Contenedor PT-B1',
            environmentName: 'Almacén de producto terminado',
          ),
        ),
      );

      expect(tester.widget<Text>(find.text('Contenedor PT-B1 · Almacén de producto terminado')).maxLines, 2);
    });

    testWidgets('an alert card fits in Spanish at text scale 1.3', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpLocalized(
        Scaffold(
          body: AlertCard(
            alert: alertFixture(deviationCount: 12),
            deviceName: 'Contenedor PT-B1',
            environmentName: 'Almacén de producto terminado',
            threshold: range,
          ),
        ),
        locale: const Locale('es'),
        size: const Size(375, 812),
      );

      expect(tester.takeException(), isNull);
    });
  });

  group('Alert detail', () {
    late MockAlertDetailBloc bloc;

    setUp(() {
      bloc = MockAlertDetailBloc();
      when(() => bloc.state).thenReturn(
        AlertDetailState(
          alert: RemoteState(status: ViewStatus.success, data: alertFixture(id: 1)),
          context: const AlertContext(deviceName: 'Stability Chamber', environmentName: 'Cold storage'),
        ),
      );
    });

    Future<void> pump(WidgetTester tester, {required bool canAttend}) => tester.pumpLocalized(
      BlocProvider<AlertDetailBloc>.value(value: bloc, child: AlertDetailScreen(canAttend: canAttend, currentUserId: 42)),
      size: const Size(390, 844),
    );

    testWidgets('operators and quality managers acknowledge after confirming', (tester) async {
      await pump(tester, canAttend: true);
      // The actions live in the bottom bar: no scrolling needed.
      await tester.tap(find.byKey(const Key('alert.acknowledge')));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Acknowledge'));
      await tester.pumpAndSettle();
      verify(() => bloc.add(const AlertAcknowledgeSubmitted())).called(1);
    });

    testWidgets('resolve asks for the notes in a sheet and requires them', (tester) async {
      await pump(tester, canAttend: true);
      await tester.tap(find.byKey(const Key('alert.resolve')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('alert.resolveSubmit')));
      await tester.pump();
      expect(find.text('Resolution notes are required'), findsOneWidget);
      verifyNever(() => bloc.add(any(that: isA<AlertResolveSubmitted>())));
    });

    testWidgets('resolve sends the notes after confirming', (tester) async {
      await pump(tester, canAttend: true);
      await tester.tap(find.byKey(const Key('alert.resolve')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('alert.resolutionNotes')), 'Door closed, temperature back in range');
      await tester.tap(find.byKey(const Key('alert.resolveSubmit')));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Mark as resolved').last);
      await tester.pumpAndSettle();
      verify(() => bloc.add(const AlertResolveSubmitted('Door closed, temperature back in range'))).called(1);
    });

    testWidgets('shows the latest deviation of an incident with several', (tester) async {
      when(() => bloc.state).thenReturn(
        AlertDetailState(
          alert: RemoteState(
            status: ViewStatus.success,
            data: alertFixture(
              id: 1,
              deviationCount: 3,
              lastDetectedAt: DateTime.utc(2026, 6, 14, 18),
              lastRecordedValue: 31.5,
            ),
          ),
          context: const AlertContext(deviceName: 'Stability Chamber', environmentName: 'Cold storage'),
        ),
      );
      await pump(tester, canAttend: false);
      final row = find.byKey(const Key('alert.lastDeviation'));
      await tester.scrollUntilVisible(row, 200, scrollable: find.byType(Scrollable).first);
      expect(find.descendant(of: row, matching: find.text('Last deviation')), findsOneWidget);
      expect(find.descendant(of: row, matching: find.textContaining('31.5')), findsOneWidget);
    });

    testWidgets('does not repeat the deviation of an alert with only one', (tester) async {
      await pump(tester, canAttend: false);
      expect(find.byKey(const Key('alert.lastDeviation')), findsNothing);
    });

    testWidgets('titles the alert and links the device as a row', (tester) async {
      await pump(tester, canAttend: false);
      expect(find.text('Alert #1'), findsOneWidget);
      expect(find.byKey(const Key('alert.deviceLink')), findsOneWidget);
      expect(find.descendant(of: find.byKey(const Key('alert.deviceLink')), matching: find.byIcon(Icons.chevron_right)), findsOneWidget);
    });

    testWidgets('auditors only read', (tester) async {
      await pump(tester, canAttend: false);
      expect(find.byKey(const Key('alert.acknowledge')), findsNothing);
      expect(find.byKey(const Key('alert.resolve')), findsNothing);
      await tester.scrollUntilVisible(
        find.textContaining('Auditors consult alerts'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.textContaining('Auditors consult alerts'), findsOneWidget);
    });

    AlertDetailState detailOf(DeviationAlert alert) => AlertDetailState(
      alert: RemoteState(status: ViewStatus.success, data: alert),
      context: const AlertContext(deviceName: 'Stability Chamber', environmentName: 'Cold storage'),
    );

    testWidgets('the alert detail header says how long the alert is open, not its latest deviation', (tester) async {
      when(() => bloc.state).thenReturn(
        detailOf(alertFixture(lastDetectedAt: DateTime.utc(2026, 6, 15, 9), deviationCount: 3, lastRecordedValue: 31.5)),
      );
      await pump(tester, canAttend: true);

      expect(find.textContaining('Open for '), findsOneWidget);
      // The latest deviation is told once, in the technical inspection.
      expect(find.textContaining('Last deviation: '), findsNothing);
    });

    testWidgets('a resolved alert does not say how long it is open', (tester) async {
      when(() => bloc.state).thenReturn(detailOf(alertFixture(status: AlertStatus.resolved)));
      await pump(tester, canAttend: true);

      expect(find.textContaining('Open for '), findsNothing);
    });

    testWidgets('uses the Web vocabulary for alerts in Spanish', (tester) async {
      await tester.pumpLocalized(Scaffold(body: AlertCard(alert: alertFixture())), locale: const Locale('es'));
      expect(find.text('Sin atender'), findsOneWidget);

      await tester.pumpLocalized(
        BlocProvider<AlertDetailBloc>.value(value: bloc, child: const AlertDetailScreen(canAttend: true, currentUserId: 42)),
        locale: const Locale('es'),
        size: const Size(390, 844),
      );
      expect(find.text('Registrar atención'), findsOneWidget);
    });

    testWidgets('the alert detail fits in Spanish at text scale 1.3', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpLocalized(
        BlocProvider<AlertDetailBloc>.value(value: bloc, child: const AlertDetailScreen(canAttend: true, currentUserId: 42)),
        locale: const Locale('es'),
        size: const Size(375, 812),
      );

      expect(tester.takeException(), isNull);
    });
  });

  group('Notifications', () {
    testWidgets('alert notices use the same icon as the alerts', (tester) async {
      final bloc = MockNotificationsBloc();
      when(() => bloc.state).thenReturn(
        NotificationsState(
          remote: RemoteState(
            status: ViewStatus.success,
            data: [
              AppNotification(
                id: 1,
                type: NotificationType.alertOpened,
                subjectType: 'ALERT',
                subjectId: 1,
                severity: AlertSeverity.critical,
                environmentName: 'Cold storage',
                parameterName: 'TEMPERATURE',
                recordedValue: 9,
                unit: '°C',
                occurredAt: DateTime(2026, 11, 10, 12),
              ),
            ],
          ),
        ),
      );

      await tester.pumpLocalized(BlocProvider<NotificationsBloc>.value(value: bloc, child: const NotificationsScreen()));

      expect(find.text('Notifications'), findsOneWidget);
      expect(find.byIcon(Icons.report_problem_outlined), findsOneWidget);
      expect(find.byIcon(Icons.warning_amber_rounded), findsNothing);
    });

    testWidgets('a recurrence is told with its level, value and the alert icon', (tester) async {
      final bloc = MockNotificationsBloc();
      when(() => bloc.state).thenReturn(
        NotificationsState(
          remote: RemoteState(
            status: ViewStatus.success,
            data: [
              AppNotification(
                id: 1,
                type: NotificationType.alertRecurred,
                subjectType: 'ALERT',
                subjectId: 8,
                severity: AlertSeverity.critical,
                environmentName: 'Raw materials',
                parameterName: 'AIR_QUALITY',
                recordedValue: 2821.8,
                unit: 'ppm',
                occurredAt: DateTime(2026, 11, 28, 4),
              ),
            ],
          ),
        ),
      );

      await tester.pumpLocalized(BlocProvider<NotificationsBloc>.value(value: bloc, child: const NotificationsScreen()));

      expect(find.textContaining('deviated again'), findsOneWidget);
      expect(find.textContaining('2,821.8 ppm'), findsOneWidget);
      expect(find.byIcon(Icons.report_problem_outlined), findsOneWidget);
    });

    testWidgets('unread notices are marked by the badge and bold text only', (tester) async {
      final bloc = MockNotificationsBloc();
      when(() => bloc.state).thenReturn(
        const NotificationsState(
          remote: RemoteState(
            status: ViewStatus.success,
            data: [
              AppNotification(
                id: 1,
                type: NotificationType.alertResolved,
                subjectType: 'ALERT',
                subjectId: 1,
                parameterName: 'TEMPERATURE',
                actorName: 'Ana',
              ),
            ],
          ),
        ),
      );

      await tester.pumpLocalized(BlocProvider<NotificationsBloc>.value(value: bloc, child: const NotificationsScreen()));

      expect(find.text('Unread'), findsOneWidget);
      expect(
        find.ancestor(
          of: find.byType(ListTile),
          matching: find.byWidgetPredicate((w) => w is Material && w.color == AppColors.primaryContainer.withValues(alpha: 0.35)),
        ),
        findsNothing,
      );
    });
  });
}
