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

/// The overlay's popup rect in its panel's local coordinates.
///
/// It has quick settings' 8-pixel margin, an opaque shell panel behind the
/// layer surface, and a uniform scale so the client's card keeps its aspect.
Rect thorSystemOverlayLocalRect(ThorPanelLayout panel, DenialWindow overlay) {
  const margin = 8.0;
  final panelSize = panel.rect.size;
  final topInset = thorPanelTopInset(panel);
  final surface = overlay.geometry?.size ?? panelSize;
  final maxWidth = math.max(0.0, panelSize.width - margin * 2);
  final maxHeight = math.max(0.0, panelSize.height - topInset - margin * 2);
  final widthScale = surface.width.isFinite && surface.width > 0
      ? maxWidth / surface.width
      : 1.0;
  final heightScale = surface.height.isFinite && surface.height > 0
      ? maxHeight / surface.height
      : 1.0;
  final scale = math.min(1.0, math.min(widthScale, heightScale));
  final width = surface.width.isFinite && surface.width > 0
      ? surface.width * scale
      : maxWidth;
  final height = surface.height.isFinite && surface.height > 0
      ? surface.height * scale
      : maxHeight;
  return Rect.fromLTWH(
    (panelSize.width - width) / 2,
    math.max(topInset + margin, panelSize.height - margin - height),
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

  static const Color _dim = Color(0x8A050608);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = context.shellTheme;
    final colors = theme.colors;
    final rect = thorSystemOverlayLocalRect(panel, overlay);
    final radius = theme.borderRadius(24);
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
        Positioned.fromRect(
          rect: rect,
          child: Container(
            decoration: BoxDecoration(
              color: colors.panelBackground.withValues(alpha: 0.98),
              borderRadius: radius,
              boxShadow: const <BoxShadow>[
                BoxShadow(
                  color: Color(0x77000000),
                  blurRadius: 26,
                  offset: Offset(0, 10),
                ),
              ],
            ),
            foregroundDecoration: BoxDecoration(
              borderRadius: radius,
              border: Border.all(color: colors.hairline),
            ),
            clipBehavior: Clip.antiAlias,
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
        ),
      ],
    );
  }
}
