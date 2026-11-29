import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:qualitrack_mobile/common/presentation/remote_state.dart';
import 'package:qualitrack_mobile/common/presentation/view_status.dart';
import 'package:qualitrack_mobile/common/presentation/widgets/status_badge.dart';
import 'package:qualitrack_mobile/inventory/presentation/bloc/inventory_bloc.dart';
import 'package:qualitrack_mobile/inventory/presentation/screens/inventory_screen.dart';

import '../helpers/fixtures.dart';
import '../helpers/pump_app.dart';

class MockInventoryBloc extends MockBloc<InventoryEvent, InventoryState> implements InventoryBloc {}

void main() {
  late MockInventoryBloc bloc;

  setUp(() {
    bloc = MockInventoryBloc();
    when(() => bloc.state).thenReturn(
      InventoryState(
        remote: RemoteState(
          status: ViewStatus.success,
          data: [
            materialFixture(name: 'Hierro'),
            materialFixture(id: 2, name: 'Lactosa', usable: 10, stockStatus: 'OK'),
          ],
        ),
        environmentNames: const {3: 'Cold storage'},
      ),
    );
  });

  testWidgets('filters the stock from the summary card', (tester) async {
    await tester.pumpLocalized(BlocProvider<InventoryBloc>.value(value: bloc, child: const InventoryScreen()));

    expect(find.text('SHOWING: ALL'), findsOneWidget);
    expect(find.bySemanticsLabel('Showing: All, 2 of 2'), findsOneWidget);
    expect(find.byType(FilterChip), findsNothing);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Filter'));
    await tester.pumpAndSettle();
    // "Hierro" is below its minimum and has blocked stock (3 usable of 10 physical).
    expect(find.bySemanticsLabel('Below minimum, 1'), findsOneWidget);
    expect(find.bySemanticsLabel('Blocked stock, 1'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Below minimum, 1'));
    await tester.pumpAndSettle();
    verify(() => bloc.add(const InventoryFilterChanged(InventoryFilter.belowMinimum))).called(1);
  });

  testWidgets('opens the filter from a labeled button above the list and leaves no FAB', (tester) async {
    await tester.pumpLocalized(BlocProvider<InventoryBloc>.value(value: bloc, child: const InventoryScreen()));

    expect(find.byType(FloatingActionButton), findsNothing);
    expect(find.text('Filter'), findsOneWidget);

    await tester.tap(find.text('Filter'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Below minimum, 1'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Below minimum, 1'));
    await tester.pumpAndSettle();
    verify(() => bloc.add(const InventoryFilterChanged(InventoryFilter.belowMinimum))).called(1);
    expect(find.bySemanticsLabel('Below minimum, 1'), findsNothing);
  });

  testWidgets('screen readers can choose a filter in the sheet', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpLocalized(BlocProvider<InventoryBloc>.value(value: bloc, child: const InventoryScreen()));
    await tester.tap(find.text('Filter'));
    await tester.pumpAndSettle();

    final option = tester.getSemantics(find.bySemanticsLabel('Below minimum, 1'));
    expect(option.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
    handle.dispose();
  });

  testWidgets('the filter button fits the summary card in Spanish at text scale 1.3', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpLocalized(
      BlocProvider<InventoryBloc>.value(value: bloc, child: const InventoryScreen()),
      locale: const Locale('es'),
    );

    expect(find.text('Filtrar'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('counts a single material in the singular', (tester) async {
    when(() => bloc.state).thenReturn(
      InventoryState(remote: RemoteState(status: ViewStatus.success, data: [materialFixture()])),
    );
    final screen = BlocProvider<InventoryBloc>.value(value: bloc, child: const InventoryScreen());

    await tester.pumpLocalized(screen);
    expect(find.text('1 material'), findsOneWidget);

    await tester.pumpLocalized(screen, locale: const Locale('es'));
    expect(find.text('1 material'), findsOneWidget);
  });

  testWidgets('shows a long material name in two lines with the stock badge under the code', (tester) async {
    when(() => bloc.state).thenReturn(
      InventoryState(
        remote: RemoteState(
          status: ViewStatus.success,
          data: [materialFixture(name: 'Amoxicilina trihidrato compactada 500 mg')],
        ),
      ),
    );
    await tester.pumpLocalized(BlocProvider<InventoryBloc>.value(value: bloc, child: const InventoryScreen()));

    final name = find.text('Amoxicilina trihidrato compactada 500 mg');
    expect(tester.widget<Text>(name).maxLines, 2);
    final badge = find.byType(StatusBadge).first;
    expect(tester.getTopLeft(badge).dy, greaterThan(tester.getBottomLeft(name).dy));
    expect(tester.takeException(), isNull);
  });

  testWidgets('fits a long material name in Spanish at text scale 1.3', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    when(() => bloc.state).thenReturn(
      InventoryState(
        remote: RemoteState(
          status: ViewStatus.success,
          data: [materialFixture(name: 'Amoxicilina trihidrato compactada 500 mg')],
        ),
        environmentNames: const {3: 'Almacén de producto terminado'},
      ),
    );
    await tester.pumpLocalized(
      BlocProvider<InventoryBloc>.value(value: bloc, child: const InventoryScreen()),
      locale: const Locale('es'),
      size: const Size(375, 812),
    );

    expect(tester.takeException(), isNull);
  });

  testWidgets('shows the unit "units" in Spanish and keeps any other unit as it comes', (tester) async {
    when(() => bloc.state).thenReturn(
      InventoryState(
        remote: RemoteState(
          status: ViewStatus.success,
          data: [materialFixture(name: 'Hierro', unit: 'kg'), materialFixture(id: 2, name: 'Cápsulas', unit: 'units')],
        ),
      ),
    );
    await tester.pumpLocalized(
      BlocProvider<InventoryBloc>.value(value: bloc, child: const InventoryScreen()),
      locale: const Locale('es'),
    );

    expect(find.textContaining(' kg'), findsWidgets);
    expect(find.textContaining(' unidades'), findsWidgets);
    expect(find.textContaining(' units'), findsNothing);
  });

  testWidgets('shows each stock quantity whole in Spanish at 375 dp', (tester) async {
    when(() => bloc.state).thenReturn(
      InventoryState(
        remote: RemoteState(status: ViewStatus.success, data: [materialFixture(usable: 100, unit: 'units')]),
      ),
    );
    await tester.pumpLocalized(
      BlocProvider<InventoryBloc>.value(value: bloc, child: const InventoryScreen()),
      locale: const Locale('es'),
      size: const Size(375, 812),
    );

    final quantities = find.byWidgetPredicate((widget) => widget is Text && (widget.data ?? '').endsWith(' unidades'));
    expect(quantities, findsNWidgets(3));
    for (final quantity in quantities.evaluate()) {
      final paragraph = tester.renderObject<RenderParagraph>(
        find.descendant(of: find.byWidget(quantity.widget), matching: find.byType(RichText)),
      );
      expect(paragraph.didExceedMaxLines, isFalse, reason: (quantity.widget as Text).data);
    }
  });
}
