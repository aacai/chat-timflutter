import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:tencent_chat_i18n_tool/tencent_chat_i18n_tool.dart';
import 'package:tencent_cloud_chat_demo/src/provider/theme.dart';
import 'package:tencent_cloud_chat_demo/src/widgets/keeda_components.dart';
import 'package:tencent_cloud_chat_demo/utils/app_colors.dart';
import 'package:tencent_cloud_chat_demo/utils/app_navigation.dart';
import 'package:tencent_cloud_chat_sdk/models/v2_tim_friend_application.dart'
    if (dart.library.html) 'package:tencent_cloud_chat_sdk/web/compatible_models/v2_tim_friend_application.dart';
import 'package:tencent_cloud_chat_uikit/business_logic/view_models/tui_friendship_view_model.dart';
import 'package:tencent_cloud_chat_uikit/data_services/services_locatar.dart';
import 'package:tencent_cloud_chat_uikit/theme/color.dart';
import 'package:tencent_cloud_chat_uikit/ui/utils/screen_utils.dart';
import 'package:tencent_cloud_chat_uikit/ui/widgets/avatar.dart';

class NewContact extends StatefulWidget {
  const NewContact({Key? key}) : super(key: key);

  @override
  State<NewContact> createState() => _NewContactState();
}

class _NewContactState extends State<NewContact> {
  final TUIFriendShipViewModel _model =
      serviceLocator<TUIFriendShipViewModel>();
  final Set<String> _pending = <String>{};

  @override
  void initState() {
    super.initState();
    _model.loadContactApplicationData();
  }

  Future<void> _handleApplication(
      V2TimFriendApplication app, bool accept) async {
    final key = '${app.userID}-${app.type}';
    if (_pending.contains(key)) return;
    setState(() => _pending.add(key));
    try {
      if (accept) {
        await _model.acceptFriendApplication(app.userID, app.type);
      } else {
        await _model.refuseFriendApplication(app.userID, app.type);
      }
      await _model.loadContactApplicationData();
    } finally {
      if (mounted) setState(() => _pending.remove(key));
    }
  }

  String _timeText(int? seconds) {
    if (seconds == null || seconds <= 0) return '';
    final date = DateTime.fromMillisecondsSinceEpoch(seconds * 1000);
    final now = DateTime.now();
    final hh = date.hour.toString().padLeft(2, '0');
    final mm = date.minute.toString().padLeft(2, '0');
    if (date.year == now.year &&
        date.month == now.month &&
        date.day == now.day) {
      return '$hh:$mm';
    }
    return '${date.month}/${date.day}';
  }

  Widget _buildApplicationCard(
    V2TimFriendApplication app,
    Color primary,
  ) {
    final name = (app.nickname ?? '').isNotEmpty ? app.nickname! : app.userID;
    final key = '${app.userID}-${app.type}';
    final busy = _pending.contains(key);
    final wording = (app.addWording ?? '').isNotEmpty
        ? app.addWording!
        : TIM_t('请求添加你为好友');

    return KCard(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 44,
            height: 44,
            child: Avatar(faceUrl: app.faceUrl ?? '', showName: name),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: AppColors.onSurfaceOf(context),
                        ),
                      ),
                    ),
                    Text(
                      _timeText(app.addTime),
                      style: TextStyle(
                        fontSize: 11,
                        color: AppColors.weakTextOf(context),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                  wording,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.4,
                    color: AppColors.weakTextOf(context),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 32,
                        child: Material(
                          color: AppColors.overlayOf(context),
                          borderRadius: BorderRadius.circular(10),
                          child: InkWell(
                            onTap: busy
                                ? null
                                : () => _handleApplication(app, false),
                            borderRadius: BorderRadius.circular(10),
                            child: Center(
                              child: Text(
                                TIM_t('拒绝'),
                                style: TextStyle(
                                  fontSize: 13,
                                  color: AppColors.weakTextOf(context),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: SizedBox(
                        height: 32,
                        child: KPrimaryButton(
                          label: TIM_t('同意'),
                          loading: busy,
                          onPressed: busy
                              ? null
                              : () => _handleApplication(app, true),
                          color: primary,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(Color primary, bool isWide) {
    return ChangeNotifierProvider.value(
      value: _model,
      child: Consumer<TUIFriendShipViewModel>(
        builder: (context, model, _) {
          final apps = model.friendApplicationList
                  ?.where((e) => e != null)
                  .cast<V2TimFriendApplication>()
                  .toList() ??
              <V2TimFriendApplication>[];
          if (apps.isEmpty) {
            return KEmptyState(
              icon: Icons.mark_email_unread_outlined,
              title: TIM_t('暂无新的好友申请'),
              subtitle: TIM_t('有人申请添加你时会出现在这里'),
              primary: primary,
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.only(top: 12, bottom: 20),
            itemCount: apps.length,
            itemBuilder: (context, index) =>
                _buildApplicationCard(apps[index], primary),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Provider.of<DefaultThemeData>(context).theme;
    final primary = theme.primaryColor ?? CommonColor.primaryColor;
    final isWide =
        TUIKitScreenUtils.getFormFactor(context) == DeviceType.Desktop;

    if (isWide) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppBackBar(title: TIM_t('新的联系人')),
          Expanded(child: _buildBody(primary, true)),
        ],
      );
    }

    return Scaffold(
      backgroundColor: AppColors.surfaceOf(context),
      appBar: AppBar(
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: AppColors.surfaceOf(context),
        centerTitle: true,
        iconTheme: IconThemeData(color: AppColors.onSurfaceOf(context)),
        title: Text(
          TIM_t('新的联系人'),
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w600,
            color: AppColors.onSurfaceOf(context),
          ),
        ),
      ),
      body: _buildBody(primary, false),
    );
  }
}
