import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:tencent_chat_i18n_tool/tencent_chat_i18n_tool.dart';
import 'package:tencent_cloud_chat_demo/src/chat.dart';
import 'package:tencent_cloud_chat_demo/src/create_group_introduction.dart';
import 'package:tencent_cloud_chat_demo/src/provider/theme.dart';
import 'package:tencent_cloud_chat_demo/src/widgets/keeda_components.dart';
import 'package:tencent_cloud_chat_demo/utils/app_colors.dart';
import 'package:tencent_cloud_chat_demo/utils/app_navigation.dart';
import 'package:tencent_cloud_chat_sdk/models/v2_tim_conversation.dart'
    if (dart.library.html) 'package:tencent_cloud_chat_sdk/web/compatible_models/v2_tim_conversation.dart';
import 'package:tencent_cloud_chat_sdk/models/v2_tim_group_info.dart'
    if (dart.library.html) 'package:tencent_cloud_chat_sdk/web/compatible_models/v2_tim_group_info.dart';
import 'package:tencent_cloud_chat_uikit/business_logic/view_models/tui_friendship_view_model.dart';
import 'package:tencent_cloud_chat_uikit/data_services/services_locatar.dart';
import 'package:tencent_cloud_chat_uikit/tencent_cloud_chat_uikit.dart';
import 'package:tencent_cloud_chat_uikit/theme/color.dart';
import 'package:tencent_cloud_chat_uikit/ui/utils/screen_utils.dart';
import 'package:tencent_cloud_chat_uikit/ui/widgets/avatar.dart';

class GroupList extends StatefulWidget {
  final void Function(V2TimGroupInfo groupInfo, V2TimConversation conversation)?
      onTapItem;

  const GroupList({Key? key, this.onTapItem}) : super(key: key);

  @override
  State<GroupList> createState() => _GroupListState();
}

class _GroupListState extends State<GroupList> {
  final TUIFriendShipViewModel _model =
      serviceLocator<TUIFriendShipViewModel>();
  final TextEditingController _searchController = TextEditingController();
  String _keyword = '';

  @override
  void initState() {
    super.initState();
    _model.loadGroupListData();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _jumpToChatPage(
      BuildContext context, V2TimGroupInfo groupInfo) async {
    final res = await TIMUIKitCore.getSDKInstance()
        .getConversationManager()
        .getConversation(conversationID: 'group_${groupInfo.groupID}');
    if (res.code != 0 || res.data == null) return;
    final conversation = res.data!;
    if (widget.onTapItem != null) {
      widget.onTapItem!(groupInfo, conversation);
    } else {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => Chat(selectedConversation: conversation),
        ),
      );
    }
  }

  void _openCreateGroup() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const CreateGroupIntroduction()),
    );
  }

  Widget _buildSearchBar(Color primary) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: KCard(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        child: Row(
          children: [
            Icon(Icons.search, size: 18, color: AppColors.weakTextOf(context)),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _searchController,
                cursorColor: primary,
                style: TextStyle(
                  fontSize: 14,
                  color: AppColors.onSurfaceOf(context),
                ),
                decoration: InputDecoration(
                  isDense: true,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  hintText: TIM_t('搜索群聊'),
                  hintStyle: TextStyle(
                    fontSize: 14,
                    color: AppColors.weakTextOf(context),
                  ),
                ),
                onChanged: (value) => setState(() => _keyword = value.trim()),
              ),
            ),
            if (_keyword.isNotEmpty)
              InkWell(
                onTap: () {
                  _searchController.clear();
                  setState(() => _keyword = '');
                },
                child: Icon(Icons.close,
                    size: 16, color: AppColors.weakTextOf(context)),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildGroupItem(V2TimGroupInfo group, Color primary) {
    final name = (group.groupName ?? '').isNotEmpty
        ? group.groupName!
        : group.groupID;
    final subtitle = (group.introduction ?? '').isNotEmpty
        ? group.introduction!
        : 'ID: ${group.groupID}';
    final count = group.memberCount ?? 0;
    return KCard(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      child: InkWell(
        onTap: () => _jumpToChatPage(context, group),
        child: Row(
          children: [
            SizedBox(
              width: 46,
              height: 46,
              child: Avatar(faceUrl: group.faceUrl ?? '', showName: name),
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
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.weakTextOf(context),
                    ),
                  ),
                ],
              ),
            ),
            if (count > 0)
              Padding(
                padding: const EdgeInsets.only(left: 8),
                child: Text(
                  '$count',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.weakTextOf(context),
                  ),
                ),
              ),
            const SizedBox(width: 4),
            Icon(Icons.chevron_right,
                size: 18, color: AppColors.weakTextOf(context).withOpacity(0.7)),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(Color primary, bool hasKeyword) {
    return ChangeNotifierProvider.value(
      value: _model,
      child: Consumer<TUIFriendShipViewModel>(
        builder: (context, model, _) {
          final all = model.groupList
              .where((g) => !g.groupID.contains('im_discuss_'))
              .toList();
          final lower = _keyword.toLowerCase();
          final list = lower.isEmpty
              ? all
              : all.where((g) {
                  final name = g.groupName ?? '';
                  return name.toLowerCase().contains(lower) ||
                      g.groupID.toLowerCase().contains(lower);
                }).toList();

          if (list.isEmpty) {
            return KEmptyState(
              icon: hasKeyword ? Icons.search_off : Icons.groups_outlined,
              title: hasKeyword ? TIM_t('没有找到匹配的群聊') : TIM_t('还没有群聊'),
              subtitle: hasKeyword ? null : TIM_t('创建一个群聊，开始组队聊天'),
              actionLabel: hasKeyword ? null : TIM_t('创建群聊'),
              onAction: hasKeyword ? null : _openCreateGroup,
              primary: primary,
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.only(bottom: 16),
            itemCount: list.length,
            itemBuilder: (context, index) => _buildGroupItem(list[index], primary),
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

    Widget content() => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildSearchBar(primary),
            Expanded(child: _buildBody(primary, _keyword.isNotEmpty)),
          ],
        );

    if (isWide) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppBackBar(title: TIM_t('群聊')),
          Expanded(child: content()),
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
        title: Text(
          TIM_t('群聊'),
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w600,
            color: AppColors.onSurfaceOf(context),
          ),
        ),
        iconTheme: IconThemeData(color: AppColors.onSurfaceOf(context)),
      ),
      body: content(),
    );
  }
}
