import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../utils/constants.dart';

/// A top-bar action supplied by a detail route inside the desktop workspace.
class DesktopDetailAction {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  const DesktopDetailAction({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });
}

/// Title, subtitle and actions for the desktop top bar while a detail route
/// is open inside the nested content navigator.
class DesktopDetailInfo {
  final String title;
  final String subtitle;
  final List<DesktopDetailAction> actions;

  const DesktopDetailInfo({
    required this.title,
    this.subtitle = '',
    this.actions = const [],
  });
}

/// Lets detail screens inside the desktop workspace describe what the shell's
/// top bar should show without reaching into the shell's state directly.
class DesktopChromeController extends ChangeNotifier {
  final List<_ChromeEntry> _entries = [];
  bool _notifyScheduled = false;
  bool _disposed = false;

  DesktopDetailInfo? get detail => _entries.isEmpty ? null : _entries.last.info;

  void register(Object owner, DesktopDetailInfo info) {
    if (_disposed) return;
    final index = _entries.indexWhere((entry) => identical(entry.owner, owner));
    if (index >= 0) {
      _entries[index] = _ChromeEntry(owner, info);
    } else {
      _entries.add(_ChromeEntry(owner, info));
    }
    _scheduleNotify();
  }

  void unregister(Object owner) {
    if (_disposed) return;
    final removed = _entries.length;
    _entries.removeWhere((entry) => identical(entry.owner, owner));
    if (_entries.length != removed) _scheduleNotify();
  }

  void _scheduleNotify() {
    if (_disposed || _notifyScheduled) return;
    _notifyScheduled = true;
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        _notifyScheduled = false;
        if (_disposed) return;
        notifyListeners();
      });
    } else {
      _notifyScheduled = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

class _ChromeEntry {
  final Object owner;
  final DesktopDetailInfo info;

  const _ChromeEntry(this.owner, this.info);
}

/// Marks a subtree as running inside the desktop shell and exposes the shell
/// chrome controller to nested route pages.
class DesktopWorkspaceScope extends InheritedWidget {
  final bool isDesktop;
  final DesktopChromeController? controller;

  const DesktopWorkspaceScope({
    super.key,
    required this.isDesktop,
    this.controller,
    required super.child,
  });

  static DesktopWorkspaceScope? maybeOf(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<DesktopWorkspaceScope>();
  }

  static bool isDesktopOf(BuildContext context) {
    return maybeOf(context)?.isDesktop ?? false;
  }

  static DesktopChromeController? controllerOf(BuildContext context) {
    return maybeOf(context)?.controller;
  }

  @override
  bool updateShouldNotify(DesktopWorkspaceScope oldWidget) {
    return isDesktop != oldWidget.isDesktop ||
        controller != oldWidget.controller;
  }
}

/// Shared scaffold for album, artist and playlist detail routes. On compact
/// layouts it keeps the existing mobile AppBar; inside the desktop shell it
/// drops the mobile chrome and registers its title/actions with the shell's
/// top bar instead.
class DesktopDetailScaffold extends StatefulWidget {
  final String title;
  final String subtitle;
  final List<DesktopDetailAction> actions;
  final Widget body;

  const DesktopDetailScaffold({
    super.key,
    required this.title,
    this.subtitle = '',
    this.actions = const [],
    required this.body,
  });

  @override
  State<DesktopDetailScaffold> createState() => _DesktopDetailScaffoldState();
}

class _DesktopDetailScaffoldState extends State<DesktopDetailScaffold> {
  DesktopChromeController? _controller;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scope = DesktopWorkspaceScope.maybeOf(context);
    final controller = scope != null && scope.isDesktop
        ? scope.controller
        : null;
    if (controller != _controller) {
      _controller?.unregister(this);
      _controller = controller;
    }
    _syncChrome();
  }

  @override
  void didUpdateWidget(covariant DesktopDetailScaffold oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncChrome();
  }

  @override
  void dispose() {
    _controller?.unregister(this);
    super.dispose();
  }

  void _syncChrome() {
    final controller = _controller;
    if (controller == null) return;
    controller.register(
      this,
      DesktopDetailInfo(
        title: widget.title,
        subtitle: widget.subtitle,
        actions: widget.actions,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final desktop = _controller != null;
    if (!desktop) {
      return Scaffold(
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          toolbarHeight: 48,
          leading: const BackButton(),
          actions: [
            for (final action in widget.actions)
              IconButton(
                tooltip: action.tooltip,
                onPressed: action.onTap,
                icon: Icon(
                  action.icon,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
            if (widget.actions.isNotEmpty) const SizedBox(width: 4),
          ],
        ),
        body: widget.body,
      );
    }

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: AppConstants.desktopContentMaxWidth,
        ),
        child: SizedBox(
          width: double.infinity,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppConstants.desktopWorkspaceGutter,
              8,
              AppConstants.desktopWorkspaceGutter,
              0,
            ),
            child: widget.body,
          ),
        ),
      ),
    );
  }
}
