import 'package:azlistview_all_platforms/azlistview_all_platforms.dart';
import 'package:flutter/material.dart';
import 'package:lpinyin/lpinyin.dart';
import 'package:provider/provider.dart';

import 'package:tencent_chat_i18n_tool/tencent_chat_i18n_tool.dart';
import 'package:tencent_cloud_chat_demo/src/add_friend.dart';
import 'package:tencent_cloud_chat_demo/src/add_group.dart';
import 'package:tencent_cloud_chat_demo/src/blackList.dart';
import 'package:tencent_cloud_chat_demo/src/contacts/contact_tile.dart';
import 'package:tencent_cloud_chat_demo/src/contacts/quick_entries.dart';
import 'package:tencent_cloud_chat_demo/src/group_list.dart';
import 'package:tencent_cloud_chat_demo/src/newContact.dart';
import 'package:tencent_cloud_chat_demo/src/provider/theme.dart';
import 'package:tencent_cloud_chat_demo/src/user_profile.dart';
import 'package:tencent_cloud_chat_demo/src/widgets/keeda_components.dart';
import 'package:tencent_cloud_chat_demo/utils/app_colors.dart';
import 'package:tencent_cloud_chat_sdk/models/v2_tim_friend_info.dart'
    if (dart.library.html) 'package:tencent_cloud_chat_sdk/web/compatible_models/v2_tim_friend_info.dart';
import 'package:tencent_cloud_chat_sdk/models/v2_tim_user_status.dart'
    if (dart.library.html) 'package:tencent_cloud_chat_sdk/web/compatible_models/v2_tim_user_status.dart';
import 'package:tencent_cloud_chat_uikit/business_logic/view_models/tui_friendship_view_model.dart';
import 'package:tencent_cloud_chat_uikit/data_services/services_locatar.dart';
import 'package:tencent_cloud_chat_uikit/theme/color.dart';
import 'package:tencent_cloud_chat_uikit/ui/utils/screen_utils.dart';
import 'package:tencent_cloud_chat_uikit/ui/widgets/avatar.dart';

class ContactsPage extends StatefulWidget {
  final ValueChanged<String>? onTapItem;

  const ContactsPage({Key? key, this.onTapItem}) : super(key: key);

  @override
  State<ContactsPage> createState() => _ContactsPageState();
}

class _ContactsPageState extends State<ContactsPage> {
  final TUIFriendShipViewModel _model = serviceLocator<TUIFriendShipViewModel>();
  final TextEditingController _searchController = TextEditingController();
  String _keyword = '';
  V2TimFriendInfo? _selected;

