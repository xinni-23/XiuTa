import 'package:flutter/material.dart';

Future<void> showDuplicateFacilityAlert(
  BuildContext context, {
  required String title,
  required String message,
}) => showDialog<void>(
  context: context,
  useRootNavigator: true,
  builder: (dialogContext) {
    final colors = Theme.of(dialogContext).colorScheme;
    return AlertDialog(
      alignment: Alignment.center,
      backgroundColor: colors.errorContainer,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      title: Row(
        children: [
          Icon(Icons.error_outline, color: colors.onErrorContainer),
          const SizedBox(width: 8),
          Expanded(
            child: FittedBox(
              alignment: Alignment.centerLeft,
              fit: BoxFit.scaleDown,
              child: Text(
                title,
                maxLines: 1,
                softWrap: false,
                style: TextStyle(color: colors.onErrorContainer),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Close alert',
            color: colors.onErrorContainer,
            icon: const Icon(Icons.close),
            onPressed: () => Navigator.of(dialogContext).pop(),
          ),
        ],
      ),
      content: Text(message, style: TextStyle(color: colors.onErrorContainer)),
    );
  },
);
