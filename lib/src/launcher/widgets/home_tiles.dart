import '../../denial_clock_ui/clock_face.dart';
export '../../denial_clock_ui/clock_face.dart';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:denial_flutter_sdk/applications.dart';
import 'package:denial_flutter_sdk/settings.dart';

import 'home_app_tile.dart';

/// Any home item at its tile's size.
class HomeGridItemCard extends ConsumerWidget {
  const HomeGridItemCard({
    super.key,
    required this.item,
    this.merging = false,
    this.iconHidden = false,
    this.allowMerge = true,
  });

  final HomeGridItem item;
  final bool merging;
  final bool iconHidden;
  final bool allowMerge;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return switch (item.type) {
      HomeGridItemType.clock => HomeClockWidget(
        clock: ref.watch(homeClockProvider),
      ),
      // External widgets are not rendered by the Thor shell yet. Keep their
      // cell visibly identifiable and draggable/removable instead of drawing
      // an invisible widget over a reserved gesture target.
      HomeGridItemType.widget => _UnsupportedWidgetTile(item: item),
      HomeGridItemType.app || HomeGridItemType.folder => HomeAppTile(
        item: item,
        merging: merging,
        iconHidden: iconHidden,
        allowMerge: allowMerge,
        labelSize: ref.watch(
          shellSettingsProvider.select(
            (settings) => settings.appearance.homeLabelSize,
          ),
        ),
      ),
    };
  }
}

class _UnsupportedWidgetTile extends StatelessWidget {
  const _UnsupportedWidgetTile({required this.item});

  final HomeGridItem item;

  @override
  Widget build(BuildContext context) {
    final label = <String>[
      if (item.widgetProviderId case final provider? when provider.isNotEmpty)
        provider,
      if (item.widgetKind case final kind? when kind.isNotEmpty) kind,
    ].join(' · ');
    return Semantics(
      button: true,
      label: label.isEmpty ? 'Unsupported home widget' : 'Widget $label',
      child: SizedBox.expand(
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: const Color(0x33000000),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0x55FFFFFF)),
          ),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  const Text(
                    'Widget',
                    style: TextStyle(
                      color: Color(0xFFF2F1EF),
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (label.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 4),
                    Text(
                      label,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Color(0xCCF2F1EF),
                        fontSize: 12,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
