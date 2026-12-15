import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/recall_store.dart';
import '../../services/update/play_update_client.dart';
import '../../services/update/update_models.dart';
import '../../services/update/update_service.dart';
import 'update_dialog.dart';

/// Hosts the update check below the app's Navigator, so it can show a dialog
/// or snackbar without blocking startup.
class UpdatePrompt extends StatefulWidget {
  const UpdatePrompt({super.key, required this.child});

  final Widget child;

  @override
  State<UpdatePrompt> createState() => _UpdatePromptState();
}

class _UpdatePromptState extends State<UpdatePrompt>
    with WidgetsBindingObserver {
  bool _checkInFlight = false;
  bool _dialogOpen = false;
  bool _restartPromptShown = false;
  StreamSubscription<void>? _downloadSubscription;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _downloadSubscription = MethodChannelPlayUpdateClient.downloadEvents.listen(
      (_) => _showRestartPrompt(),
    );
    // Run after the first frame: the UI is visible first, the update check
    // never delays startup.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkPlayDownload();
      _maybeCheck();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _downloadSubscription?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    _checkPlayDownload();
    _maybeCheck();
  }

  Future<void> _maybeCheck() async {
    if (_checkInFlight || _dialogOpen || !mounted) return;
    _checkInFlight = true;
    try {
      // Never interrupt first-run onboarding with an update dialog.
      if (!await RecallStore.instance.onboardingComplete()) return;
      if (!mounted) return;

      final update = await UpdateService.instance.check();
      if (update == null || !mounted || _dialogOpen) return;
      if (UpdateService.instance.wasPrompted(update)) return;

      UpdateService.instance.markPrompted(update);
      _dialogOpen = true;
      final choice = await showUpdateDialog(context, update);
      if (!mounted) return;

      if (choice == UpdateDialogChoice.updateNow) {
        final started = await UpdateService.instance.openUpdate(update);
        if (!mounted) return;
        if (!started) {
          _snack("Couldn't start the update. Please try again.");
        } else if (update.channel == UpdateChannel.playStore) {
          _snack('Update started. You can keep using TopSheet.');
        }
      } else {
        // Back/outside dismissal counts as Ignore so the same version is not
        // shown again on the next launch.
        await UpdateService.instance.ignore(update);
      }
    } finally {
      _dialogOpen = false;
      _checkInFlight = false;
    }
  }

  Future<void> _checkPlayDownload() async {
    if (_restartPromptShown || !mounted) return;
    final ready = await UpdateService.instance.playUpdateReady();
    if (ready) _showRestartPrompt();
  }

  void _showRestartPrompt() {
    if (_restartPromptShown || !mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    _restartPromptShown = true;
    final prompt = messenger.showSnackBar(
      SnackBar(
        content: const Text('Update downloaded. Restart to finish installing.'),
        action: SnackBarAction(
          label: 'Restart',
          onPressed: () async {
            if (!await UpdateService.instance.completePlayUpdate() && mounted) {
              _snack("Couldn't finish installing the update. Try again.");
            }
          },
        ),
      ),
    );
    prompt.closed.then((_) => _restartPromptShown = false);
  }

  void _snack(String message) {
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
