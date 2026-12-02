import 'package:flutter/material.dart';

import 'package:tencent_chat_i18n_tool/tencent_chat_i18n_tool.dart';
import 'package:tencent_cloud_chat_demo/src/add_friend/friend_application_page.dart';
import 'package:tencent_cloud_chat_demo/src/user_profile.dart';
import 'package:tencent_cloud_chat_demo/src/widgets/keeda_components.dart';
import 'package:tencent_cloud_chat_demo/utils/app_colors.dart';
import 'package:tencent_cloud_chat_demo/utils/toast.dart';
import 'package:tencent_cloud_chat_sdk/enum/friend_type_enum.dart';
import 'package:tencent_cloud_chat_sdk/manager/v2_tim_manager.dart';
import 'package:tencent_cloud_chat_sdk/models/v2_tim_conversation.dart'
    if (dart.library.html) 'package:tencent_cloud_chat_sdk/web/compatible_models/v2_tim_conversation.dart';
import 'package:tencent_cloud_chat_sdk/models/v2_tim_user_full_info.dart'
    if (dart.library.html) 'package:tencent_cloud_chat_sdk/web/compatible_models/v2_tim_user_full_info.dart';
import 'package:tencent_cloud_chat_uikit/data_services/core/core_services_implements.dart';
import 'package:tencent_cloud_chat_uikit/data_services/friendShip/friendship_services.dart';
import 'package:tencent_cloud_chat_uikit/data_services/services_locatar.dart';
import 'package:tencent_cloud_chat_uikit/tencent_cloud_chat_uikit.dart';
import 'package:tencent_cloud_chat_uikit/ui/widgets/avatar.dart';

class AddFriendSearchView extends StatefulWidget {
  final Color primary;
  final VoidCallback? closeFunc;
  final ValueChanged<V2TimConversation>? directToChat;

  const AddFriendSearchView({
    Key? key,
    required this.primary,
    this.closeFunc,
    this.directToChat,
  }) : super(key: key);

  @override
  State<AddFriendSearchView> createState() => _AddFriendSearchViewState();
}

class _AddFriendSearchViewState extends State<AddFriendSearchView> {
  final TextEditingController _controller = TextEditingController();
  final FocusNode _resultFocusNode = FocusNode(canRequestFocus: false);
  final CoreServicesImpl _core = serviceLocator<CoreServicesImpl>();
  final FriendshipServices _friendship = serviceLocator<FriendshipServices>();

  bool _loading = false;
  String? _error;
  List<V2TimUserFullInfo> _results = const [];
  bool _searched = false;

  @override
  void dispose() {
    _controller.dispose();
    _resultFocusNode.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final id = _controller.text.trim();
    if (id.isEmpty) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _loading = true;
      _error = null;
      _searched = true;
      _results = const [];
    });
    try {
      final res = await _core.getUsersInfo(userIDList: [id]);
      if (res.code == 0 && res.data != null) {
        setState(() => _results = res.data!);
      } else {
        setState(() => _error = '${res.desc ?? ''} (${res.code})');
      }
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openResult(V2TimUserFullInfo info) async {
    final userID = info.userID ?? '';
    if (userID.isEmpty) return;
    try {
      final checks = await _friendship.checkFriend(
        userIDList: [userID],
        checkType: FriendTypeEnum.V2TIM_FRIEND_TYPE_SINGLE,
      );
      final alreadyFriend = checks != null &&
          checks.isNotEmpty &&
          checks.first.resultCode == 0 &&
          checks.first.resultType != 0;
      if (!mounted) return;
      if (alreadyFriend) {
        if (widget.directToChat != null) {
          final V2TIMManager sdk = TIMUIKitCore.getSDKInstance();
          final res = await sdk
              .getConversationManager()
              .getConversation(conversationID: 'c2c_$userID');
          if (res.code == 0) {
            final conversation = res.data ??
                V2TimConversation(
                  conversationID: 'c2c_$userID',
                  userID: userID,
                  type: 1,
                );
            widget.directToChat!(conversation);
            widget.closeFunc?.call();
            return;
          }
        }
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => UserProfile(userID: userID)),
        );
        return;
      }
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => FriendApplicationPage(
            friendInfo: info,
            primary: widget.primary,
            closeFunc: widget.closeFunc,
          ),
        ),
      );
    } catch (e) {
      ToastUtils.toast(e.toString());
    }
  }

  Widget _buildResultCard(V2TimUserFullInfo info) {
    final name = (info.nickName ?? '').isNotEmpty
        ? info.nickName!
        : (info.userID ?? '');
    final signature = info.selfSignature ?? '';
    return KCard(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: InkWell(
        focusNode: _resultFocusNode,
        onTap: () => _openResult(info),
        child: Row(
          children: [
            SizedBox(
              width: 46,
              height: 46,
              child: Avatar(faceUrl: info.faceUrl ?? '', showName: name),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: AppColors.onSurfaceOf(context),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'ID: ${info.userID ?? ''}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.weakTextOf(context),
                    ),
                  ),
                  if (signature.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      signature,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.weakTextOf(context),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            Icon(
              Icons.chevron_right,
              size: 18,
              color: AppColors.weakTextOf(context).withOpacity(0.7),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return KEmptyState(
        icon: Icons.wifi_off_rounded,
        title: TIM_t('搜索失败'),
        subtitle: _error,
        actionLabel: TIM_t('重试'),
        onAction: _search,
        primary: widget.primary,
      );
    }
    if (_results.isNotEmpty) {
      return ListView.builder(
        padding: const EdgeInsets.only(top: 12, bottom: 24),
        itemCount: _results.length,
        itemBuilder: (context, index) => _buildResultCard(_results[index]),
      );
    }
    if (_searched) {
      return KEmptyState(
        icon: Icons.person_search,
        title: TIM_t('没有找到该用户'),
        subtitle: TIM_t('请确认用户 ID 是否正确'),
        primary: widget.primary,
      );
    }
    return KEmptyState(
      icon: Icons.person_search,
      title: TIM_t('输入用户 ID 开始查找'),
      subtitle: TIM_t('搜索后会显示对方资料，再发送好友申请'),
      primary: widget.primary,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: KCard(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Row(
              children: [
                Icon(Icons.search, size: 18, color: AppColors.weakTextOf(context)),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _controller,
                    autofocus: true,
                    cursorColor: widget.primary,
                    textInputAction: TextInputAction.search,
                    onSubmitted: (_) => _search(),
                    style: TextStyle(
                      fontSize: 14,
                      color: AppColors.onSurfaceOf(context),
                    ),
                    decoration: InputDecoration(
                      isDense: true,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      hintText: TIM_t('输入用户 ID'),
                      hintStyle: TextStyle(
                        fontSize: 14,
                        color: AppColors.weakTextOf(context),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 72,
                  child: KPrimaryButton(
                    label: TIM_t('搜索'),
                    onPressed: _search,
                    color: widget.primary,
                  ),
                ),
              ],
            ),
          ),
        ),
        Expanded(child: _buildBody()),
      ],
    );
  }
}
