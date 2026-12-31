import 'package:flutter/material.dart';

import '../utils/helpers.dart';

/// Slides between full-size sections (player, Up Next, lyrics) without
/// changing their constraints, so content never re-lays out mid-transition.
class SectionSwitcher extends StatefulWidget {
  final int section;
  final Widget child;
  final Duration duration;

  const SectionSwitcher({
    super.key,
    required this.section,
    required this.child,
    this.duration = const Duration(milliseconds: 340),
  });

  @override
  State<SectionSwitcher> createState() => _SectionSwitcherState();
}

class _SectionSwitcherState extends State<SectionSwitcher>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late Widget _currentChild;
  Widget? _leavingChild;
  int _direction = 1;

  @override
  void initState() {
    super.initState();
    _currentChild = widget.child;
    _controller =
        AnimationController(vsync: this, duration: widget.duration, value: 1)
          ..addStatusListener((status) {
            if (status == AnimationStatus.completed && mounted) {
              setState(() => _leavingChild = null);
            }
          });
  }

  @override
  void didUpdateWidget(covariant SectionSwitcher oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.section != widget.section) {
      _direction = widget.section > oldWidget.section ? 1 : -1;
      if (AppHelpers.reduceMotion) {
        _controller.value = 1;
        _leavingChild = null;
        _currentChild = widget.child;
      } else {
        _leavingChild = _currentChild;
        _currentChild = widget.child;
        _controller.forward(from: 0);
      }
    } else {
      // Keep live content (lyrics highlight, queue edits, playback state)
      // updating while the slide is still running.
      _currentChild = widget.child;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          return AnimatedBuilder(
            animation: _controller,
            builder: (context, _) {
              final t = _controller.value;
              final entering = Curves.easeOutCubic.transform(t);
              final leaving = Curves.easeInCubic.transform(t);

              return Stack(
                fit: StackFit.expand,
                children: [
                  if (_leavingChild != null && t < 1.0)
                    Transform.translate(
                      offset: Offset(-_direction * width * leaving, 0),
                      child: Opacity(
                        opacity: (1 - t).clamp(0.0, 1.0),
                        child: IgnorePointer(
                          child: ExcludeSemantics(child: _leavingChild),
                        ),
                      ),
                    ),
                  Transform.translate(
                    offset: Offset(_direction * width * (1 - entering), 0),
                    child: Opacity(
                      opacity: t.clamp(0.0, 1.0),
                      child: _currentChild,
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}
