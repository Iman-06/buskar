// lib/features/auth/presentation/screens/login_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:bus_kar/core/providers/app_startup_provider.dart';
import 'package:bus_kar/core/widgets/buskar_logo.dart';
import 'package:bus_kar/core/widgets/form_validators.dart';
import 'package:bus_kar/core/widgets/snackbar_helpers.dart';
import 'package:dio/dio.dart';
import 'package:bus_kar/core/widgets/ui_constants.dart';
import 'package:bus_kar/core/widgets/viewport_padding.dart';
import 'package:bus_kar/features/auth/presentation/screens/register_screen.dart';
import 'package:bus_kar/features/home/presentation/screens/home_shell.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  static const routeName = 'login';
  static const routePath = '/login';

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController(text: 'test@example.com');
  final _passwordController = TextEditingController(text: 'password123');
  bool _isSubmitting = false;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _handleSubmit() async {
    final notifier = ref.read(appStartupProvider.notifier);
    if (!_formKey.currentState!.validate()) {
      return;
    }
    setState(() => _isSubmitting = true);
    try {
      await notifier.logIn(
        email: _emailController.text.trim(),
        password: _passwordController.text,
      );
      if (!mounted) return;
      context.go(HomeShell.routesPath);
      showInfoSnackBar(context, message: 'Welcome back!');
    } catch (error) {
      String errorMessage = 'Login failed. Please try again.';
      if (error is DioException) {
        // Extract user-friendly error message from backend
        final responseData = error.response?.data;
        if (responseData is Map && responseData.containsKey('detail')) {
          errorMessage = responseData['detail'].toString();
        } else {
          errorMessage = error.message ?? 'Login failed. Please try again.';
        }
      } else {
        errorMessage = error.toString();
      }
      showErrorSnackBar(context, message: errorMessage);
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: ViewportPadding(
        child: SafeArea(
          child: SingleChildScrollView(
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 48),
                  const Center(child: BusKarLogo(size: 92)),
                  const SizedBox(height: 32),
                  Text(
                    'Good Evening 🌙',
                    style: theme.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Plan and track Lahore transit with confidence.',
                    style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: 32),
                  TextFormField(
                    controller: _emailController,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(
                      labelText: 'Email',
                      prefixIcon: Icon(Icons.email_outlined),
                    ),
                    validator: FormValidators.email,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _passwordController,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'Password',
                      prefixIcon: Icon(Icons.lock_outline),
                    ),
                    validator: FormValidators.password,
                  ),
                  const SizedBox(height: 12),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: () {
                        showInfoSnackBar(context, message: 'Password recovery will be added soon.');
                      },
                      child: const Text('Forgot password?'),
                    ),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: _isSubmitting ? null : _handleSubmit,
                      child: _isSubmitting
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Log in'),
                    ),
                  ),
                  const SizedBox(height: 24),
                  Center(
                    child: TextButton.icon(
                      onPressed: _isSubmitting
                          ? null
                          : () => context.go(RegisterScreen.routePath),
                      icon: const Icon(Icons.person_add_alt),
                      label: const Text("Create a BusKar account"),
                    ),
                  ),
                  const SizedBox(height: kSectionSpacing),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}


