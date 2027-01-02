import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Hover, focus, keyboard activation and secondary-click support for desktop
/// cards and rows. The builder receives the live hover/focus state so each
/// surface can style its own elevation, border and play affordance.
class DesktopHoverRegion extends StatefulWidget {
  final Widget Function(BuildContext context, bool hovered, bool focused)
  builder;
  final VoidCallback? onTap;
  final VoidCallback? onSecondaryTap;
  final String? semanticLabel;
  final bool selected;

  const DesktopHoverRegion({
    super.key,
    required this.builder,
    this.onTap,
    this.onSecondaryTap,
    this.semanticLabel,
    this.selected = false,
  });

  @override
  State<DesktopHoverRegion> createState() => _DesktopHoverRegionState();
}

class _DesktopHoverRegionState extends State<DesktopHoverRegion> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final region = MouseRegion(
      cursor: widget.onTap != null
          ? SystemMouseCursors.click
          : MouseCursor.defer,
      onEnter: (_) {
        if (!mounted || _hovered) return;
        setState(() => _hovered = true);
      },
      onExit: (_) {
        if (!mounted || !_hovered) return;
        setState(() => _hovered = false);
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        onSecondaryTap: widget.onSecondaryTap,
        child: widget.builder(context, _hovered, _focused),
      ),
    );

    return Semantics(
      button: widget.onTap != null,
      selected: widget.selected,
      label: widget.semanticLabel,
      child: FocusableActionDetector(
        enabled: widget.onTap != null || widget.onSecondaryTap != null,
        shortcuts: const {
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
        },
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              widget.onTap?.call();
              return null;
            },
          ),
        },
        onShowFocusHighlight: (value) {
          if (!mounted || _focused == value) return;
          setState(() => _focused = value);
        },
        child: region,
      ),
    );
  }
}
