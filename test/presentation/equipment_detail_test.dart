import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:qualitrack_mobile/common/application/section.dart';
import 'package:qualitrack_mobile/common/presentation/formatting/formatters.dart';
import 'package:qualitrack_mobile/common/presentation/remote_state.dart';
import 'package:qualitrack_mobile/common/presentation/view_status.dart';
import 'package:qualitrack_mobile/equipment/presentation/bloc/equipment_detail_bloc.dart';
import 'package:qualitrack_mobile/equipment/presentation/screens/equipment_detail_screen.dart';
import 'package:qualitrack_mobile/reporting/domain/entities/deviation_entities.dart';
import 'package:qualitrack_mobile/reporting/domain/entities/reporting_enums.dart';
import 'package:qualitrack_mobile/tracking/domain/entities/connection_status.dart';
import 'package:qualitrack_mobile/tracking/domain/entities/device_connection.dart';

import '../helpers/fixtures.dart';
import '../helpers/pump_app.dart';

class MockEquipmentDetailBloc extends MockBloc<EquipmentDetailRequested, RemoteState<EquipmentDetail>>
    implements EquipmentDetailBloc {}

void main() {
  testWidgets('counts a single deviation of a variable in the singular', (tester) async {
    final bloc = MockEquipmentDetailBloc();
    when(() => bloc.state).thenReturn(
      RemoteState(
        status: ViewStatus.success,
        data: EquipmentDetail(
          equipment: equipmentFixture(),
          trends: const Section([
            DeviationTrend(
              parameterName: 'TEMPERATURE',
              equipmentId: 10,
              direction: TrendDirection.stable,
              evaluatedReadings: 12,
              deviationCount: 1,
              criticalDeviationCount: 1,
            ),
          ]),
        ),
      ),
    );
    final screen = BlocProvider<EquipmentDetailBloc>.value(
      value: bloc,
      child: const EquipmentDetailScreen(currentUserId: 42),
    );

    await tester.pumpLocalized(screen);
    expect(find.text('1 deviation · 1 critical'), findsOneWidget);

    await tester.pumpLocalized(screen, locale: const Locale('es'));
    expect(find.text('1 desviación · 1 crítica'), findsOneWidget);
  });

  group('connection', () {
    Widget screenWith(DeviceConnection connection) {
      final bloc = MockEquipmentDetailBloc();
      when(() => bloc.state).thenReturn(
        RemoteState(
          status: ViewStatus.success,
          data: EquipmentDetail(equipment: equipmentFixture(), connection: connection),
        ),
      );
      return BlocProvider<EquipmentDetailBloc>.value(value: bloc, child: const EquipmentDetailScreen(currentUserId: 42));
    }

    testWidgets('shows how long ago a device last communicated', (tester) async {
      final at = DateTime.now().subtract(const Duration(days: 42));
      await tester.pumpLocalized(
        screenWith(DeviceConnection(deviceId: 10, status: ConnectionStatus.requiresReview, lastCommunicationAt: at)),
      );

      expect(find.textContaining(Formatters.dateTime(at, 'en')), findsOneWidget);
      expect(find.textContaining('42 days'), findsOneWidget);
      expect(
        find.text('The device has not communicated within its expected period: check that it is on and connected.'),
        findsOneWidget,
      );
    });

    testWidgets('a device that never communicated still says so', (tester) async {
      await tester.pumpLocalized(
        screenWith(const DeviceConnection(deviceId: 10, status: ConnectionStatus.requiresReview)),
      );

      expect(find.text('Last communication: Never'), findsOneWidget);
    });

    testWidgets('the Spanish maintenance tab is short enough not to be cut', (tester) async {
      await tester.pumpLocalized(
        screenWith(const DeviceConnection(deviceId: 10, status: ConnectionStatus.connected)),
        locale: const Locale('es'),
        // Tall enough to build the tabs, below the connection and the details.
        size: const Size(360, 2000),
      );

      expect(find.text('Mantto.'), findsOneWidget);
    });

    testWidgets('a connected device does not say how long it has been silent', (tester) async {
      await tester.pumpLocalized(
        screenWith(
          DeviceConnection(
            deviceId: 10,
            status: ConnectionStatus.connected,
            lastCommunicationAt: DateTime.now().subtract(const Duration(minutes: 5)),
          ),
        ),
      );

      expect(find.textContaining('No communication for'), findsNothing);
    });
  });
}
