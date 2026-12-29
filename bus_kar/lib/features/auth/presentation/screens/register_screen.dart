// lib/features/auth/presentation/screens/register_screen.dart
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
import 'package:bus_kar/data/services/auth_service.dart';
import 'package:bus_kar/features/auth/presentation/screens/login_screen.dart';
import 'package:bus_kar/features/home/presentation/screens/home_shell.dart';

class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  static const routeName = 'register';
  static const routePath = '/register';

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isSubmitting = false;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _handleSubmit() async {
    if (!_formKey.currentState!.validate()) return;

    final authService = ref.read(authServiceProvider);
    final startup = ref.read(appStartupProvider.notifier);

    setState(() => _isSubmitting = true);
    try {
      await authService.register(
        name: _nameController.text.trim(),
        email: _emailController.text.trim(),
        password: _passwordController.text,
      );
      await startup.logIn(email: _emailController.text.trim(), password: _passwordController.text);
      if (!mounted) return;
      context.go(HomeShell.routesPath);
      showInfoSnackBar(context, message: 'Welcome to BusKar!');
    } catch (error) {
      String errorMessage = 'Registration failed. Please try again.';
      if (error is DioException) {
        // Extract user-friendly error message from backend
        final responseData = error.response?.data;
        if (responseData is Map && responseData.containsKey('detail')) {
          errorMessage = responseData['detail'].toString();
        } else {
          errorMessage = error.message ?? 'Registration failed. Please try again.';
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
                  const Center(child: BusKarLogo(size: 88)),
                  const SizedBox(height: 32),
                  Text(
                    'Create your account',
                    style: theme.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Save favourite routes and sync journeys across devices.',
                    style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: 32),
                  TextFormField(
                    controller: _nameController,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(
                      labelText: 'Full name',
                      prefixIcon: Icon(Icons.badge_outlined),
                    ),
                    validator: FormValidators.requiredField,
                  ),
                  const SizedBox(height: 16),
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
                      helperText: 'Minimum 8 characters with a mix of letters and numbers.',
                    ),
                    validator: FormValidators.password,
                  ),
                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: _isSubmitting ? null : _handleSubmit,
                      child: _isSubmitting
                          ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Text('Create account'),
                    ),
                  ),
                  const SizedBox(height: 24),
                  Center(
                    child: TextButton(
                      onPressed: _isSubmitting ? null : () => context.go(LoginScreen.routePath),
                      child: const Text('Already have an account? Log in'),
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


