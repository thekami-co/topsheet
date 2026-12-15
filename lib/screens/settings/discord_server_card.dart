import 'package:flutter/material.dart';
import 'package:flutter/widget_previews.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:intl/intl.dart';

import '../../services/discord_server_service.dart';

class DiscordServerCard extends StatelessWidget {
  const DiscordServerCard({super.key, this.stats, required this.onJoin});

  /// Null while loading; a snapshot may also contain only some of the fields.
  final DiscordServerStats? stats;
  final VoidCallback onJoin;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    const joinGreen = Color(0xFF146B46);
    final onlineGreen = dark ? const Color(0xFF6EE7A9) : joinGreen;
    final icon = stats?.icon;
    final countFormat = NumberFormat.decimalPattern();

    Widget fallbackIcon() => Center(
      child: FaIcon(FontAwesomeIcons.discord, color: colors.primary, size: 28),
    );

    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: SizedBox.square(
                dimension: 64,
                child: ColoredBox(
                  color: colors.surfaceContainerHighest,
                  child: icon == null
                      ? fallbackIcon()
                      : Image.network(
                          icon.toString(),
                          fit: BoxFit.cover,
                          frameBuilder: (
                            _,
                            child,
                            frame,
                            wasSynchronouslyLoaded,
                          ) => frame == null ? fallbackIcon() : child,
                          errorBuilder: (_, error, stackTrace) =>
                              fallbackIcon(),
                        ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              stats?.name ?? 'TheKami',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 20,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                _ServerCount(
                  icon: Icon(
                    Icons.people_outline_rounded,
                    size: 19,
                    color: colors.onSurfaceVariant,
                  ),
                  count: stats?.members,
                  label: 'members',
                  format: countFormat,
                ),
                _ServerCount(
                  icon: Icon(
                    Icons.circle,
                    size: 8,
                    color: stats?.online == null || stats?.online == 0
                        ? colors.onSurfaceVariant
                        : onlineGreen,
                  ),
                  count: stats?.online,
                  label: 'online',
                  format: countFormat,
                ),
              ],
            ),
            if (stats?.members == null && stats?.online == null) ...[
              const SizedBox(height: 8),
              Text(
                stats == null
                    ? 'Loading server stats…'
                    : 'Live stats unavailable',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                icon: const Icon(Icons.arrow_outward_rounded, size: 18),
                label: const Text('Join Server'),
                onPressed: onJoin,
                style: FilledButton.styleFrom(
                  backgroundColor: joinGreen,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ServerCount extends StatelessWidget {
  const _ServerCount({
    required this.icon,
    required this.count,
    required this.label,
    required this.format,
  });

  final Widget icon;
  final int? count;
  final String label;
  final NumberFormat format;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final value = count;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        icon,
        const SizedBox(width: 8),
        Flexible(
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: value == null ? '—' : format.format(value),
                  style: TextStyle(
                    color: theme.colorScheme.onSurface,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                TextSpan(text: ' $label'),
              ],
            ),
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }
}

@Preview(name: 'Discord server card', size: Size(360, 300))
Widget discordServerCardPreview() => Center(
  child: DiscordServerCard(
    stats: const DiscordServerStats(name: 'TheKami', members: 122, online: 9),
    onJoin: () {},
  ),
);
