import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../config/routes.dart';
import '../../../config/theme/app_colors.dart';
import '../../../shared/widgets/cc_buttons.dart';
import '../../game/state/game_providers.dart';
import '../state/matchmaking_provider.dart';

/// Keeps the quick-match search in view wherever the player goes. Sits above
/// the router in [MaterialApp]'s builder Stack so it survives navigation, and
/// never navigates by itself: the player may be mid-hand in another game.
class MatchmakingOverlayHost extends ConsumerStatefulWidget {
  const MatchmakingOverlayHost({super.key});

  @override
  ConsumerState<MatchmakingOverlayHost> createState() =>
      _MatchmakingOverlayHostState();
}

class _MatchmakingOverlayHostState
    extends ConsumerState<MatchmakingOverlayHost> {
  /// Tab roots have a navigation bar along the bottom for the chip to clear.
  static const _tabRoots = {'/', '/me', '/settings'};
  static const _navBarHeight = 52.0;

  GoRouter? _router;
  String _location = '/';

  @override
  void initState() {
    super.initState();
    // The router is rebuilt when auth changes.
    ref.listenManual(routerProvider, (_, router) {
      _router?.routerDelegate.removeListener(_onRouteChanged);
      _router = router..routerDelegate.addListener(_onRouteChanged);
      _onRouteChanged();
    }, fireImmediately: true);
    ref.listenManual(matchmakingProvider, (_, _) => _acknowledgeOpenGame());
  }

  @override
  void dispose() {
    _router?.routerDelegate.removeListener(_onRouteChanged);
    super.dispose();
  }

  void _onRouteChanged() {
    final matches = _router!.routerDelegate.currentConfiguration;
    final location = matches.isEmpty ? '/' : matches.last.matchedLocation;
    // The router can notify while the tree is building.
    scheduleMicrotask(() {
      if (!mounted || location == _location) return;
      setState(() => _location = location);
      _acknowledgeOpenGame();
    });
  }

  /// Being on a game's screen means it needs no announcing, whether that was
  /// from Join, a push, or the home screen.
  void _acknowledgeOpenGame() {
    if (!_location.startsWith('/game/')) return;
    final gameId = _location.substring('/game/'.length);
    if (isLocalGame(gameId)) return;
    scheduleMicrotask(() {
      if (mounted) ref.read(matchmakingProvider.notifier).gameOpened(gameId);
    });
  }

  Future<void> _searchAgain() async {
    try {
      final match = await ref.read(matchmakingProvider.notifier).start();
      // The player just asked for a game, so there's nothing to interrupt.
      if (match.status == MatchmakingStatus.found) _join(match.gameId!);
    } catch (e) {
      // The banner stays up, so they can try again.
      debugPrint('[Matchmaking] Search again failed: $e');
    }
  }

  void _join(String gameId) {
    ref.read(matchmakingProvider.notifier).gameOpened(gameId);
    _router?.go('/game/$gameId');
  }

  @override
  Widget build(BuildContext context) {
    final match = ref.watch(matchmakingProvider);
    final notifier = ref.read(matchmakingProvider.notifier);

    if (match.status == MatchmakingStatus.idle ||
        // The waiting screen is the full-size view of the same thing.
        _location == '/lobby/${match.lobbyId}' ||
        _location == '/game/${match.gameId}') {
      return const SizedBox.shrink();
    }

    final inGame = _location.startsWith('/game/');
    final searching = match.status == MatchmakingStatus.searching;
    final media = MediaQuery.of(context);
    final bottom =
        media.viewInsets.bottom +
        media.padding.bottom +
        (_tabRoots.contains(_location) ? _navBarHeight : 0) +
        8;

    // In a game, the bottom of the screen is the player's hand. The chip only
    // covers their name bar, but a banner would cover the cards.
    final atTop = inGame && !searching;

    return Positioned(
      left: 16,
      right: 16,
      top: atTop ? media.padding.top + 8 : null,
      bottom: atTop ? null : bottom,
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: switch (match.status) {
            MatchmakingStatus.searching => _SearchingChip(
              startedAt: match.startedAt ?? DateTime.now(),
              onTap: () => _router?.push('/lobby/${match.lobbyId}'),
              onCancel: notifier.cancel,
            ),
            MatchmakingStatus.found => _Banner(
              title: match.opponentName == null
                  ? 'Match found'
                  : 'Match found — ${match.opponentName}',
              detail: 'Your game has started.',
              action: 'Join',
              onAction: () => _join(match.gameId!),
              onDismiss: notifier.clear,
            ),
            _ => _Banner(
              title: 'Search expired',
              detail: 'No opponent turned up in time.',
              action: 'Search again',
              onAction: _searchAgain,
              onDismiss: notifier.clear,
            ),
          },
        ),
      ),
    );
  }
}

class _Surface extends StatelessWidget {
  final Widget child;

  const _Surface({required this.child});

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final radius = BorderRadius.circular(12);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: const [
          BoxShadow(
            color: Color(0x66000000),
            blurRadius: 18,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Material(
        color: colors.surfaceChrome,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(color: colors.borderStrong),
        ),
        child: child,
      ),
    );
  }
}

class _CloseButton extends StatelessWidget {
  final String label;
  final VoidCallback onPressed;

  const _CloseButton({required this.label, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    // Not an IconButton with a tooltip: there is no Overlay above the router.
    return Semantics(
      button: true,
      label: label,
      child: InkWell(
        onTap: onPressed,
        child: SizedBox(
          width: 44,
          height: 44,
          child: Icon(
            Icons.close,
            size: 18,
            color: context.appColors.textTertiary,
          ),
        ),
      ),
    );
  }
}

class _SearchingChip extends StatefulWidget {
  final DateTime startedAt;
  final VoidCallback onTap;
  final VoidCallback onCancel;

  const _SearchingChip({
    required this.startedAt,
    required this.onTap,
    required this.onCancel,
  });

  @override
  State<_SearchingChip> createState() => _SearchingChipState();
}

class _SearchingChipState extends State<_SearchingChip> {
  late final Timer _ticker = Timer.periodic(
    const Duration(seconds: 1),
    (_) => setState(() {}),
  );

  @override
  void initState() {
    super.initState();
    _ticker;
  }

  @override
  void dispose() {
    _ticker.cancel();
    super.dispose();
  }

  String get _elapsed {
    final elapsed = DateTime.now().difference(widget.startedAt);
    // A restored search is timed from the server's clock, which may be ahead.
    final seconds = elapsed.isNegative ? 0 : elapsed.inSeconds;
    return '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return _Surface(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: InkWell(
              onTap: widget.onTap,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 4, 12),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 13,
                      height: 13,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: colors.textTertiary,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Text(
                        'Finding a game · $_elapsed',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: colors.textPrimary,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          _CloseButton(label: 'Cancel search', onPressed: widget.onCancel),
        ],
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  final String title;
  final String detail;
  final String action;
  final VoidCallback onAction;
  final VoidCallback onDismiss;

  const _Banner({
    required this.title,
    required this.detail,
    required this.action,
    required this.onAction,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return _Surface(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 4, 10),
        child: Row(
          children: [
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: colors.textPrimary,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    detail,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: colors.textSecondary, fontSize: 12),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            CcSecondaryButton(
              label: action,
              height: 36,
              fontSize: 13,
              onPressed: onAction,
            ),
            _CloseButton(label: 'Dismiss', onPressed: onDismiss),
          ],
        ),
      ),
    );
  }
}
