import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../common/domain/failure.dart';
import '../../application/iam_facade_service.dart';

sealed class PasswordRecoveryEvent extends Equatable {
  const PasswordRecoveryEvent();
}

/// Asks for a recovery code for a username or e-mail.
final class PasswordRecoveryRequested extends PasswordRecoveryEvent {
  const PasswordRecoveryRequested({required this.account});

  final String account;

  @override
  List<Object?> get props => [account];
}

/// Sets the new password with the e-mailed code.
final class PasswordResetSubmitted extends PasswordRecoveryEvent {
  const PasswordResetSubmitted({required this.code, required this.newPassword});

  final String code;
  final String newPassword;

  @override
  List<Object?> get props => [code, newPassword];
}

/// Ask for the code, then set the new password with it.
enum PasswordRecoveryStep { request, reset, done }

final class PasswordRecoveryState extends Equatable {
  const PasswordRecoveryState({
    this.step = PasswordRecoveryStep.request,
    this.submitting = false,
    this.account = '',
    this.codeValidityMinutes = 0,
    this.failure,
  });

  final PasswordRecoveryStep step;
  final bool submitting;
  final String account;
  final int codeValidityMinutes;

  /// Why the last request of this step failed; the step stays the same.
  final Failure? failure;

  @override
  List<Object?> get props => [step, submitting, account, codeValidityMinutes, failure];
}

class PasswordRecoveryBloc extends Bloc<PasswordRecoveryEvent, PasswordRecoveryState> {
  PasswordRecoveryBloc({required IamFacadeService iamService})
    : _iamService = iamService,
      super(const PasswordRecoveryState()) {
    on<PasswordRecoveryRequested>(_onRequested);
    on<PasswordResetSubmitted>(_onReset);
  }

  final IamFacadeService _iamService;

  Future<void> _onRequested(PasswordRecoveryRequested event, Emitter<PasswordRecoveryState> emit) async {
    if (state.submitting) return;
    final account = event.account.trim();
    emit(PasswordRecoveryState(submitting: true, account: account));
    try {
      final minutes = await _iamService.requestPasswordRecovery(account: account);
      emit(PasswordRecoveryState(step: PasswordRecoveryStep.reset, account: account, codeValidityMinutes: minutes));
    } catch (error) {
      emit(PasswordRecoveryState(account: account, failure: Failure.from(error)));
    }
  }

  Future<void> _onReset(PasswordResetSubmitted event, Emitter<PasswordRecoveryState> emit) async {
    if (state.submitting) return;
    final account = state.account;
    final minutes = state.codeValidityMinutes;
    PasswordRecoveryState at(PasswordRecoveryStep step, {bool submitting = false, Failure? failure}) =>
        PasswordRecoveryState(
          step: step,
          submitting: submitting,
          account: account,
          codeValidityMinutes: minutes,
          failure: failure,
        );
    emit(at(PasswordRecoveryStep.reset, submitting: true));
    try {
      await _iamService.resetPassword(account: account, code: event.code, newPassword: event.newPassword);
      emit(at(PasswordRecoveryStep.done));
    } catch (error) {
      emit(at(PasswordRecoveryStep.reset, failure: Failure.from(error)));
    }
  }
}
