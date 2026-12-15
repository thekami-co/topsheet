import 'dart:async';

import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';

import '../../services/discord_server_service.dart';
import 'discord_server_card.dart';
import 'links.dart';
import 'settings_widgets.dart';

class SocialScreen extends StatefulWidget {
  const SocialScreen({super.key});

  @override
  State<SocialScreen> createState() => _SocialScreenState();
}

class _SocialScreenState extends State<SocialScreen>
    with WidgetsBindingObserver {
  final _discord = DiscordServerService();
  DiscordServerStats? _stats;
  Timer? _timer;
  bool _refreshing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _startRefreshing();
  }

  void _startRefreshing() {
    _timer?.cancel();
    unawaited(_refreshStats());
    _timer = Timer.periodic(
      const Duration(seconds: 45),
      (_) => unawaited(_refreshStats()),
    );
  }

  Future<void> _refreshStats() async {
    if (_refreshing || !mounted) return;
    _refreshing = true;
    try {
      final stats = await _discord.fetch();
      if (mounted) setState(() => _stats = stats);
    } finally {
      _refreshing = false;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _startRefreshing();
    } else {
      _timer?.cancel();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _discord.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SettingsPage(
      title: 'Social',
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DiscordServerCard(
                    stats: _stats,
                    onJoin: () => openLink(context, kDiscord),
                  ),
                  const SizedBox(height: 16),
                  const Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 12,
                    runSpacing: 8,
                    children: [
                      _SocialLink(
                        FontAwesomeIcons.instagram,
                        'Instagram',
                        kInstagram,
                      ),
                      _SocialLink(
                        FontAwesomeIcons.facebook,
                        'Facebook',
                        kFacebook,
                      ),
                      _SocialLink(
                        FontAwesomeIcons.linkedinIn,
                        'LinkedIn',
                        kLinkedIn,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _SocialLink extends StatelessWidget {
  const _SocialLink(this.icon, this.title, this.url);

  final FaIconData icon;
  final String title;
  final String url;

  @override
  Widget build(BuildContext context) {
    return IconButton.outlined(
      icon: FaIcon(icon, size: 22),
      tooltip: title,
      onPressed: () => openLink(context, url),
    );
  }
}
