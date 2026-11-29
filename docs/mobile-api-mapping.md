# QualiTrack Mobile — API Mapping

Source of truth: `qualitrack-platform` v2.2.0 (`main` branch); every route of this table exists in that version
(checked against its OpenAPI on 2026-11-28).
All routes are relative to `API_BASE_URL` (e.g. `http://10.0.2.2:8080`) and start with `/api/v1`.
`{lab}` = laboratory of the session, `{env}` = environment.

## Backend-wide rules

| Topic | Behavior |
|---|---|
| Authentication | `POST /authentication/sign-in`, `password-recovery-requests` and `password-resets` are public. Everything else requires `Authorization: Bearer <JWT>`. No token → `401`. |
| Session | `AuthenticatedUserResource {id, username, token, roles, laboratoryId, passwordChangeRequired}`. The JWT expires after 7 days and is also checked against the `userId` claim, because the user can change their username. |
| Onboarding | `GET /users/me/onboarding` → `nextStep ∈ {PASSWORD_CHANGE, SUBSCRIPTION, LABORATORY, READY}`. While it is not `READY`, the operational routes answer `403 {code: ONBOARDING_REQUIRED, nextStep}`. |
| Roles | `ROLE_ADMIN`, `ROLE_QA_MANAGER`, `ROLE_LAB_OPERATOR`, `ROLE_AUDITOR`. The auditor only reads: every write answers `403`. |
| Laboratory | The `/laboratories/{lab}/**` routes answer `403` if the laboratory is not the user's. |
| Errors | `ErrorResource {code, message, details}`: `400`, `403`, `404`, `409`, `413`/`415` (photo), `502` (e-mail provider). |
| Pagination | There is none. The notices accept `limit` (at most 100). |
| Dates | Periods (`from`/`to`) are sent as `Date.toISOString()` in UTC, as Web does. Telemetry accepts up to 31 days. |

## Mapping table

“Any” = any role with an account in the laboratory. The app only writes what this table lists; everything else is recorded in QualiTrack Web.

