import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../utils/constants.dart';
import '../utils/helpers.dart';

/// Desktop-style application frame: a full-height icon rail on the left, a
/// top bar and workspace on the right, plus optional docked panels and a
/// persistent player bar along the bottom of the workspace.
class DesktopShell extends StatelessWidget {
  final Widget navigationRail;
  final Widget topBar;
  final Widget content;
  final Widget? playerBar;
  final Widget? dock;

  const DesktopShell({
    super.key,
    required this.navigationRail,
    required this.topBar,
    required this.content,
    this.playerBar,
    this.dock,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return ColoredBox(
      color: theme.colorScheme.surface,
      child: SafeArea(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            navigationRail,
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  topBar,
                  Expanded(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: ClipRect(child: content)),
                        ?dock,
                      ],
                    ),
                  ),
                  ?playerBar,
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Full-height, icon-only navigation rail. The icon group is vertically
/// centred; labels are exposed through tooltips and semantics only.
class DesktopNavigationRail extends StatelessWidget {
  final int selectedIndex;
  final List<(IconData, String)> entries;
  final ValueChanged<int> onSelected;
  final Duration duration;
  final Curve curve;

  const DesktopNavigationRail({
    super.key,
    required this.selectedIndex,
    required this.entries,
    required this.onSelected,
    this.duration = const Duration(milliseconds: 220),
    this.curve = Curves.easeOutCubic,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final motion = AppHelpers.reduceMotion ? Duration.zero : duration;

    return SizedBox(
      key: const ValueKey('desktop_nav_rail'),
      width: AppConstants.desktopNavRailWidth,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: isDark
              ? const Color(0xFF101116)
              : scheme.surfaceContainerLowest,
          border: Border(
            right: BorderSide(
              color: scheme.outlineVariant.withValues(
                alpha: isDark ? 0.34 : 0.55,
              ),
              width: 0.8,
            ),
          ),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            // Very short windows (e.g. a phone held sideways) keep the nav
            // group centered; there is no room for a separate brand mark.
            final showBrand = constraints.maxHeight >= 440;
            return Stack(
              alignment: Alignment.center,
              children: [
                if (showBrand)
                  const Align(
                    alignment: Alignment.topCenter,
                    child: Padding(
                      padding: EdgeInsets.only(top: 14),
                      child: _DesktopBrandMark(),
                    ),
                  ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 0; i < entries.length; i++) ...[
                      if (i > 0) const SizedBox(height: 6),
                      _DesktopNavItem(
                        key: ValueKey(
                          'desktop_nav_${entries[i].$2.toLowerCase()}',
                        ),
                        icon: entries[i].$1,
                        label: entries[i].$2,
                        selected: selectedIndex == i,
                        duration: motion,
                        curve: curve,
                        onTap: () => onSelected(i),
                      ),
                    ],
                  ],
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _DesktopBrandMark extends StatelessWidget {
  const _DesktopBrandMark();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ExcludeSemantics(
      child: Tooltip(
        message: 'Waveform',
        child: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: scheme.primary.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: scheme.primary.withValues(alpha: 0.22),
              width: 0.8,
            ),
          ),
          child: Icon(
            Icons.graphic_eq_rounded,
            size: 20,
            color: scheme.primary,
          ),
        ),
      ),
    );
  }
}

class _DesktopNavItem extends StatefulWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final Duration duration;
  final Curve curve;
  final VoidCallback onTap;

  const _DesktopNavItem({
    super.key,
    required this.icon,
    required this.label,
    required this.selected,
    required this.duration,
    required this.curve,
    required this.onTap,
  });

  @override
  State<_DesktopNavItem> createState() => _DesktopNavItemState();
}

class _DesktopNavItemState extends State<_DesktopNavItem> {
  bool _hovered = false;
  bool _focused = false;

  void _handleTap() {
    HapticFeedback.lightImpact();
    widget.onTap();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final active = widget.selected;

    final background = active
        ? scheme.primary
        : _focused
        ? scheme.primary.withValues(alpha: isDark ? 0.2 : 0.14)
        : _hovered
        ? scheme.primary.withValues(alpha: isDark ? 0.13 : 0.09)
        : Colors.transparent;
    final iconColor = active
        ? scheme.onPrimary
        : _hovered || _focused
        ? scheme.primary
        : scheme.onSurfaceVariant;

    return Tooltip(
      message: widget.label,
      waitDuration: const Duration(milliseconds: 450),
      child: Semantics(
        button: true,
        selected: active,
        label: widget.label,
        excludeSemantics: true,
        child: SizedBox(
          width: 48,
          height: 46,
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              onTap: _handleTap,
              onHover: (value) {
                if (!mounted || _hovered == value) return;
                setState(() => _hovered = value);
              },
              onFocusChange: (value) {
                if (!mounted || _focused == value) return;
                setState(() => _focused = value);
              },
              borderRadius: BorderRadius.circular(14),
              hoverColor: Colors.transparent,
              focusColor: Colors.transparent,
              highlightColor: scheme.primary.withValues(alpha: 0.1),
              splashColor: scheme.primary.withValues(alpha: 0.18),
              child: AnimatedContainer(
                key: ValueKey('desktop_nav_pill_${widget.label.toLowerCase()}'),
                duration: widget.duration,
                curve: widget.curve,
                decoration: BoxDecoration(
                  color: background,
                  borderRadius: BorderRadius.circular(14),
                  border: _focused && !active
                      ? Border.all(
                          color: scheme.primary.withValues(alpha: 0.6),
                          width: 1,
                        )
                      : null,
                  boxShadow: active
                      ? [
                          BoxShadow(
                            color: scheme.primary.withValues(
                              alpha: isDark ? 0.3 : 0.22,
                            ),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ]
                      : null,
                ),
                child: Center(
                  child: AnimatedScale(
                    scale: active ? 1 : 0.94,
                    duration: widget.duration,
                    curve: widget.curve,
                    child: Icon(widget.icon, size: 22, color: iconColor),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Header above the desktop workspace. Keeps the tab title/subtitle on the
/// left, absorbs the per-tab search controls, and pins global actions on the
/// right. On narrow landscape windows the controls wrap to a second row.
class DesktopTopBar extends StatelessWidget {
  final String title;
  final String subtitle;
  final int animationIndex;
  final Widget? leading;
  final Widget? controls;
  final List<Widget> actions;
  final Duration duration;
  final Curve curve;

  const DesktopTopBar({
    super.key,
    required this.title,
    required this.subtitle,
    required this.animationIndex,
    this.leading,
    this.controls,
    this.actions = const [],
    this.duration = const Duration(milliseconds: 250),
    this.curve = Curves.easeOutCubic,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final scheme = theme.colorScheme;
    final motion = AppHelpers.reduceMotion ? Duration.zero : duration;

    final titleBlock = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: AnimatedSwitcher(
            duration: motion,
            switchInCurve: curve,
            switchOutCurve: curve,
            transitionBuilder: (child, animation) => FadeTransition(
              opacity: animation,
              child: SlideTransition(
                position: Tween<Offset>(
                  begin: const Offset(0, -0.12),
                  end: Offset.zero,
                ).animate(animation),
                child: child,
              ),
            ),
            child: Align(
              key: ValueKey('desktop_title_$animationIndex'),
              alignment: Alignment.centerLeft,
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.2,
                ),
              ),
            ),
          ),
        ),
        AnimatedSwitcher(
          duration: motion,
          switchInCurve: curve,
          switchOutCurve: curve,
          transitionBuilder: (child, animation) =>
              FadeTransition(opacity: animation, child: child),
          child: Align(
            key: ValueKey('desktop_subtitle_$subtitle'),
            alignment: Alignment.centerLeft,
            child: Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
      ],
    );

    final titleRow = leading == null
        ? titleBlock
        : Row(
            children: [
              leading!,
              const SizedBox(width: 10),
              Expanded(child: titleBlock),
            ],
          );

    final actionRow = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < actions.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          actions[i],
        ],
      ],
    );

    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(
          bottom: BorderSide(
            color: scheme.outlineVariant.withValues(
              alpha: isDark ? 0.32 : 0.55,
            ),
            width: 0.8,
          ),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 12, 20, 12),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final stacked = controls != null && constraints.maxWidth < 680;
            if (stacked) {
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(child: titleRow),
                      if (actions.isNotEmpty) ...[
                        const SizedBox(width: 12),
                        actionRow,
                      ],
                    ],
                  ),
                  const SizedBox(height: 10),
                  controls!,
                ],
              );
            }

            return Row(
              children: [
                Expanded(flex: 2, child: titleRow),
                if (controls != null) ...[
                  const SizedBox(width: 20),
                  Expanded(flex: 3, child: controls!),
                ],
                if (actions.isNotEmpty) ...[
                  const SizedBox(width: 12),
                  actionRow,
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}
