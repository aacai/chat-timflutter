import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:tencent_chat_i18n_tool/tencent_chat_i18n_tool.dart';
import 'package:tencent_cloud_chat_demo/src/provider/theme.dart';
import 'package:tencent_cloud_chat_demo/src/user_profile.dart';
import 'package:tencent_cloud_chat_demo/src/widgets/keeda_components.dart';
import 'package:tencent_cloud_chat_demo/utils/app_colors.dart';
import 'package:tencent_cloud_chat_demo/utils/app_navigation.dart';
import 'package:tencent_cloud_chat_demo/utils/toast.dart';
import 'package:tencent_cloud_chat_sdk/models/v2_tim_friend_info.dart'
    if (dart.library.html) 'package:tencent_cloud_chat_sdk/web/compatible_models/v2_tim_friend_info.dart';
import 'package:tencent_cloud_chat_uikit/business_logic/view_models/tui_friendship_view_model.dart';
import 'package:tencent_cloud_chat_uikit/data_services/services_locatar.dart';
import 'package:tencent_cloud_chat_uikit/theme/color.dart';
import 'package:tencent_cloud_chat_uikit/ui/utils/screen_utils.dart';
import 'package:tencent_cloud_chat_uikit/ui/widgets/avatar.dart';

class BlackList extends StatefulWidget {
  const BlackList({Key? key}) : super(key: key);

  @override
  State<BlackList> createState() => _BlackListState();
}

class _BlackListState extends State<BlackList> {
  final TUIFriendShipViewModel _model =
      serviceLocator<TUIFriendShipViewModel>();
  final TextEditingController _searchController = TextEditingController();
  final Set<String> _removing = <String>{};
  String _keyword = '';

  @override
  void initState() {
    super.initState();
    _model.loadBlockListData();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String _displayName(V2TimFriendInfo info) {
    final remark = info.friendRemark ?? '';
    if (remark.isNotEmpty) return remark;
    final nick = info.userProfile?.nickName ?? '';
    return nick.isNotEmpty ? nick : info.userID;
  }

  Future<void> _remove(V2TimFriendInfo info) async {
    if (_removing.contains(info.userID)) return;
    setState(() => _removing.add(info.userID));
    try {
      final res = await _model.deleteFromBlockList([info.userID]);
      if (res != null) {
        ToastUtils.toast(TIM_t('已移出黑名单'));
        await _model.loadBlockListData();
      }
    } finally {
      if (mounted) setState(() => _removing.remove(info.userID));
    }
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
                  hintText: TIM_t('搜索黑名单'),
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

  Widget _buildItem(V2TimFriendInfo info, Color primary) {
    final name = _displayName(info);
    final busy = _removing.contains(info.userID);
    return KCard(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      child: Row(
        children: [
          InkWell(
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => UserProfile(userID: info.userID),
                ),
              );
            },
            child: SizedBox(
              width: 46,
              height: 46,
              child: Avatar(
                faceUrl: info.userProfile?.faceUrl ?? '',
                showName: name,
              ),
            ),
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
                  'ID: ${info.userID}',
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
          const SizedBox(width: 8),
          KOutlineButton(
            busy: busy,
            label: TIM_t('移出'),
            onPressed: () => _remove(info),
            color: primary,
          ),
        ],
      ),
    );
  }

  Widget _buildBody(Color primary, bool hasKeyword) {
    return ChangeNotifierProvider.value(
      value: _model,
      child: Consumer<TUIFriendShipViewModel>(
        builder: (context, model, _) {
          final all = model.blockList;
          final lower = _keyword.toLowerCase();
          final list = lower.isEmpty
              ? all
              : all.where((e) {
                  return _displayName(e).toLowerCase().contains(lower) ||
                      e.userID.toLowerCase().contains(lower);
                }).toList();
          if (list.isEmpty) {
            return KEmptyState(
              icon: hasKeyword ? Icons.search_off : Icons.block_outlined,
              title: hasKeyword ? TIM_t('没有找到匹配的用户') : TIM_t('黑名单是空的'),
              subtitle: hasKeyword ? null : TIM_t('被拉黑的用户不会出现在这里'),
              primary: primary,
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.only(bottom: 16),
            itemCount: list.length,
            itemBuilder: (context, index) => _buildItem(list[index], primary),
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
        children: [AppBackBar(title: TIM_t('黑名单')), Expanded(child: content())],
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
          TIM_t('黑名单'),
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w600,
            color: AppColors.onSurfaceOf(context),
          ),
        ),
      ),
      body: content(),
    );
  }
}
