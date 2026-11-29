import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:qualitrack_mobile/batch/application/batch_facade_service.dart';
import 'package:qualitrack_mobile/batch/domain/entities/batch_status.dart';
import 'package:qualitrack_mobile/batch/domain/entities/batch_traceability.dart';
import 'package:qualitrack_mobile/batch/presentation/batch_detail/bloc/bloc.dart';
import 'package:qualitrack_mobile/batch/presentation/batch_list/bloc/bloc.dart';
import 'package:qualitrack_mobile/compliance/api/index.dart';
import 'package:qualitrack_mobile/compliance/domain/entities/app_notification.dart';
import 'package:qualitrack_mobile/compliance/domain/entities/notification_type.dart';
import 'package:qualitrack_mobile/compliance/presentation/bloc/alert_detail_bloc.dart';
import 'package:qualitrack_mobile/compliance/presentation/bloc/alerts_bloc.dart';
import 'package:qualitrack_mobile/compliance/presentation/bloc/notifications_bloc.dart';
import 'package:qualitrack_mobile/compliance/presentation/bloc/unread_notifications_controller.dart';
import 'package:qualitrack_mobile/equipment/api/index.dart';
import 'package:qualitrack_mobile/equipment/application/equipment_facade_service.dart';
import 'package:qualitrack_mobile/iam/application/iam_facade_service.dart';
import 'package:qualitrack_mobile/iam/application/session_controller.dart';
import 'package:qualitrack_mobile/iam/domain/entities/onboarding_state.dart';
import 'package:qualitrack_mobile/iam/domain/entities/onboarding_step.dart';
import 'package:qualitrack_mobile/iam/presentation/bloc/change_password_bloc.dart';
import 'package:qualitrack_mobile/iam/presentation/bloc/password_recovery_bloc.dart';
import 'package:qualitrack_mobile/iam/presentation/bloc/sign_in_bloc.dart';
import 'package:qualitrack_mobile/laboratory/api/index.dart';
import 'package:qualitrack_mobile/laboratory/application/laboratory_facade_service.dart';
import 'package:qualitrack_mobile/reporting/api/index.dart';
import 'package:qualitrack_mobile/common/domain/failure.dart';
import 'package:qualitrack_mobile/common/domain/value_objects.dart';
import 'package:qualitrack_mobile/common/presentation/remote_state.dart';
import 'package:qualitrack_mobile/common/presentation/view_status.dart';
import 'package:qualitrack_mobile/tracking/api/index.dart'
    show EnvironmentalProfile, MetricThreshold, MonitoredMetric, TelemetryApi;
import 'package:qualitrack_mobile/tracking/application/telemetry_facade_service.dart';
import 'package:qualitrack_mobile/tracking/domain/entities/connection_status.dart';
import 'package:qualitrack_mobile/tracking/domain/entities/device_connection.dart';
import 'package:qualitrack_mobile/tracking/domain/entities/telemetry_target.dart';
import 'package:qualitrack_mobile/tracking/presentation/bloc/telemetry_dashboard_bloc.dart';

import '../helpers/fixtures.dart';
import '../helpers/mocks.dart';

const lab = LaboratoryId(7);

