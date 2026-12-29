// lib/core/widgets/async_value_widget.dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class AsyncValueWidget<T> extends StatelessWidget {
  const AsyncValueWidget({
    super.key,
    required this.value,
    required this.builder,
    this.loadingIndicator,
    this.empty,
  });

  final AsyncValue<T> value;
  final Widget Function(T data) builder;
  final Widget? loadingIndicator;
  final Widget? empty;

  @override
  Widget build(BuildContext context) {
    return value.when(
      data: (data) {
        if (data is Iterable && data.isEmpty) {
          return empty ?? const SizedBox();
        }
        return builder(data);
      },
      loading: () => loadingIndicator ?? const Center(child: CircularProgressIndicator()),
      error: (error, stackTrace) => _ErrorState(message: error.toString()),
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.wifi_off, size: 48),
            const SizedBox(height: 16),
            Text(
              'Something went wrong',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}