  @override
  void initState() {
    super.initState();
    _model.loadContactListData();
    _model.loadContactApplicationData();
    _model.loadBlockListData();
    _model.loadGroupListData();
    _model.loadUserStatus();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String _displayName(V2TimFriendInfo item) {
    final remark = item.friendRemark ?? '';
    if (remark.isNotEmpty) return remark;
    final nick = item.userProfile?.nickName ?? '';
    return nick.isNotEmpty ? nick : item.userID;
  }

  V2TimUserStatus? _statusOf(String userID) {
    final matches = _model.userStatusList.where((e) => e.userID == userID).toList();
    return matches.isEmpty ? null : matches.first;
  }

  void _openContact(V2TimFriendInfo item) {
    setState(() => _selected = item);
    if (widget.onTapItem != null) {
      widget.onTapItem!(item.userID);
      return;
    }
    if (TUIKitScreenUtils.getFormFactor(context) == DeviceType.Desktop) return;
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => UserProfile(userID: item.userID)),
    );
  }

  void _openNewContact() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const NewContact()),
    );
  }

  void _openGroupList() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const GroupList()),
    );
  }

  void _openBlackList() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const BlackList()),
    );
  }

  void _openAddFriend() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const AddFriend()),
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
                  hintText: TIM_t('搜索联系人'),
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
                child: Icon(Icons.close, size: 16, color: AppColors.weakTextOf(context)),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildSuspensionHeader(String tag) {
    return Container(
      height: 30,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      color: AppColors.surfaceOf(context),
      alignment: Alignment.centerLeft,
      child: Text(
        tag,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: AppColors.weakTextOf(context),
        ),
      ),
    );
  }

  Widget _buildFriendList(
    List<V2TimFriendInfo> friends,
    Color primary,
    bool isWide,
  ) {
    final beans = <_ContactBean>[];
    for (final friend in friends) {
      final name = _displayName(friend);
      String pinyin = PinyinHelper.getPinyinE(name);
      if (pinyin.isEmpty) pinyin = friend.userID;
      String tag = pinyin[0].toUpperCase();
      if (!RegExp('[A-Z]').hasMatch(tag)) tag = '#';
      beans.add(_ContactBean(tagIndex: tag, friend: friend));
    }
    SuspensionUtil.sortListBySuspensionTag(beans);
    SuspensionUtil.setShowSuspensionStatus(beans);

    return KCard(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      padding: EdgeInsets.zero,
      child: AzListView(
        data: beans,
        itemCount: beans.length,
        physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
        indexBarData: isWide
            ? const <String>[]
            : SuspensionUtil.getTagIndexList(beans)
                .where((e) => e != '@')
                .toList(),
        itemBuilder: (context, index) {
          final friend = beans[index].friend;
          return Column(
            children: [
              if (beans[index].isShowSuspension)
                _buildSuspensionHeader(beans[index].tagIndex),
              ContactTile(
                friend: friend,
                displayName: _displayName(friend),
                onlineStatus: _statusOf(friend.userID),
                onTap: () => _openContact(friend),
              ),
            ],
          );
        },
        susItemBuilder: (context, index) =>
            _buildSuspensionHeader(beans[index].tagIndex),
      ),
    );
  }

  Widget _buildDetailPanel(Color primary) {
    final friend = _selected;
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: friend == null
            ? KEmptyState(
                icon: Icons.perm_contact_calendar_outlined,
                title: TIM_t('选择一个联系人查看详情'),
                primary: primary,
              )
            : KCard(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    SizedBox(
                      width: 72,
                      height: 72,
                      child: Avatar(
                        faceUrl: friend.userProfile?.faceUrl ?? '',
                        showName: _displayName(friend),
                        onlineStatus: _statusOf(friend.userID),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      _displayName(friend),
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: AppColors.onSurfaceOf(context),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'ID: ${friend.userID}',
                      style: TextStyle(fontSize: 13, color: AppColors.weakTextOf(context)),
                    ),
                    const SizedBox(height: 24),
                    SizedBox(
                      width: 160,
                      child: KPrimaryButton(
                        label: TIM_t('查看资料'),
                        color: primary,
                        onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => UserProfile(userID: friend.userID),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Provider.of<DefaultThemeData>(context).theme;
    final primary = theme.primaryColor ?? CommonColor.primaryColor;
    final isWide = TUIKitScreenUtils.getFormFactor(context) == DeviceType.Desktop;

    return ChangeNotifierProvider.value(
      value: _model,
      child: Consumer<TUIFriendShipViewModel>(
        builder: (context, model, _) {
          final friends = model.friendList ?? <V2TimFriendInfo>[];
          final lower = _keyword.toLowerCase();
          final visible = lower.isEmpty
              ? friends
              : friends.where((e) {
                  final name = _displayName(e).toLowerCase();
                  return name.contains(lower) ||
                      e.userID.toLowerCase().contains(lower) ||
                      (e.userProfile?.selfSignature ?? '').toLowerCase().contains(lower);
                }).toList();

          final list = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildSearchBar(primary),
              QuickEntries(
                primary: primary,
                entries: [
                  QuickEntry(
                    icon: Icons.person_add_alt,
                    title: TIM_t('新的联系人'),
                    count: model.friendApplicationAmount,
                    onTap: _openNewContact,
                  ),
                  QuickEntry(
                    icon: Icons.forum_outlined,
                    title: TIM_t('我的群聊'),
                    count: model.groupList.length,
                    onTap: _openGroupList,
                  ),
                  QuickEntry(
                    icon: Icons.block_outlined,
                    title: TIM_t('黑名单'),
                    count: model.blockList.length,
                    onTap: _openBlackList,
                  ),
                ],
              ),
              Expanded(
                child: visible.isEmpty
                    ? KEmptyState(
                        icon: lower.isEmpty
                            ? Icons.people_outline
                            : Icons.search_off,
                        title: lower.isEmpty
                            ? TIM_t('还没有联系人')
                            : TIM_t('没有找到匹配的联系人'),
                        subtitle: lower.isEmpty
                            ? TIM_t('添加好友，开始聊天')
                            : null,
                        actionLabel: lower.isEmpty ? TIM_t('添加好友') : null,
                        onAction: lower.isEmpty ? _openAddFriend : null,
                        primary: primary,
                      )
                    : _buildFriendList(visible, primary, isWide),
              ),
            ],
          );

          if (!isWide) return list;

          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(width: 380, child: list),
              VerticalDivider(width: 1, color: AppColors.dividerOf(context)),
              _buildDetailPanel(primary),
            ],
          );
        },
      ),
    );
  }
}

class _ContactBean extends ISuspensionBean {
  final V2TimFriendInfo friend;
  final String tagIndex;

  _ContactBean({required this.friend, required this.tagIndex});

  @override
  String getSuspensionTag() => tagIndex;
}
