import 'package:flutter/material.dart';

import 'package:tencent_cloud_chat_demo/utils/app_colors.dart';
import 'package:tencent_cloud_chat_sdk/models/v2_tim_friend_info.dart'
    if (dart.library.html) 'package:tencent_cloud_chat_sdk/web/compatible_models/v2_tim_friend_info.dart';
import 'package:tencent_cloud_chat_sdk/models/v2_tim_user_status.dart'
    if (dart.library.html) 'package:tencent_cloud_chat_sdk/web/compatible_models/v2_tim_user_status.dart';
import 'package:tencent_cloud_chat_uikit/ui/widgets/avatar.dart';

class ContactTile extends StatelessWidget {
  final V2TimFriendInfo friend;
  final V2TimUserStatus? onlineStatus;
  final String displayName;
  final VoidCallback onTap;

  const ContactTile({
    Key? key,
    required this.friend,
    required this.displayName,
    required this.onTap,
    this.onlineStatus,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final weak = AppColors.weakTextOf(context);
    final signature = friend.userProfile?.selfSignature ?? '';
    final subtitle = signature.isNotEmpty ? signature : friend.userID;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            SizedBox(
              width: 44,
              height: 44,
              child: Avatar(
                faceUrl: friend.userProfile?.faceUrl ?? '',
                showName: displayName,
                onlineStatus: onlineStatus,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      color: AppColors.onSurfaceOf(context),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: weak),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Icon(Icons.chevron_right, size: 18, color: weak.withOpacity(0.7)),
          ],
        ),
      ),
    );
  }
}