void main() {
  setUpAll(() {
    registerFallbackValue(sessionFixture());
    registerFallbackValue(lab);
    registerFallbackValue(const TelemetryTarget(deviceId: 1, environmentId: 1, containerMonitor: false));
    registerFallbackValue(DateTime(2026));
    registerFallbackValue(batchFixture());
  });

  SessionController controllerOf(MockIamRepository iam) =>
      SessionController(iamService: IamFacadeService(repository: iam));

  group('SessionController', () {
    late MockIamRepository iam;
    late SessionController controller;

    setUp(() {
      iam = MockIamRepository();
      when(() => iam.clearSession()).thenAnswer((_) async {});
      when(() => iam.saveSession(any())).thenAnswer((_) async {});
      controller = controllerOf(iam);
    });

    test('no stored session → unauthenticated', () async {
      when(() => iam.loadSession()).thenAnswer((_) async => null);
      await controller.restore();
      expect(controller.status, SessionStatus.unauthenticated);
    });

    test('ready onboarding → authenticated', () async {
      when(() => iam.loadSession()).thenAnswer((_) async => sessionFixture());
      when(() => iam.getOnboarding()).thenAnswer(
        (_) async => const OnboardingState(nextStep: OnboardingStep.ready, laboratoryId: 7),
      );
      await controller.restore();
      expect(controller.status, SessionStatus.authenticated);
      expect(controller.requireLaboratoryId(), lab);
    });

    test('temporary password → password change, then authenticated once changed', () async {
      when(() => iam.loadSession()).thenAnswer((_) async => sessionFixture(passwordChangeRequired: true));
      when(() => iam.getOnboarding()).thenAnswer(
        (_) async => const OnboardingState(nextStep: OnboardingStep.passwordChange),
      );
      await controller.restore();
      expect(controller.status, SessionStatus.passwordChangeRequired);

      when(() => iam.getOnboarding()).thenAnswer((_) async => const OnboardingState(nextStep: OnboardingStep.ready));
      await controller.passwordChanged();

      expect(controller.status, SessionStatus.authenticated);
      expect(controller.session?.passwordChangeRequired, isFalse);
      verify(() => iam.saveSession(any())).called(1);
    });

    test('inactive subscription → setup required', () async {
      when(() => iam.loadSession()).thenAnswer((_) async => sessionFixture());
      when(() => iam.getOnboarding()).thenAnswer(
        (_) async => const OnboardingState(nextStep: OnboardingStep.subscription),
      );
      await controller.restore();
      expect(controller.status, SessionStatus.setupRequired);
      expect(controller.pendingStep, OnboardingStep.subscription);
    });

    test('offline without laboratory → setup required without fallback ids', () async {
      when(() => iam.loadSession()).thenAnswer((_) async => sessionFixture(laboratoryId: null));
      when(() => iam.getOnboarding()).thenThrow(const NetworkFailure());
      await controller.restore();
      expect(controller.status, SessionStatus.setupRequired);
      expect(controller.requireLaboratoryId, throwsA(isA<MissingLaboratoryFailure>()));
    });

    test('expire clears the session once and flags it', () async {
      when(() => iam.loadSession()).thenAnswer((_) async => sessionFixture());
      when(() => iam.getOnboarding()).thenAnswer((_) async => const OnboardingState(nextStep: OnboardingStep.ready));
      await controller.restore();
      await controller.expire();
      await controller.expire();
      expect(controller.status, SessionStatus.unauthenticated);
      expect(controller.sessionExpired, isTrue);
      verify(() => iam.clearSession()).called(1);
    });
  });

  group('SignInBloc', () {
    late MockIamRepository iam;
    late SessionController controller;

    setUp(() {
      iam = MockIamRepository();
      when(() => iam.saveSession(any())).thenAnswer((_) async {});
      when(() => iam.getOnboarding()).thenAnswer((_) async => const OnboardingState(nextStep: OnboardingStep.ready));
      controller = controllerOf(iam);
    });

    blocTest<SignInBloc, SignInState>(
      'emits submitting → success and authenticates the session',
      build: () {
        when(() => iam.signIn(username: 'qa@lab.test', password: 'secret')).thenAnswer((_) async => sessionFixture());
        return SignInBloc(iamService: IamFacadeService(repository: iam), session: controller);
      },
      act: (bloc) => bloc.add(const SignInSubmitted(username: 'qa@lab.test', password: 'secret')),
      expect: () => const [SignInState(status: SignInStatus.submitting), SignInState(status: SignInStatus.success)],
      verify: (_) => expect(controller.status, SessionStatus.authenticated),
    );

    blocTest<SignInBloc, SignInState>(
      'wrong credentials and deactivated accounts are shown as invalid credentials',
      build: () {
        when(() => iam.signIn(username: 'qa@lab.test', password: 'bad')).thenThrow(const ConflictFailure());
        return SignInBloc(iamService: IamFacadeService(repository: iam), session: controller);
      },
      act: (bloc) => bloc.add(const SignInSubmitted(username: 'qa@lab.test', password: 'bad')),
      expect: () => const [
        SignInState(status: SignInStatus.submitting),
        SignInState(status: SignInStatus.failure, failure: UnauthorizedFailure(code: 'INVALID_CREDENTIALS')),
      ],
    );
  });

  group('ChangePasswordBloc', () {
    blocTest<ChangePasswordBloc, ChangePasswordState>(
      'sends the passwords and reports success',
      build: () {
        final iam = MockIamRepository();
        when(() => iam.changePassword(currentPassword: 'temp1234', newPassword: 'mine5678')).thenAnswer((_) async {});
        return ChangePasswordBloc(iamService: IamFacadeService(repository: iam));
      },
      act: (bloc) => bloc.add(const PasswordChangeSubmitted(currentPassword: 'temp1234', newPassword: 'mine5678')),
      expect: () => const [
        ChangePasswordState(status: ChangePasswordStatus.submitting),
        ChangePasswordState(status: ChangePasswordStatus.success),
      ],
    );

    blocTest<ChangePasswordBloc, ChangePasswordState>(
      'a wrong current password is shown as a failure',
      build: () {
        final iam = MockIamRepository();
        when(() => iam.changePassword(currentPassword: 'wrong123', newPassword: 'mine5678'))
            .thenThrow(const BadRequestFailure(message: 'The current password is incorrect'));
        return ChangePasswordBloc(iamService: IamFacadeService(repository: iam));
      },
      act: (bloc) => bloc.add(const PasswordChangeSubmitted(currentPassword: 'wrong123', newPassword: 'mine5678')),
      skip: 1,
      expect: () => [
        isA<ChangePasswordState>()
            .having((s) => s.status, 'status', ChangePasswordStatus.failure)
            .having((s) => s.failure?.message, 'message', 'The current password is incorrect'),
      ],
    );
  });

  group('PasswordRecoveryBloc', () {
    blocTest<PasswordRecoveryBloc, PasswordRecoveryState>(
      'asks for the code, then resets the password',
      build: () {
        final iam = MockIamRepository();
        when(() => iam.requestPasswordRecovery(account: 'ana')).thenAnswer((_) async => 15);
        when(() => iam.resetPassword(account: 'ana', code: '123456', newPassword: 'nueva1234'))
            .thenAnswer((_) async => 'ana');
        return PasswordRecoveryBloc(iamService: IamFacadeService(repository: iam));
      },
      act: (bloc) async {
        bloc.add(const PasswordRecoveryRequested(account: 'ana'));
        await Future<void>.delayed(Duration.zero);
        bloc.add(const PasswordResetSubmitted(code: '123456', newPassword: 'nueva1234'));
      },
      expect: () => const [
        PasswordRecoveryState(submitting: true, account: 'ana'),
        PasswordRecoveryState(step: PasswordRecoveryStep.reset, account: 'ana', codeValidityMinutes: 15),
        PasswordRecoveryState(step: PasswordRecoveryStep.reset, submitting: true, account: 'ana', codeValidityMinutes: 15),
        PasswordRecoveryState(step: PasswordRecoveryStep.done, account: 'ana', codeValidityMinutes: 15),
      ],
    );

    blocTest<PasswordRecoveryBloc, PasswordRecoveryState>(
      'stays on the step and shows the error when the code is wrong',
      build: () {
        final iam = MockIamRepository();
        when(() => iam.resetPassword(account: 'ana', code: '000000', newPassword: 'nueva1234'))
            .thenThrow(const BadRequestFailure(message: 'The verification code is not valid or has expired'));
        return PasswordRecoveryBloc(iamService: IamFacadeService(repository: iam));
      },
      seed: () => const PasswordRecoveryState(step: PasswordRecoveryStep.reset, account: 'ana', codeValidityMinutes: 15),
      act: (bloc) => bloc.add(const PasswordResetSubmitted(code: '000000', newPassword: 'nueva1234')),
      skip: 1,
      expect: () => [
        isA<PasswordRecoveryState>()
            .having((s) => s.step, 'step', PasswordRecoveryStep.reset)
            .having((s) => s.submitting, 'submitting', false)
            .having((s) => s.failure, 'failure', isA<BadRequestFailure>()),
      ],
    );
  });

  group('AlertsBloc', () {
    late MockLaboratoryRepository labRepo;
    late MockEquipmentRepository equipmentRepo;
    late MockTelemetryRepository telemetryRepo;
    late MockComplianceRepository complianceRepo;
    // The container monitor of the alert fixtures.
    const monitor = TelemetryTarget(deviceId: 10, environmentId: 3, containerMonitor: true);
    const temperature = MetricThreshold(metric: MonitoredMetric.temperature, unit: '°C', normalMin: 15, normalMax: 30);

    setUp(() {
      labRepo = MockLaboratoryRepository();
      equipmentRepo = MockEquipmentRepository();
      telemetryRepo = MockTelemetryRepository();
      complianceRepo = MockComplianceRepository();
      when(() => labRepo.getEnvironments(lab)).thenAnswer((_) async => [storage]);
      when(() => equipmentRepo.getByLaboratory(lab)).thenAnswer((_) async => [equipmentFixture(id: 10)]);
      when(() => telemetryRepo.getProfile(lab, monitor)).thenAnswer((_) async => null);
    });

    AlertsBloc build() => AlertsBloc(
      laboratoryApi: LaboratoryApi(LaboratoryFacadeService(repository: labRepo)),
      equipmentApi: EquipmentApi(EquipmentFacadeService(repository: equipmentRepo)),
      telemetryApi: TelemetryApi(TelemetryFacadeService(repository: telemetryRepo)),
      complianceService: complianceFacade(complianceRepo),
      laboratoryId: () => lab,
    );

    blocTest<AlertsBloc, AlertsState>(
      'shows open alerts first and filters by status',
      build: () {
        when(() => complianceRepo.getEnvironmentAlerts(lab, 3)).thenAnswer(
          (_) async => [alertFixture(id: 1), alertFixture(id: 2, status: AlertStatus.resolved)],
        );
        return build();
      },
      act: (bloc) async {
        bloc.add(const AlertsRequested());
        await Future<void>.delayed(Duration.zero);
        bloc.add(const AlertsFilterChanged(AlertFilter.resolved));
      },
      verify: (bloc) {
        expect(bloc.state.remote.data?.deviceNames[10], 'Stability Chamber');
        expect(bloc.state.remote.data?.environmentNames[3], 'Cold storage');
        expect(bloc.state.visible.map((a) => a.id), [2]);
      },
    );

    test('a variable narrows the alerts and their counts', () {
      final state = AlertsState(
        variable: MonitoredMetric.humidity,
        remote: RemoteState(
          status: ViewStatus.success,
          data: AlertsData(
            alerts: [
              alertFixture(id: 1),
              alertFixture(id: 2, parameterName: 'HUMIDITY', unit: '%RH'),
              alertFixture(id: 3, parameterName: 'HUMIDITY', unit: '%RH', status: AlertStatus.resolved),
            ],
            deviceNames: const {},
            environmentNames: const {},
          ),
        ),
      );

      expect(state.visible.map((a) => a.id), [2]);
      expect(state.summary.total, 2);
      expect(state.summary.open, 1);
      expect(state.copyWith(everyVariable: true).visible.map((a) => a.id), [1, 2]);
      // Another change keeps the variable.
      expect(state.copyWith(filter: AlertFilter.all).visible.map((a) => a.id), [2, 3]);
    });

    blocTest<AlertsBloc, AlertsState>(
      'chooses a variable and goes back to every variable',
      build: build,
      act: (bloc) => bloc
        ..add(const AlertsVariableChanged(MonitoredMetric.humidity))
        ..add(const AlertsVariableChanged(null)),
      expect: () => [const AlertsState(variable: MonitoredMetric.humidity), const AlertsState()],
    );

    blocTest<AlertsBloc, AlertsState>(
      "gives each alert the range of its metric in its device's profile, read once",
      build: () {
        when(() => complianceRepo.getEnvironmentAlerts(lab, 3)).thenAnswer(
          (_) async => [alertFixture(id: 1), alertFixture(id: 2, status: AlertStatus.resolved)],
        );
        when(() => telemetryRepo.getProfile(lab, monitor)).thenAnswer(
          (_) async => const EnvironmentalProfile(version: 1, thresholds: [temperature]),
        );
        return build();
      },
      act: (bloc) => bloc.add(const AlertsRequested()),
      verify: (bloc) {
        expect(bloc.state.remote.data?.thresholds, {1: temperature, 2: temperature});
        verify(() => telemetryRepo.getProfile(lab, monitor)).called(1);
      },
    );

    blocTest<AlertsBloc, AlertsState>(
      'the alerts load without ranges when the profile cannot be read',
      build: () {
        when(() => complianceRepo.getEnvironmentAlerts(lab, 3)).thenAnswer((_) async => [alertFixture(id: 1)]);
        when(() => telemetryRepo.getProfile(lab, monitor)).thenThrow(const ServerFailure(statusCode: 500));
        return build();
      },
      act: (bloc) => bloc.add(const AlertsRequested()),
      verify: (bloc) {
        expect(bloc.state.remote.status, ViewStatus.success);
        expect(bloc.state.remote.data?.alerts.map((a) => a.id), [1]);
        expect(bloc.state.remote.data?.thresholds, isEmpty);
      },
    );

    blocTest<AlertsBloc, AlertsState>(
      'errors are exposed as failures',
      build: () {
        when(() => complianceRepo.getEnvironmentAlerts(lab, 3)).thenThrow(const ServerFailure(statusCode: 500));
        return build();
      },
      act: (bloc) => bloc.add(const AlertsRequested()),
      expect: () => [
        isA<AlertsState>().having((s) => s.remote.status, 'status', ViewStatus.loading),
        isA<AlertsState>()
            .having((s) => s.remote.status, 'status', ViewStatus.failure)
            .having((s) => s.remote.failure, 'failure', isA<ServerFailure>()),
      ],
    );
  });

  group('AlertDetailBloc', () {
    late MockComplianceRepository repo;
    late MockEquipmentRepository equipmentRepo;
    late MockLaboratoryRepository labRepo;

    setUp(() {
      repo = MockComplianceRepository();
      equipmentRepo = MockEquipmentRepository();
      labRepo = MockLaboratoryRepository();
      when(() => repo.getAlert(1)).thenAnswer((_) async => alertFixture(id: 1));
      when(() => equipmentRepo.getById(lab, 10)).thenAnswer((_) async => equipmentFixture());
      when(() => labRepo.getEnvironments(lab)).thenAnswer((_) async => [storage]);
      when(() => labRepo.getStaff(lab)).thenThrow(const ForbiddenFailure());
    });

    AlertDetailBloc build() => AlertDetailBloc(
      alertId: 1,
      complianceService: complianceFacade(repo),
      equipmentApi: EquipmentApi(EquipmentFacadeService(repository: equipmentRepo)),
      laboratoryApi: LaboratoryApi(LaboratoryFacadeService(repository: labRepo)),
      laboratoryId: () => lab,
    );

    blocTest<AlertDetailBloc, AlertDetailState>(
      'acknowledge reloads the alert; names are optional',
      build: () {
        when(() => repo.acknowledge(1)).thenAnswer((_) async {
          when(() => repo.getAlert(1)).thenAnswer((_) async => alertFixture(id: 1, status: AlertStatus.acknowledged));
          return alertFixture(id: 1, status: AlertStatus.acknowledged);
        });
        return build();
      },
      act: (bloc) async {
        bloc.add(const AlertDetailRequested());
        await Future<void>.delayed(const Duration(milliseconds: 10));
        bloc.add(const AlertAcknowledgeSubmitted());
      },
      wait: const Duration(milliseconds: 20),
      verify: (bloc) {
        expect(bloc.state.actionStatus, ReviewActionStatus.success);
        expect(bloc.state.alert.data?.status, AlertStatus.acknowledged);
        expect(bloc.state.context.deviceName, 'Stability Chamber');
        expect(bloc.state.context.environmentName, 'Cold storage');
        expect(bloc.state.context.people, isEmpty);
      },
    );

    blocTest<AlertDetailBloc, AlertDetailState>(
      'backend rejection is shown and the alert is kept',
      build: () {
        when(() => repo.resolve(1, 'Done')).thenThrow(const ConflictFailure(message: 'Alert is already resolved'));
        return build();
      },
      act: (bloc) async {
        bloc.add(const AlertDetailRequested());
        await Future<void>.delayed(const Duration(milliseconds: 10));
        bloc.add(const AlertResolveSubmitted('Done'));
      },
      wait: const Duration(milliseconds: 20),
      verify: (bloc) {
        expect(bloc.state.actionStatus, ReviewActionStatus.failure);
        expect(bloc.state.actionFailure?.message, 'Alert is already resolved');
        expect(bloc.state.alert.data?.status, AlertStatus.unresolved);
      },
    );
  });

  group('Batches', () {
    blocTest<BatchListBloc, BatchListState>(
      'filters by status and search query',
      build: () {
        final repo = MockBatchRepository();
        when(() => repo.getByLaboratory(lab)).thenAnswer(
          (_) async => [batchFixture(id: 1, batchNumber: 'LOT-A'), batchFixture(id: 2, batchNumber: 'LOT-B', status: BatchStatus.released)],
        );
        return BatchListBloc(batchService: BatchFacadeService(repository: repo), laboratoryId: () => lab);
      },
      act: (bloc) async {
        bloc.add(const BatchListRequested());
        await Future<void>.delayed(Duration.zero);
        bloc.add(const BatchListFilterChanged(BatchFilter.released));
        bloc.add(const BatchListQueryChanged('lot-b'));
      },
      verify: (bloc) {
        expect(bloc.state.summary.total, 2);
        expect(bloc.state.visible.map((b) => b.id), [2]);
      },
    );

    blocTest<BatchDetailBloc, BatchDetailState>(
      'release signs the batch and reloads its traceability',
      build: () {
        final repo = MockBatchRepository();
        final compliance = MockComplianceRepository();
        final reporting = MockReportingRepository();
        final labRepo = MockLaboratoryRepository();
        final pending = batchFixture();
        final released = batchFixture(status: BatchStatus.released);
        var current = pending;
        when(() => repo.getByLaboratory(lab)).thenAnswer((_) async => [current]);
        when(() => repo.getTraceability(lab, any())).thenAnswer((_) async => BatchTraceability(batch: current));
        when(() => repo.release(lab, pending, releaseDate: '2026-09-04', notes: 'Approved')).thenAnswer((_) async {
          current = released;
        });
        when(() => compliance.getBatchEvents(3)).thenAnswer((_) async => const []);
        when(() => reporting.getBatchAuditLogs(3)).thenAnswer((_) async => const []);
        when(() => labRepo.getStaff(lab)).thenAnswer((_) async => const []);
        return BatchDetailBloc(
          batchId: 3,
          batchService: BatchFacadeService(repository: repo),
          complianceApi: ComplianceApi(complianceFacade(compliance)),
          reportingApi: ReportingApi(reportingFacade(reporting)),
          laboratoryApi: LaboratoryApi(LaboratoryFacadeService(repository: labRepo)),
          laboratoryId: () => lab,
        );
      },
      act: (bloc) async {
        bloc.add(const BatchDetailRequested());
        await Future<void>.delayed(const Duration(milliseconds: 10));
        bloc.add(BatchReleaseSubmitted(date: DateTime(2026, 9, 4), notes: 'Approved'));
      },
      wait: const Duration(milliseconds: 20),
      verify: (bloc) {
        expect(bloc.state.actionStatus, BatchActionStatus.success);
        expect(bloc.state.detail.data?.batch.status, BatchStatus.released);
      },
    );
  });

  group('TelemetryDashboardBloc', () {
    late MockEquipmentRepository equipmentRepo;
    late MockLaboratoryRepository labRepo;
    late MockTelemetryRepository telemetryRepo;

    setUp(() {
      equipmentRepo = MockEquipmentRepository();
      labRepo = MockLaboratoryRepository();
      telemetryRepo = MockTelemetryRepository();
      when(() => equipmentRepo.getByLaboratory(lab)).thenAnswer(
        (_) async => [
          equipmentFixture(id: 10),
          equipmentFixture(id: 11, name: 'Balance', deviceType: null),
          equipmentFixture(id: 12, name: 'Room sensor', deviceType: null, environmentId: 3),
        ],
      );
      when(() => labRepo.getEnvironments(lab)).thenAnswer((_) async => [storage]);
      when(() => telemetryRepo.getConnection(lab, any())).thenAnswer(
        (inv) async => DeviceConnection(
          deviceId: (inv.positionalArguments[1] as TelemetryTarget).deviceId,
          status: ConnectionStatus.connected,
        ),
      );
      when(() => telemetryRepo.getMeasurements(lab, any(), from: any(named: 'from'), to: any(named: 'to'))).thenAnswer(
        // Recent readings: live polling keeps only the last 24 hours.
        (_) async => [measurementFixture(id: 1, value: 6, measuredAt: DateTime.now().toUtc())],
      );
      when(() => telemetryRepo.getProfile(lab, any())).thenAnswer((_) async => null);
      when(() => telemetryRepo.getActuationEvents(lab, any(), from: any(named: 'from'), to: any(named: 'to')))
          .thenAnswer((_) async => const []);
    });

    TelemetryDashboardBloc build() => TelemetryDashboardBloc(
      equipmentApi: EquipmentApi(EquipmentFacadeService(repository: equipmentRepo)),
      laboratoryApi: LaboratoryApi(LaboratoryFacadeService(repository: labRepo)),
      telemetryService: TelemetryFacadeService(repository: telemetryRepo),
      laboratoryId: () => lab,
      pollInterval: const Duration(milliseconds: 20),
    );

    blocTest<TelemetryDashboardBloc, TelemetryState>(
      'offers only IoT devices, selects one and starts polling',
      build: build,
      act: (bloc) => bloc.add(const TelemetryStarted(deviceId: 10)),
      wait: const Duration(milliseconds: 250),
      verify: (bloc) {
        expect(bloc.state.catalog.data?.devices.map((d) => d.id), [10]);
        expect(bloc.state.selectedDeviceId, 10);
        expect(bloc.state.polling, isTrue);
        expect(bloc.state.snapshot.data?.readings.single.latest.value, 6);
        // Initial load + at least one poll tick.
        verify(() => telemetryRepo.getConnection(lab, any())).called(greaterThan(1));
      },
    );

    blocTest<TelemetryDashboardBloc, TelemetryState>(
      'keeps the chosen view when another device is chosen',
      build: () {
        when(() => equipmentRepo.getByLaboratory(lab)).thenAnswer(
          (_) async => [equipmentFixture(id: 10), equipmentFixture(id: 13, name: 'Second chamber')],
        );
        // A reading of whichever device is asked for, so both can be charted.
        when(() => telemetryRepo.getMeasurements(lab, any(), from: any(named: 'from'), to: any(named: 'to'))).thenAnswer(
          (inv) async => [
            measurementFixture(
              deviceId: (inv.positionalArguments[1] as TelemetryTarget).deviceId,
              value: 6,
              measuredAt: DateTime.now().toUtc(),
            ),
          ],
        );
        return build();
      },
      act: (bloc) async {
        bloc.add(const TelemetryStarted(deviceId: 10));
        await Future<void>.delayed(const Duration(milliseconds: 10));
        bloc.add(const TelemetryViewSelected(TelemetryView.stream));
        bloc.add(const TelemetryDeviceSelected(13));
      },
      wait: const Duration(milliseconds: 10),
      verify: (bloc) {
        expect(bloc.state.selectedDeviceId, 13);
        expect(bloc.state.view, TelemetryView.stream);
        expect(bloc.state.shownView, TelemetryView.stream);
      },
    );

    test('closing the bloc cancels the polling timer', () async {
      final bloc = build()..add(const TelemetryStarted());
      await Future<void>.delayed(const Duration(milliseconds: 30));
      await bloc.close();
      clearInteractions(telemetryRepo);
      await Future<void>.delayed(const Duration(milliseconds: 80));
      verifyNever(() => telemetryRepo.getConnection(lab, any()));
    });

    blocTest<TelemetryDashboardBloc, TelemetryState>(
      'pausing stops polling',
      build: build,
      act: (bloc) async {
        bloc.add(const TelemetryStarted());
        await Future<void>.delayed(const Duration(milliseconds: 10));
        bloc.add(const TelemetryPollingPaused());
        await Future<void>.delayed(const Duration(milliseconds: 5));
        clearInteractions(telemetryRepo);
      },
      wait: const Duration(milliseconds: 80),
      verify: (bloc) {
        expect(bloc.state.polling, isFalse);
        verifyNever(() => telemetryRepo.getConnection(lab, any()));
      },
    );
  });

  group('Notifications', () {
    test('opening an unread notice marks it as read and refreshes the bell', () async {
      final repo = MockComplianceRepository();
      var read = false;
      const unread = AppNotification(id: 1, type: NotificationType.alertOpened, subjectType: 'ALERT', subjectId: 9);
      final readNotice = AppNotification(
        id: 1,
        type: NotificationType.alertOpened,
        subjectType: 'ALERT',
        subjectId: 9,
        readAt: DateTime.utc(2026, 10, 5),
      );
      when(() => repo.getNotifications(limit: 50)).thenAnswer((_) async => [if (read) readNotice else unread]);
      when(() => repo.markRead(1)).thenAnswer((_) async => read = true);
      when(() => repo.getUnreadCount()).thenAnswer((_) async => read ? 0 : 1);
      final bell = UnreadNotificationsController(complianceService: complianceFacade(repo));
      await bell.refresh();
      expect(bell.count, 1);

      final bloc = NotificationsBloc(
        complianceService: complianceFacade(repo),
        onReadChanged: bell.refresh,
      )..add(const NotificationsRequested());
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(bloc.state.unread, 1);

      bloc.add(const NotificationOpened(unread));
      await Future<void>.delayed(const Duration(milliseconds: 10));

      expect(bloc.state.unread, 0);
      expect(bell.count, 0);
      await bloc.close();
      bell.dispose();
    });

    group('mark all as read', () {
      const unread = AppNotification(id: 1, type: NotificationType.alertOpened, subjectType: 'ALERT', subjectId: 9);
      late MockComplianceRepository repo;
      late int refreshes;

      Future<NotificationsBloc> loaded() async {
        final bloc = NotificationsBloc(complianceService: complianceFacade(repo), onReadChanged: () async => refreshes++)
          ..add(const NotificationsRequested());
        await Future<void>.delayed(const Duration(milliseconds: 10));
        return bloc;
      }

      setUp(() {
        repo = MockComplianceRepository();
        refreshes = 0;
        when(() => repo.getNotifications(limit: 50)).thenAnswer((_) async => [unread]);
        when(() => repo.markAllRead()).thenAnswer((_) async {});
      });

      test('shows them read at once and can be undone without reaching the server', () async {
        final bloc = await loaded();

        bloc.add(const NotificationsAllRead());
        await Future<void>.delayed(Duration.zero);
        expect(bloc.state.unread, 0);
        expect(bloc.state.pendingAllRead, isTrue);

        bloc.add(const NotificationsAllReadUndone());
        await Future<void>.delayed(Duration.zero);
        expect(bloc.state.unread, 1);
        expect(bloc.state.pendingAllRead, isFalse);

        await bloc.close();
        verifyNever(() => repo.markAllRead());
      });

      test('saves on the server when the undo window ends', () async {
        final bloc = await loaded();

        bloc
          ..add(const NotificationsAllRead())
          ..add(const NotificationsAllReadConfirmed());
        await Future<void>.delayed(const Duration(milliseconds: 10));

        verify(() => repo.markAllRead()).called(1);
        expect(bloc.state.pendingAllRead, isFalse);
        expect(refreshes, 1);
        await bloc.close();
      });

      test('leaving the screen inside the undo window still saves it', () async {
        final bloc = await loaded();

        bloc.add(const NotificationsAllRead());
        await Future<void>.delayed(Duration.zero);
        await bloc.close();

        verify(() => repo.markAllRead()).called(1);
        expect(refreshes, 1);
      });
    });
  });
}