| Module | Screen | Bounded Context | Endpoint | Method | Role |
|---|---|---|---|---|---|
| iam | Sign in | IAM | `/authentication/sign-in` | POST | Public |
| iam | Sign in → recover the password, step 1: e-mail a 6-digit code (`{account}` → `202 {codeValidityMinutes}`, the same answer whether the account exists or not) | IAM | `/authentication/password-recovery-requests` | POST | Public |
| iam | Recover the password, step 2: new password (`{account, code, newPassword}` → `200 {username}`; a wrong or expired code → `400 VALIDATION_ERROR`) | IAM | `/authentication/password-resets` | POST | Public |
| iam | Splash / session guard | IAM | `/users/me/onboarding` | GET | Any |
| iam | Password change (required with the temporary one, and from the profile) | IAM | `/users/me/password-changes` | POST | Any |
| laboratory | Home, profile | Laboratory | `/laboratories/{lab}` | GET | Any |
| laboratory | Environment names in every list | Laboratory | `/laboratories/{lab}/environments` | GET | Any |
| laboratory | Product catalog (by environment) | Laboratory | `/laboratories/{lab}/environments/{env}/products` | GET | Any |
| laboratory | Staff names (who attended, signed or recorded) | Laboratory | `/laboratories/{lab}/staff` | GET | Any |
| equipment | Equipment | Equipment | `/laboratories/{lab}/equipments` | GET | Any |
| equipment | Equipment detail | Equipment | `/laboratories/{lab}/equipments/{id}` | GET | Any |
| equipment | Detail → maintenance | Equipment | `/laboratories/{lab}/environments/{env}/equipments/{id}/maintenance-records` | GET | Any |
| equipment | Detail → GMP parameters | Equipment | `/laboratories/{lab}/equipments/{id}/bpm-configs` | GET | Any |
| tracking | Monitoring, equipment, home | Tracking | `/laboratories/{lab}/environments/{env}/devices/{id}/telemetry-status` | GET | Any |
| tracking | Monitoring and history (environmental device) | Tracking | `/laboratories/{lab}/environments/{env}/telemetry-measurements?from&to` | GET | Any |
| tracking | Monitoring and history (container monitor) | Tracking | `/laboratories/{lab}/environments/{env}/container-monitors/{id}/telemetry-measurements?from&to` | GET | Any |
| tracking | Monitoring, home and alerts → current normal and critical ranges | Tracking | `/laboratories/{lab}/environments/{env}/devices/{id}/environmental-profile` | GET | Any |
| tracking | Monitoring → automatic actions of the container | Tracking | `/laboratories/{lab}/environments/{env}/container-monitors/{id}/actuation-events?from&to` | GET | Any |
| compliance | Alerts (all of each environment) | Compliance & Alerting | `/laboratories/{lab}/environments/{env}/deviation-alerts` | GET | Any |
| compliance | Alert detail | Compliance & Alerting | `/deviation-alerts/{id}` | GET | Any |
| compliance | Detail → acknowledge | Compliance & Alerting | `/deviation-alerts/{id}/acknowledgements` | POST | Operator, QA |
| compliance | Detail → resolve with notes | Compliance & Alerting | `/deviation-alerts/{id}/resolutions` | POST | Operator, QA |
| compliance | Equipment detail → compliance events | Compliance & Alerting | `/laboratories/{lab}/equipments/{id}/compliance-events` | GET | Any |
| compliance | Batch detail → compliance events | Compliance & Alerting | `/batches/{id}/compliance-events` | GET | Any |
| compliance | Bell (counter) | Compliance & Alerting | `/users/me/notifications/unread-count` | GET | Any |
| compliance | Notices | Compliance & Alerting | `/users/me/notifications?limit` | GET | Any |
| compliance | Notices → mark one or all as read | Compliance & Alerting | `/users/me/notifications/{id}/read-receipts`, `/users/me/notifications/read-receipts` | POST | Any |
| compliance | Notification preferences | Compliance & Alerting | `/users/me/notification-preferences` | GET, PUT | Any |
| batch | Batches of the laboratory | Product Batch | `/laboratories/{lab}/batches` | GET | Any |
| batch | Detail → traceability (raw materials, equipment, staff, container, signature) | Product Batch | `/laboratories/{lab}/environments/{env}/products/{p}/batches/{id}/traceability` | GET | Any |
| batch | Detail → release (digital signature) | Product Batch | `/laboratories/{lab}/environments/{env}/products/{p}/batches/{id}/releases` | POST | QA |
| batch | Detail → reject with a reason | Product Batch | `/laboratories/{lab}/environments/{env}/products/{p}/batches/{id}/rejections` | POST | QA |
| inventory | Raw materials (of each environment) | Inventory | `/laboratories/{lab}/environments/{env}/raw-materials` | GET | Any |
| inventory | Raw material detail | Inventory | `/laboratories/{lab}/environments/{env}/raw-materials/{id}` | GET | Any |
| inventory | Detail → received lots | Inventory | `/laboratories/{lab}/environments/{env}/raw-materials/{id}/batches` | GET | Any |
| inventory | Detail → movements | Inventory | `/laboratories/{lab}/environments/{env}/raw-materials/{id}/movements` | GET | Any |
| inventory | Detail → product batches that used it | Inventory | `/laboratories/{lab}/environments/{env}/raw-materials/{id}/usages` | GET | Any |
| reporting | Reports → summary of the period's measurements | Reporting & Audit | `/laboratories/{lab}/kpi-dashboards?from&to` | GET | Any |
| reporting | Reports and equipment → deviation indicators | Reporting & Audit | `/laboratories/{lab}/environments/{env}/deviation-trends?from&to` | GET | Any |
| reporting | Report history | Reporting & Audit | `/laboratories/{lab}/reports` | GET | Any |
| reporting | Equipment detail → audit | Reporting & Audit | `/laboratories/{lab}/equipments/{id}/audit-logs` | GET | Any |
| reporting | Batch detail → audit | Reporting & Audit | `/batches/{id}/audit-logs` | GET | Any |
| subscription | Subscription | Payments & Subscriptions | `/laboratories/{lab}/subscriptions` | GET | QA |
| subscription | Subscription → payments | Payments & Subscriptions | `/subscriptions/{id}/payments` | GET | QA |
| subscription | Subscription → plan limits | Payments & Subscriptions | `/subscription-plans` | GET | QA |
| profile | Profile, menu header | Profile | `/users/me/profile` | GET, PUT | Any |
| profile | Profile photo (JPG, PNG or WebP image of up to 2 MB in the body) | Profile | `/users/me/profile/photo` | GET, PUT, DELETE | Any |
| command_center | Home | (UI composition) | laboratory, environments, equipment, connection, batches, alerts, raw materials and, for QA, subscription | GET | Any |

## Endpoints the app does not use

| Endpoint | Reason |
|---|---|
| `POST /authentication/sign-up` | Sign-up is done in Web. |
| `PUT /users/me` (username and e-mail) | The access data is changed in Web. |
| Creating and changing the laboratory, environments, usages, staff, products, equipment, IoT devices, environmental profiles, GMP parameters, raw materials, raw material lots and their review or storage | Set up and recorded in Web. |
| `POST .../products/{p}/batches` and its consumptions, equipment, staff and container | Manufacturing is recorded in Web. |
| `POST .../telemetry-measurements`, `.../actuation-events`, `.../deviation-alerts` | Published by the Edge; the app never publishes telemetry. |
| `POST /deviation-alerts/{id}/email-notifications` | Resending the e-mail stays in Web. |
| `GET /laboratories/{lab}/staff/{id}/profile`, `.../audit-logs`, `POST .../deactivations` | Staff management in Web. |
| Report `POST`s and `GET /reports/{id}/content` | Reports are generated and downloaded in Web. |
| `POST /subscription-checkout-sessions`, `/subscriptions/{id}/cancellation-requests`, `/stripe/webhooks` | Payments and cancellation in Web. |
| Push (`TS77`, Firebase) | Pending: needs the Firebase project and the registration of the device in the backend. |
