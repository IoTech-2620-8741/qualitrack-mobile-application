# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [1.2.0] - 2026-11-29

### Added

- Identity and Access Management (iam): recover a forgotten password from the sign-in screen with a code sent by e-mail, as in QualiTrack Web (#55).

### Changed

- Release: the version is 1.2.0 (build 3) in `pubspec.yaml` and in the About screen.
- App (app): the launcher icon is the QualiTrack shield on a white background, adaptive on Android 8+ (the same icon as the test environment app) (#47).
- Compliance & Alerting (compliance): the alerts use the same Spanish words as QualiTrack Web: «Registrar atención», «Sin atender» and «En atención» (#50).
- Command Center (command-center): Home calls the pending and in-progress batches «Open batches» instead of «Awaiting QA release» (#51).
- Common (common): the lists open their filters from a «Filter» button in the summary card, instead of a floating button that covered the last item (#53).
- Docs: `docs/mobile-api-mapping.md` is in English and maps the password recovery endpoints the app now uses (#55).
- CI: `ci.yml` verifies every pull request into `develop` or `main`, release and hotfix branches included, as the ruleset of both branches requires (#56).

### Fixed

- Inventory (inventory): long raw material names take two lines, and the stock badge sits under the code so the name is not cut (#48).
- Compliance & Alerting (compliance): the alert detail header says how long an open alert has been open, and leaves its dates, labeled, to the technical inspection (#49).
- Compliance & Alerting (compliance): the deviations count of an alert card says what it counts (#49).
- Compliance & Alerting (compliance): the location of an alert card takes two lines instead of being cut (#49).
- Command Center (command-center): Home says what to check for the devices that require review (#51).
- Tracking & Telemetry (tracking): the telemetry dashboard says how long a device that requires review has been silent and what to check (#51).
- Equipment (equipment): the equipment detail says how long ago a device that requires review last communicated and what to check (#51).
- i18n: the quantity unit «units» shows in the language of the app, in the singular for one (#52).
- Equipment (equipment): the equipment types QualiTrack Web suggests show in the language of the app (#52).
- i18n: the Spanish batch search hint and maintenance tab are short enough not to be cut at 375 dp (#54).

## [1.1.0] - 2026-11-28

### Added

- Compliance & Alerting (compliance): the notifications tell when the condition of an open alert returned to normal and deviated again (`ALERT_RECURRED`, qualitrack-platform 2.2.0), with its severity, value and the alert icon, in English and Spanish. The alert detail of an incident with several deviations shows the value and time of the latest one (`lastRecordedValue`, optional, so the alerts stored before it keep working) (#44).
- Compliance & Alerting (compliance): the alerts can be narrowed by variable: air quality, humidity, temperature and luminosity (#43, #44).
- Tracking & Telemetry (tracking): a switch between the current readings and the live stream of the telemetry (#42).

### Changed

- Release: the version is 1.1.0 (build 2) in `pubspec.yaml` and in the About screen.
- Tracking & Telemetry (tracking): the device is chosen from a card and its readings are shown with their range; the deviations list leaves the telemetry dashboard (#38).
- Compliance & Alerting (compliance) and Command Center (command-center): each alert is drawn against the normal range of its device's profile with a range bar shared by the alerts of the Home, and each telemetry reading is read on its own (#40).
- Command Center (command-center): the view switch of the Home shows only its icons, named for screen readers (#41, #42).
- Docs: `docs/mobile-api-mapping.md` is checked against the OpenAPI of qualitrack-platform 2.2.0 (#44).

### Removed

- i18n: the unused `connectedOfTotal` string (#44).

## [1.0.0] - 2026-11-14

First stable version of QualiTrack Mobile from the official repository. Every stable `vX.Y.Z` tag on `main` builds the release APK and distributes it to the testers.

### Added

- Reporting & Audit (reporting): the Reports screen has three tabs (Deviations, Measurements and History), each with a short preview and a "See more" button for the full list; a period without data offers the last 31 days (#20).
- Inventory (inventory): cards and items of their own for the materials, receipts, movements, usages, stock summary and quantities, a filter bar and a low stock banner (#22, #23).
- Batch (batch): the history of a batch as one timeline and the batch list filtered with its status counters (#25).
- Common (common): Material Design 3 building blocks (toggle bar, search bar, FAB menu, filter summary card, secondary tabs and a card with press feedback), pull-to-refresh on every list, the QualiTrack palette and the Rubik typography (#26, #33).
- Equipment (equipment): the edge gateways are named and can be filtered, and their BPM limits are hidden (#30).
- Command Center (command-center): the Home by priority, as a list or as a dashboard kept on the device: a red banner while a critical alert is open, four figures to review (open alerts, devices online, batches awaiting the QA decision and materials below the minimum stock) and the most urgent alerts in the rest of the screen, without scrolling (#28, #29, #33).
- Tests: an architecture test enforces the DDD layer and bounded-context rules (#8).
- CI: `flutter analyze` and `flutter test` run on every pull request from a `feature/*` branch into `develop` (#4). The `Build APK and distribute` workflow builds the release APK of every stable `vX.Y.Z` tag that matches the `pubspec.yaml` version and sends it to the `qa-testers` group of Firebase App Distribution (#34, #35).

### Changed

- Architecture: every bounded context (batch, iam, profile, subscription, laboratory, inventory, equipment, tracking, compliance and reporting) has the api, application, domain, infrastructure and presentation layers, with a facade service, `*Interface` contracts, logic mixins, models, data providers and a repository. The contexts reach each other only through their `api` (#2, #5, #6, #7, #11–#18, #20). `shared` is renamed to `common` and `l10n` to `i18n` (#9, #10), and `docs/architecture.md` describes the new structure (#19).
- Compliance & Alerting (compliance): the alerts are named the same way on every screen, their detail shows the most important data first with the review actions in a bottom bar and links the device, and unread notifications carry a single cue (#27).
- IHC corrections: consistent navigation and icons, the tabs of the Report, portrait only, the Alerts tab right after Home, error views titled by their cause, backend codes translated, consistent lists and details, the profile photo changed from the avatar and signing out confirmed (#28, #31).
- i18n: the singular is used when a count is 1, in English and Spanish (#32).
- CI: the APK workflow inherited from the migration is replaced by the one of #34, which only distributes stable tags (#4, #34, #35).

### Fixed

- The test suite compiles again after the restructuring of the batch context (#4).

## [0.1.0] - 2026-10-06

### Added

- First version of the QualiTrack Flutter companion app in this repository, migrated from the previous organization repository: the bounded contexts iam, laboratory, inventory, equipment, tracking (telemetry with 15 s live polling), compliance (alerts to acknowledge and resolve), batch (traceability, release and rejection), command_center, reporting and subscription; English and Spanish strings, `go_router` navigation, `get_it` dependency injection, the tests, the verify scripts, the documentation and a workflow that builds the APK of `v*` tags (#1).

[Unreleased]: https://github.com/IoTech-2620-8741/qualitrack-mobile-application/compare/v1.2.0...HEAD
[1.2.0]: https://github.com/IoTech-2620-8741/qualitrack-mobile-application/compare/v1.1.0...v1.2.0
[1.1.0]: https://github.com/IoTech-2620-8741/qualitrack-mobile-application/compare/v1.0.0...v1.1.0
[1.0.0]: https://github.com/IoTech-2620-8741/qualitrack-mobile-application/compare/v0.1.0...v1.0.0
[0.1.0]: https://github.com/IoTech-2620-8741/qualitrack-mobile-application/releases/tag/v0.1.0
