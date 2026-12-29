// lib/core/widgets/snackbar_helpers.dart
import 'package:flutter/material.dart';

void showErrorSnackBar(BuildContext context, {required String message}) {
  _showSnackBar(
    context,
    message: message,
    backgroundColor: Theme.of(context).colorScheme.error,
    icon: Icons.error_outline,
  );
}

void showInfoSnackBar(BuildContext context, {required String message}) {
  _showSnackBar(
    context,
    message: message,
    backgroundColor: Theme.of(context).colorScheme.primary,
    icon: Icons.info_outline,
  );
}

void _showSnackBar(
  BuildContext context, {
  required String message,
  required Color backgroundColor,
  required IconData icon,
}) {
  final scaffoldMessenger = ScaffoldMessenger.of(context);
  scaffoldMessenger.hideCurrentSnackBar();
  scaffoldMessenger.showSnackBar(
    SnackBar(
      behavior: SnackBarBehavior.floating,
      backgroundColor: backgroundColor,
      content: Row(
        children: [
          Icon(icon, color: Theme.of(context).colorScheme.onPrimary),
          const SizedBox(width: 12),
          Expanded(child: Text(message)),
        ],
      ),
    ),
  );
}


