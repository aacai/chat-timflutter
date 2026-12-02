import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:tencent_chat_i18n_tool/tencent_chat_i18n_tool.dart';
import 'package:tencent_cloud_chat_demo/src/provider/theme.dart';
import 'package:tencent_cloud_chat_demo/src/widgets/keeda_components.dart';
import 'package:tencent_cloud_chat_demo/src/widgets/theme_profile_widgets.dart';
import 'package:tencent_cloud_chat_demo/utils/app_colors.dart';
import 'package:tencent_cloud_chat_demo/utils/toast.dart';
import 'package:tencent_cloud_chat_sdk/enum/friend_type_enum.dart';
import 'package:tencent_cloud_chat_sdk/models/v2_tim_user_full_info.dart'
    if (dart.library.html) 'package:tencent_cloud_chat_sdk/web/compatible_models/v2_tim_user_full_info.dart';
import 'package:tencent_cloud_chat_uikit/business_logic/view_models/tui_self_info_view_model.dart';
import 'package:tencent_cloud_chat_uikit/data_services/friendShip/friendship_services.dart';
import 'package:tencent_cloud_chat_uikit/data_services/services_locatar.dart';

class FriendApplicationPage extends StatefulWidget {
  final V2TimUserFullInfo friendInfo;
  final Color primary;
  final VoidCallback? closeFunc;

  const FriendApplicationPage({
    Key? key,
    required this.friendInfo,
    required this.primary,
    this.closeFunc,
  }) : super(key: key);

  @override
  State<FriendApplicationPage> createState() => _FriendApplicationPageState();
}

class _FriendApplicationPageState extends State<FriendApplicationPage> {
  final TextEditingController _verificationController = TextEditingController();
  final TextEditingController _remarkController = TextEditingController();
  final FriendshipServices _friendship = serviceLocator<FriendshipServices>();

  bool _sending = false;

  @override
  void initState() {
    super.initState();
    final self = serviceLocator<TUISelfInfoViewModel>().loginInfo;
    final selfName = (self?.nickName ?? '').isNotEmpty
        ? self!.nickName!
        : (self?.userID ?? '');
    _verificationController.text = '我是: $selfName';
  }

  @override
  void dispose() {
    _verificationController.dispose();
    _remarkController.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_sending) return;
    final userID = widget.friendInfo.userID ?? '';
    if (userID.isEmpty) return;
    setState(() => _sending = true);
    try {
      final res = await _friendship.addFriend(
        userID: userID,
        addType: FriendTypeEnum.V2TIM_FRIEND_TYPE_BOTH,
        addWording: _verificationController.text.trim(),
        remark: _remarkController.text.trim(),
        friendGroup: TIM_t('我的好友'),
      );
      if (!mounted) return;
      if (res.code == 0) {
        ToastUtils.toast(TIM_t('好友申请已发送'));
        widget.closeFunc?.call();
        Navigator.of(context).pop();
      } else {
        ToastUtils.toast('${res.desc} (${res.code})');
      }
    } catch (e) {
      if (mounted) ToastUtils.toast(e.toString());
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Provider.of<DefaultThemeData>(context).theme;
    final primary = theme.primaryColor ?? widget.primary;

    return Scaffold(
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
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(bottom: 16),
              children: [
                ThemeUserInfoCard(userInfo: widget.friendInfo),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      KLabeledField(
                        label: TIM_t('填写验证信息'),
                        hintText: TIM_t('写一句话，让对方知道你是谁'),
                        controller: _verificationController,
                        maxLines: 4,
                        keyboardType: TextInputType.multiline,
                        primary: primary,
                      ),
                      const SizedBox(height: 18),
                      KLabeledField(
                        label: TIM_t('请填写备注'),
                        hintText: TIM_t('备注名（可选）'),
                        controller: _remarkController,
                        primary: primary,
                      ),
                      const SizedBox(height: 14),
                      KCard(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(Icons.info_outline,
                                size: 16, color: AppColors.weakTextOf(context)),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                TIM_t('申请发出后，对方同意即可开始聊天'),
                                style: TextStyle(
                                  fontSize: 12,
                                  height: 1.5,
                                  color: AppColors.weakTextOf(context),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: EdgeInsets.fromLTRB(
              20,
              12,
              20,
              12 + MediaQuery.of(context).viewPadding.bottom,
            ),
            decoration: BoxDecoration(
              color: AppColors.surfaceOf(context),
              border: Border(
                top: BorderSide(color: AppColors.dividerOf(context), width: 0.6),
              ),
            ),
            child: KPrimaryButton(
              label: TIM_t('发送好友申请'),
              icon: Icons.send_outlined,
              loading: _sending,
              onPressed: _send,
              color: primary,
            ),
          ),
        ],
      ),
    );
  }
}
