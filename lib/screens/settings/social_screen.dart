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
    final colors = Theme.of(context).colorScheme;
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
                  const SettingsSection('Other socials'),
                  Material(
                    color: colors.surfaceContainerLow,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: BorderSide(color: colors.outlineVariant),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: [
                        _SocialLink(
                          icon: FontAwesomeIcons.instagram,
                          title: 'Instagram',
                          subtitle: '@thekami.tech',
                          url: kInstagram,
                        ),
                        const Divider(height: 1, indent: 16, endIndent: 16),
                        _SocialLink(
                          icon: FontAwesomeIcons.facebook,
                          title: 'Facebook',
                          url: kFacebook,
                        ),
                        const Divider(height: 1, indent: 16, endIndent: 16),
                        _SocialLink(
                          icon: FontAwesomeIcons.linkedinIn,
                          title: 'LinkedIn',
                          url: kLinkedIn,
                        ),
                      ],
                    ),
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
  const _SocialLink({
    required this.icon,
    required this.title,
    required this.url,
    this.subtitle,
  });

  final FaIconData icon;
  final String title;
  final String url;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurfaceVariant;
    return ListTile(
      leading: FaIcon(icon, size: 20, color: color),
      title: Text(title),
      subtitle: subtitle == null ? null : Text(subtitle!),
      trailing: Icon(Icons.arrow_outward_rounded, size: 18, color: color),
      onTap: () => openLink(context, url),
    );
  }
}
