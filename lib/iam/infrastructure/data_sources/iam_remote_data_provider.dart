import '../../../common/infrastructure/http/api_client.dart';
import '../../../common/infrastructure/http/json_utils.dart';
import '../models/authenticated_user_model.dart';
import '../models/onboarding_state_model.dart';

/// Talks to the authentication and onboarding endpoints of the QualiTrack REST API.
class IamRemoteDataProvider {
  const IamRemoteDataProvider(this._client);

  final ApiClient _client;

  Future<AuthenticatedUserModel> signIn(String username, String password) async {
    final data = await _client.post(
      '/authentication/sign-in',
      body: {'username': username, 'password': password},
      authenticated: false,
    );
    return AuthenticatedUserModel.fromJson(Json.asMap(data));
  }

  Future<OnboardingStateModel> getOnboarding() async {
    final data = await _client.get('/users/me/onboarding');
    return OnboardingStateModel.fromJson(Json.asMap(data));
  }

  Future<void> changePassword(String currentPassword, String newPassword) => _client.post(
    '/users/me/password-changes',
    body: {'currentPassword': currentPassword, 'newPassword': newPassword},
  );

  /// Asks IAM to e-mail a recovery code to the account. IAM answers the same
  /// whether the account exists or not; returns how long the code is valid.
  Future<int> requestPasswordRecovery(String account) async {
    final data = await _client.post(
      '/authentication/password-recovery-requests',
      body: {'account': account.trim()},
      authenticated: false,
    );
    return Json.requireInt(Json.asMap(data), 'codeValidityMinutes');
  }

  /// Replaces the password with the e-mailed code; returns the username.
  Future<String> resetPassword(String account, String code, String newPassword) async {
    final data = await _client.post(
      '/authentication/password-resets',
      body: {'account': account.trim(), 'code': code, 'newPassword': newPassword},
      authenticated: false,
    );
    return Json.requireString(Json.asMap(data), 'username');
  }
}
