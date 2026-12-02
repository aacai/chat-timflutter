import 'package:flutter/material.dart';

import 'package:tencent_cloud_chat_demo/utils/app_colors.dart';
import 'package:tencent_cloud_chat_demo/src/widgets/keeda_components.dart';

class QuickEntry {
  final IconData icon;
  final String title;
  final int count;
  final VoidCallback onTap;

  const QuickEntry({
    required this.icon,
    required this.title,
    required this.count,
    required this.onTap,
  });
}

class QuickEntries extends StatelessWidget {
  final List<QuickEntry> entries;
  final Color primary;

  const QuickEntries({
    Key? key,
    required this.entries,
    required this.primary,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final weak = AppColors.weakTextOf(context);
    return KCard(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (var i = 0; i < entries.length; i++) ...[
            if (i > 0)
              Divider(
                height: 1,
                thickness: 0.6,
                indent: 58,
                endIndent: 14,
                color: AppColors.dividerOf(context),
              ),
            InkWell(
              onTap: entries[i].onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                child: Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: primary.withOpacity(0.12),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(entries[i].icon, size: 18, color: primary),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        entries[i].title,
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w500,
                          color: AppColors.onSurfaceOf(context),
                        ),
                      ),
                    ),
                    if (entries[i].count > 0)
                      Container(
                        constraints: const BoxConstraints(minWidth: 22),
                        height: 22,
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        decoration: BoxDecoration(
                          color: primary,
                          borderRadius: BorderRadius.circular(11),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          '${entries[i].count}',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: AppColors.onPrimary,
                          ),
                        ),
                      ),
                    const SizedBox(width: 8),
                    Icon(Icons.chevron_right, size: 18, color: weak.withOpacity(0.7)),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
