import 'package:flutter/material.dart';

import '../../services/update/update_models.dart';

enum UpdateDialogChoice { updateNow, ignore }

/// Shows the update notification. Returns null when the user dismisses the
/// dialog with back/outside tap; callers treat that as "ignore".
Future<UpdateDialogChoice?> showUpdateDialog(
  BuildContext context,
  AvailableUpdate update,
) {
  return showDialog<UpdateDialogChoice>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('New Update Available'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'TopSheet has a newer version available. Updating is '
                'recommended to get the latest improvements and fixes.',
              ),
              const SizedBox(height: 16),
              _VersionRow(
                label: 'Current version',
                value: update.currentVersionLabel,
              ),
              const SizedBox(height: 4),
              _VersionRow(
                label: 'New version',
                value: update.channel == UpdateChannel.github
                    ? update.newVersionLabel
                    : 'Available on Google Play',
              ),
              if (update.hasNotes) ...[
                const SizedBox(height: 16),
                Text("What's new", style: Theme.of(ctx).textTheme.titleSmall),
                const SizedBox(height: 4),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 180),
                  child: SingleChildScrollView(
                    child: Text(
                      update.notes.trim(),
                      style: Theme.of(ctx).textTheme.bodyMedium?.copyWith(
                        color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                        height: 1.45,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(UpdateDialogChoice.ignore),
          child: const Text('Ignore'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(UpdateDialogChoice.updateNow),
          child: const Text('Update Now'),
        ),
      ],
    ),
  );
}

class _VersionRow extends StatelessWidget {
  const _VersionRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '$label: ',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}
