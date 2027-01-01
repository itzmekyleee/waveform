import 'constants.dart';

/// Which top-level navigation shell the app should render for a window.
enum AppShellMode {
  /// Compact phone layout with the bottom navigation pill.
  phone,

  /// Existing centred floating-pill shell used by portrait tablets.
  floating,

  /// Desktop-style shell with an icon-only rail and top bar.
  desktop,
}

/// Desktop platforms always use the desktop shell. Elsewhere, landscape
/// tablets get the desktop shell while portrait tablets keep the floating
/// pill and small windows keep the phone layout.
AppShellMode resolveShellMode({
  required double width,
  required double height,
  required bool isDesktopPlatform,
}) {
  if (isDesktopPlatform) return AppShellMode.desktop;
  if (width < AppConstants.breakpointTablet) return AppShellMode.phone;
  return width > height ? AppShellMode.desktop : AppShellMode.floating;
}
