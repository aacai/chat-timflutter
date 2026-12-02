import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:tencent_chat_i18n_tool/tencent_chat_i18n_tool.dart';
import 'package:tencent_cloud_chat_demo/src/add_friend/add_friend_search_view.dart';
import 'package:tencent_cloud_chat_demo/src/provider/theme.dart';
import 'package:tencent_cloud_chat_demo/utils/app_colors.dart';
import 'package:tencent_cloud_chat_sdk/models/v2_tim_conversation.dart'
    if (dart.library.html) 'package:tencent_cloud_chat_sdk/web/compatible_models/v2_tim_conversation.dart';
import 'package:tencent_cloud_chat_uikit/theme/color.dart';
import 'package:tencent_cloud_chat_uikit/ui/utils/screen_utils.dart';

class AddFriend extends StatelessWidget {
  final ValueChanged<V2TimConversation>? directToChat;
  final VoidCallback? closeFunc;

  const AddFriend({Key? key, this.directToChat, this.closeFunc}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final theme = Provider.of<DefaultThemeData>(context).theme;
    final primary = theme.primaryColor ?? CommonColor.primaryColor;
    final view = AddFriendSearchView(
      primary: primary,
      closeFunc: closeFunc,
      directToChat: directToChat,
    );

    return TUIKitScreenUtils.getDeviceWidget(
      context: context,
      desktopWidget: view,
      defaultWidget: Scaffold(
        backgroundColor: AppColors.surfaceOf(context),
        appBar: AppBar(
          elevation: 0,
          scrolledUnderElevation: 0,
          backgroundColor: AppColors.surfaceOf(context),
          centerTitle: true,
          title: Text(
            TIM_t('添加好友'),
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w600,
              color: AppColors.onSurfaceOf(context),
            ),
          ),
          iconTheme: IconThemeData(color: AppColors.onSurfaceOf(context)),
        ),
        body: view,
      ),
    );
  }
}
