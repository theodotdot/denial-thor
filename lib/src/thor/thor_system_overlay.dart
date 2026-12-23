import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:denial_flutter_sdk/models.dart';
import 'package:denial_flutter_sdk/rendering.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/theme.dart';

import 'thor_model.dart';

/// Denial's own mobile overlay (Polkit, Access, AppChooser): a layer-shell
/// overlay named `dev.denial.*` that the phone shell draws as a bottom sheet.
DenialWindow? thorSystemOverlayIn(Iterable<DenialWindow> layerSurfaces) {
  for (final surface in layerSurfaces.toList().reversed) {
    if (surface.contentKind == DenialWindowContentKind.layerShellOverlay &&
        surface.appId.startsWith('dev.denial.') &&
        surface.geometry != null &&
        surface.surfaceLayers.isNotEmpty) {
      return surface;
    }
  }
  return null;
}

final thorSystemOverlayProvider = Provider<DenialWindow?>((ref) {
  final layers = ref.watch(
    shellControllerProvider.select((state) => state.layerSurfaces),
  );
  return thorSystemOverlayIn(layers);
});

/// The panel that shows [overlay]. A layer surface keeps its output's monitor
/// id; when that output is no longer among the panels, the top panel shows it.
ThorPanelLayout? thorSystemOverlayPanel(
  DenialWindow overlay,
  List<ThorPanelLayout> panels,
) {
  for (final panel in panels) {
    if (panel.monitorId == overlay.monitorId) return panel;
  }
  for (final panel in panels) {
    if (panel.role == ThorPanelRole.top) return panel;
  }
  return panels.firstOrNull;
}

/// The overlay's sheet rect in its panel's local coordinates.
///
/// Like the reference phone shell, the overlay is a sheet on the panel's
/// bottom edge, above its top inset, centred horizontally and never larger
/// than the panel.
Rect thorSystemOverlayLocalRect(ThorPanelLayout panel, DenialWindow overlay) {
  final panelSize = panel.rect.size;
  final topInset = thorPanelTopInset(panel);
  final surface = overlay.geometry?.size ?? panelSize;
  final maxHeight = math.max(0.0, panelSize.height - topInset);
  final width = surface.width.isFinite && surface.width > 0
      ? math.min(surface.width, panelSize.width)
      : panelSize.width;
  final height = surface.height.isFinite && surface.height > 0
      ? math.min(surface.height, maxHeight)
      : maxHeight;
  return Rect.fromLTWH(
    (panelSize.width - width) / 2,
    math.max(topInset, panelSize.height - height),
    width,
    height,
  );
}

Rect thorSystemOverlaySceneRect(ThorPanelLayout panel, DenialWindow overlay) =>
    thorSystemOverlayLocalRect(panel, overlay).shift(panel.rect.topLeft);

/// Draws one panel's modal system overlay: a dimmed barrier owned by Flutter
/// and the layer-shell surface itself, whose touches and keyboard go through
/// the native input layout.
class ThorSystemOverlayLayer extends ConsumerWidget {
  const ThorSystemOverlayLayer({
    super.key,
    required this.panel,
    required this.overlay,
  });

  final ThorPanelLayout panel;
  final DenialWindow overlay;

  static const Color _dim = Color(0x73000000);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = context.shellTheme;
    final rect = thorSystemOverlayLocalRect(panel, overlay);
    final glass =
        theme.backdropBlurEnabled &&
        (theme.transparencyMode == ShellTransparencyMode.glass ||
            theme.backdropBlurSigma > 0);
    final cache = glass ? WindowBackdropCache.maybeOf(context) : null;
    final barrier = ColoredBox(color: _dim);
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            // A stray tap must not throw away a half-typed password.
            onTap: overlay.appId == 'dev.denial.Polkit'
                ? null
                : () => ref.read(denialBridgeProvider).navigateBack(overlay),
            child: barrier,
          ),
        ),
        if (cache != null)
          Positioned.fromRect(
            rect: rect,
            child: WindowBackdropSlice(
              cache: cache,
              borderRadius: BorderRadius.vertical(
                top: Radius.circular(theme.panelRadius.clamp(8.0, 44.0)),
              ),
              glass: theme.windowGlassShading,
            ),
          ),
        Positioned.fromRect(
          rect: rect,
          child: IgnorePointer(
            child: RepaintBoundary(
              child: WindowSurfaceTree(
                window: overlay,
                includePopups: true,
                presentationScale: panel.output.scale,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
