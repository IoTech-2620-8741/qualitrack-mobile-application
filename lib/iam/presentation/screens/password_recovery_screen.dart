import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../common/domain/failure.dart';
import '../../../common/presentation/i18n/app_localizations.dart';
import '../../../common/presentation/theme/app_colors.dart';
import '../../../common/presentation/theme/app_spacing.dart';
import '../../../common/presentation/widgets/failure_message.dart';
import '../../../common/presentation/widgets/layout_widgets.dart';
import '../../domain/logic/password_policy.dart';
import '../bloc/password_recovery_bloc.dart';

/// Recovers a forgotten password with the same public endpoints as QualiTrack
/// Web: step 1 asks for the username or e-mail and sends a code, step 2 sets
/// the new password with that code. The notice of step 2 is neutral, since
/// IAM answers the same whether the account exists or has an e-mail.
class PasswordRecoveryScreen extends StatefulWidget {
  const PasswordRecoveryScreen({super.key});

  @override
  State<PasswordRecoveryScreen> createState() => _PasswordRecoveryScreenState();
}

class _PasswordRecoveryScreenState extends State<PasswordRecoveryScreen> {
  final _formKey = GlobalKey<FormState>();
  final _account = TextEditingController();
  final _code = TextEditingController();
  final _password = TextEditingController();
  bool _obscure = true;

  @override
  void dispose() {
    _account.dispose();
    _code.dispose();
    _password.dispose();
    super.dispose();
  }

  void _submit(PasswordRecoveryStep step) {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final bloc = context.read<PasswordRecoveryBloc>();
    if (step == PasswordRecoveryStep.request) {
      bloc.add(PasswordRecoveryRequested(account: _account.text));
    } else {
      bloc.add(PasswordResetSubmitted(code: _code.text, newPassword: _password.text));
    }
  }

  @override
  Widget build(BuildContext context) {
    final i18n = context.i18n;
    final theme = Theme.of(context);
    return BlocConsumer<PasswordRecoveryBloc, PasswordRecoveryState>(
      listenWhen: (previous, current) => previous.step != current.step,
      listener: (context, state) {
        if (state.step != PasswordRecoveryStep.done) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(i18n.passwordResetDone)));
        context.go('/sign-in');
      },
      builder: (context, state) {
        final reset = state.step != PasswordRecoveryStep.request;
        final failure = state.failure;
        final form = Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(i18n.recoveryStep(reset ? 2 : 1), style: theme.textTheme.labelLarge),
              const SizedBox(height: AppSpacing.md),
              if (failure != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.lg),
                  child: InfoCard(
                    color: AppColors.critical.withValues(alpha: 0.06),
                    borderColor: AppColors.critical.withValues(alpha: 0.4),
                    child: Text(
                      // A wrong, expired or revoked code, or an unknown account, all read the same.
                      reset && failure is BadRequestFailure ? i18n.recoveryCodeRejected : failureMessage(context, failure),
                      style: const TextStyle(color: AppColors.critical),
                    ),
                  ),
                ),
              if (!reset) ...[
                Text(i18n.recoveryAccount, style: theme.textTheme.titleSmall),
                const SizedBox(height: AppSpacing.xs),
                TextFormField(
                  key: const Key('recovery.account'),
                  controller: _account,
                  enabled: !state.submitting,
                  autofillHints: const [AutofillHints.username, AutofillHints.email],
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.done,
                  onFieldSubmitted: (_) => _submit(state.step),
                  decoration: const InputDecoration(prefixIcon: Icon(Icons.person_outline)),
                  validator: (value) => (value == null || value.trim().isEmpty) ? i18n.usernameRequired : null,
                ),
              ] else ...[
                Text(i18n.recoveryCodeSent(state.account, state.codeValidityMinutes)),
                const SizedBox(height: AppSpacing.lg),
                Text(i18n.recoveryCode, style: theme.textTheme.titleSmall),
                const SizedBox(height: AppSpacing.xs),
                TextFormField(
                  key: const Key('recovery.code'),
                  controller: _code,
                  enabled: !state.submitting,
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  autofillHints: const [AutofillHints.oneTimeCode],
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(prefixIcon: Icon(Icons.pin_outlined)),
                  validator: (value) => (value ?? '').length == 6 ? null : i18n.recoveryCodeInvalid,
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(i18n.newPassword, style: theme.textTheme.titleSmall),
                const SizedBox(height: AppSpacing.xs),
                TextFormField(
                  key: const Key('recovery.newPassword'),
                  controller: _password,
                  enabled: !state.submitting,
                  obscureText: _obscure,
                  autofillHints: const [AutofillHints.newPassword],
                  textInputAction: TextInputAction.done,
                  onFieldSubmitted: (_) => _submit(state.step),
                  decoration: InputDecoration(
                    helperText: i18n.passwordPolicyHint,
                    helperMaxLines: 2,
                    prefixIcon: const Icon(Icons.lock_outline),
                    suffixIcon: IconButton(
                      tooltip: _obscure ? i18n.showPassword : i18n.hidePassword,
                      icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                      onPressed: () => setState(() => _obscure = !_obscure),
                    ),
                  ),
                  validator: (value) {
                    if (value == null || value.isEmpty) return i18n.passwordRequired;
                    return PasswordPolicy.isSatisfiedBy(value) ? null : i18n.passwordPolicyHint;
                  },
                ),
              ],
              const SizedBox(height: AppSpacing.xl),
              FilledButton(
                key: Key(reset ? 'recovery.reset' : 'recovery.send'),
                onPressed: state.submitting ? null : () => _submit(state.step),
                child: state.submitting
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white),
                      )
                    : Text(reset ? i18n.resetPassword : i18n.sendRecoveryCode),
              ),
              const SizedBox(height: AppSpacing.sm),
              TextButton(
                onPressed: state.submitting ? null : () => context.go('/sign-in'),
                child: Text(i18n.backToSignIn),
              ),
            ],
          ),
        );
        return Scaffold(
          appBar: AppBar(title: Text(i18n.passwordRecoveryTitle)),
          body: SafeArea(
            child: SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.all(AppSpacing.xl),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: AutofillGroup(child: form),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
