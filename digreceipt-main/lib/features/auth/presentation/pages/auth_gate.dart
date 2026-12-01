import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../receipt/presentation/pages/home_page.dart';
import '../../services/auth_service.dart';
import '../../services/demo_session.dart';
import 'sign_in_page.dart';

class AuthGate extends ConsumerWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Demo hesabı Firebase'e hiç bakmadan doğrudan ana sayfayı açar.
    if (ref.watch(demoSessionProvider)) return const HomePage();

    final authState = ref.watch(authStateProvider);
    return authState.when(
      loading:
          () => const Scaffold(
            backgroundColor: AppColors.primary,
            body: Center(
              child: CircularProgressIndicator(color: AppColors.accent),
            ),
          ),
      error: (error, stackTrace) => SignInPage(configurationError: error),
      data: (user) => user == null ? const SignInPage() : const HomePage(),
    );
  }
}
