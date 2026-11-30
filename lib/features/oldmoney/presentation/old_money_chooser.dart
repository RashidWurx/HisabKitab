import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/ui/widgets.dart';

/// "Old money" > Lent or Borrowed.
Future<void> showOldMoneyChooser(BuildContext context) async {
  final route = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) {
      Widget option(IconData icon, Color color, String title, String text,
              String route) =>
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: AppCard(
              onTap: () => Navigator.pop(ctx, route),
              child: Row(
                children: [
                  Icon(icon, size: 28, color: color),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(text),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right),
                ],
              ),
            ),
          );
      final colors = ctx.appColors;
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Old money',
                style: Theme.of(ctx).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 12),
              option(
                Icons.north_east,
                colors.positive,
                'I lent',
                'Someone owes me from before',
                '/old-money/new/lent',
              ),
              option(
                Icons.south_west,
                colors.negative,
                'I borrowed',
                'I owe someone from before',
                '/old-money/new/borrowed',
              ),
            ],
          ),
        ),
      );
    },
  );
  if (route != null && context.mounted) context.push(route);
}
