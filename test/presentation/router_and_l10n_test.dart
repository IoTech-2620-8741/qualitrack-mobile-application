import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qualitrack_mobile/app/router/app_router.dart';
import 'package:qualitrack_mobile/app/router/app_routes.dart';
import 'package:qualitrack_mobile/iam/application/session_controller.dart';
import 'package:qualitrack_mobile/common/presentation/i18n/app_localizations.dart';
import 'package:qualitrack_mobile/common/presentation/labels.dart';
import 'package:qualitrack_mobile/common/presentation/widgets/status_badge.dart';

void main() {
  group('route guard', () {
    test('protected routes require a session', () {
      expect(resolveRedirect(SessionStatus.unauthenticated, '/alerts/3'), AppRoutes.signIn);
      expect(resolveRedirect(SessionStatus.unauthenticated, AppRoutes.signIn), isNull);
      expect(resolveRedirect(SessionStatus.unauthenticated, AppRoutes.passwordRecovery), isNull);
      expect(resolveRedirect(SessionStatus.unknown, AppRoutes.home), AppRoutes.splash);
    });

    test('authenticated users leave public routes', () {
      expect(resolveRedirect(SessionStatus.authenticated, AppRoutes.signIn), AppRoutes.home);
      expect(resolveRedirect(SessionStatus.authenticated, AppRoutes.changePassword), AppRoutes.home);
      expect(resolveRedirect(SessionStatus.authenticated, '/batches/3'), isNull);
    });

    test('a temporary password confines the user to the password change', () {
      expect(resolveRedirect(SessionStatus.passwordChangeRequired, AppRoutes.home), AppRoutes.changePassword);
      expect(resolveRedirect(SessionStatus.passwordChangeRequired, AppRoutes.changePassword), isNull);
    });

    test('incomplete setup is confined to the setup page', () {
      expect(resolveRedirect(SessionStatus.setupRequired, AppRoutes.home), AppRoutes.setupRequired);
      expect(resolveRedirect(SessionStatus.setupRequired, AppRoutes.setupRequired), isNull);
    });

    test('only quality managers open the subscription', () {
      expect(resolveRedirect(SessionStatus.authenticated, AppRoutes.billing), AppRoutes.more);
      expect(resolveRedirect(SessionStatus.authenticated, AppRoutes.billing, canManageQuality: true), isNull);
    });
  });

  group('localization', () {
    test('English and Spanish define the same keys', () {
      expect(AppLocalizations.spanishKeys, AppLocalizations.englishKeys);
    });

    test('unsupported languages fall back to English', () {
      expect(AppLocalizations.resolve(const Locale('fr'), AppLocalizations.supportedLocales), const Locale('en'));
      expect(AppLocalizations.resolve(const Locale('es', 'PE'), AppLocalizations.supportedLocales), const Locale('es'));
    });

    test('metrics are named by code and unknown ones keep the raw text', () {
      final en = AppLocalizations(const Locale('en'));
      expect(metricLabel(en, 'TEMPERATURE'), en.metricTemperature);
      expect(alertVariable(en, 'DOOR_OPEN'), 'Door open');
      expect(timeInRangeTone(100), BadgeTone.success);
      expect(timeInRangeTone(99.5), BadgeTone.warning);
      expect(timeInRangeTone(null), BadgeTone.neutral);
    });

    test('placeholders are replaced', () {
      final es = AppLocalizations(const Locale('es'));
      expect(es.pageOf(1, 3), 'Página 1 de 3');
      expect(es.notificationsUnread(2), 'Notificaciones, 2 sin leer');
      expect(
        AppLocalizations(const Locale('en')).noticeBatchReleased('Billy', 'LOT-1'),
        'Billy released batch LOT-1.',
      );
    });

    // The Home breaks its banner only after ': ' and a row detail only at ' · ': a
    // translation without them would wrap anywhere, so it fails here instead.
    test('every language keeps the separators the Home wraps its texts at', () {
      for (final locale in AppLocalizations.supportedLocales) {
        final i18n = AppLocalizations(locale);
        for (final banner in [i18n.homeStatusCritical(2), i18n.homeStatusCriticalOne]) {
          expect(banner, contains(': '), reason: '$locale');
        }
        for (final detail in [
          i18n.homeAlertsDetail(3, 2),
          i18n.homeAlertsDetailOneAcknowledged(3),
          i18n.homeBatchesDetail(2, 3),
          i18n.homeBatchesDetailOnePending(3),
        ]) {
          expect(detail, contains(' · '), reason: '$locale');
        }
      }
    });

    test('batches in progress read "En proceso", as the style guide and Web say', () {
      final es = AppLocalizations(const Locale('es'));
      expect(es.batchInProgress, 'En proceso');
      expect(es.homeBatchesInProgress, 'Lotes en proceso');
      expect(es.homeBatchesDetail(2, 3), '2 pendientes · 3 en proceso');
    });
  });
}
