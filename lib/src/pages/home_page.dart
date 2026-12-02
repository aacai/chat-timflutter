// ignore_for_file: prefer_typing_uninitialized_variables, avoid_print

import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:tencent_cloud_chat_demo/utils/app_colors.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:provider/provider.dart';
import 'package:tencent_chat_i18n_tool/tencent_chat_i18n_tool.dart';
import 'package:tencent_calls_uikit/tencent_calls_uikit.dart';
import 'package:tencent_cloud_chat_demo/src/add_friend.dart';
import 'package:tencent_cloud_chat_demo/src/add_group.dart';
import 'package:tencent_cloud_chat_demo/src/chat.dart';
import 'package:tencent_cloud_chat_demo/config.dart';
import 'package:tencent_cloud_chat_demo/src/contact.dart';
import 'package:tencent_cloud_chat_demo/src/conversation.dart';
import 'package:tencent_cloud_chat_demo/src/create_group.dart';
import 'package:tencent_cloud_chat_demo/src/create_group_introduction.dart';
import 'package:tencent_cloud_chat_demo/src/profile.dart';
import 'package:tencent_cloud_chat_demo/src/provider/local_setting.dart';
import 'package:tencent_cloud_chat_demo/src/provider/login_user_Info.dart';
import 'package:tencent_cloud_chat_demo/src/provider/theme.dart';
import 'package:tencent_cloud_chat_demo/src/tencent_page.dart';
import 'package:tencent_cloud_chat_push/tencent_cloud_chat_push.dart';
import 'package:tencent_cloud_chat_sdk/manager/v2_tim_manager.dart';
import 'package:tencent_cloud_chat_sdk/models/v2_tim_conversation.dart'
    if (dart.library.html) 'package:tencent_cloud_chat_sdk/web/compatible_models/v2_tim_conversation.dart';
import 'package:tencent_cloud_chat_sdk/tencent_im_sdk_plugin.dart';
import 'package:tencent_cloud_chat_uikit/tencent_cloud_chat_uikit.dart';
import 'package:tencent_cloud_chat_uikit/theme/color.dart';
import 'package:tencent_cloud_chat_uikit/ui/controller/tim_uikit_chat_controller.dart';
import 'package:tencent_cloud_chat_uikit/ui/controller/tim_uikit_conversation_controller.dart';
import 'package:tencent_cloud_chat_uikit/ui/utils/platform.dart';

/// 首页
class HomePage extends StatefulWidget {
  final int pageIndex;

  const HomePage({Key? key, this.pageIndex = 0}) : super(key: key);

  @override
  State<StatefulWidget> createState() => HomePageState();
}

class HomePageState extends State<HomePage> {
  bool hasInit = false;
  var subscription;
  bool hasInternet = true;
  int currentIndex = 0;
  final V2TIMManager _sdkInstance = TIMUIKitCore.getSDKInstance();
  final TIMUIKitConversationController _conversationController =
      TIMUIKitConversationController();
  final TIMUIKitChatController _timuiKitChatController =
      TIMUIKitChatController();
  String pageName = "";
  bool isNeedMoveToConversation = false;

  getLoginUserInfo() async {
    if (PlatformUtils().isWeb) {
      return;
    }
    final res = await _sdkInstance.getLoginUser();
    if (res.code == 0) {
      final result = await _sdkInstance.getUsersInfo(userIDList: [res.data!]);

      if (result.code == 0) {
        Provider.of<LoginUserInfo>(context, listen: false)
            .setLoginUserInfo(result.data![0]);
      }
    }
  }

  _initCallKit() async {
    final TUICallKit _callKit = TUICallKit.instance;
    _callKit.enableFloatWindow(true);
  }

  @override
  initState() {
    super.initState();
    currentIndex = widget.pageIndex;
    _initPush();
    _initCallKit();
    setState(() {});
    getLoginUserInfo();
  }

  _initPush() {
    if (PlatformUtils().isMobile) {
      TencentCloudChatPush().setApnsCertificateID(apnsCertificateID: 34290);
      TencentCloudChatPush().registerPush(
        onNotificationClicked: _handleClickNotification,
        apnsCertificateID: 34290,
      );
    }
  }

  void _handleClickNotification(
      {required String ext, String? groupID, String? userID}) async {
    final conversationID = TencentUtils.checkString(groupID) != null
        ? "group_$groupID"
        : "c2c_$userID";
    final targetConversationRes = await TencentImSDKPlugin.v2TIMManager
        .getConversationManager()
        .getConversation(conversationID: conversationID);

    V2TimConversation? targetConversation = targetConversationRes.data;

    if (targetConversation != null) {
      Future.delayed(const Duration(milliseconds: 100), () {
        Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => Chat(
                selectedConversation: targetConversation,
              ),
            ));
      });
    }
  }

  @override
  dispose() {
    super.dispose();
  }

  Map<int, String> pageTitle(LocalSetting localSetting) {
    final String connectText =
        localSetting.connectStatus == ConnectStatus.connecting
            ? TIM_t("连接中...")
            : TIM_t("连接失败");
    return {
      0: localSetting.connectStatus == ConnectStatus.success
          ? TIM_t("消息")
          : connectText,
      1: TIM_t("通讯录"),
      2: TIM_t("我的"),
    };
  }

  List<NavigationBarData> getBottomNavigatorList(BuildContext context, theme) {
    final List<NavigationBarData> bottomNavigatorList = [
      NavigationBarData(
        widget: Conversation(
          key: conversationKey,
          conversationController: _conversationController,
        ),
        title: TIM_t("消息"),
        selectedIcon: Stack(
          clipBehavior: Clip.none,
          children: [
            ColorFiltered(
              child: Image.asset(
                "assets/chat_active.png",
                width: 24,
                height: 24,
              ),
              colorFilter: ColorFilter.mode(
                  theme.primaryColor ?? CommonColor.primaryColor,
                  BlendMode.srcATop),
            ),
            Positioned(
              top: -5,
              right: -6,
              child: UnconstrainedBox(
                child: TIMUIKitConversationTotalUnread(width: 16, height: 16),
              ),
            )
          ],
        ),
        unselectedIcon: Stack(
          clipBehavior: Clip.none,
          children: [
            Image.asset(
              "assets/chat.png",
              width: 24,
              height: 24,
            ),
            Positioned(
              top: -5,
              right: -6,
              child: UnconstrainedBox(
                child: TIMUIKitConversationTotalUnread(width: 16, height: 16),
              ),
            )
          ],
        ),
      ),
      NavigationBarData(
        widget: const Contact(),
        title: TIM_t("通讯录"),
        selectedIcon: Stack(
          clipBehavior: Clip.none,
          children: [
            ColorFiltered(
              child: Image.asset(
                "assets/contact_active.png",
                width: 24,
                height: 24,
              ),
              colorFilter: ColorFilter.mode(
                  theme.primaryColor ?? CommonColor.primaryColor,
                  BlendMode.srcATop),
            ),
            const Positioned(
              top: -5,
              right: -6,
              child: UnconstrainedBox(
                child: TIMUIKitUnreadCount(
                  width: 16,
                  height: 16,
                ),
              ),
            )
          ],
        ),
        unselectedIcon: Stack(
          clipBehavior: Clip.none,
          children: [
            Image.asset(
              "assets/contact.png",
              width: 24,
              height: 24,
            ),
            const Positioned(
              top: -5,
              right: -6,
              child: UnconstrainedBox(
                child: TIMUIKitUnreadCount(
                  width: 16,
                  height: 16,
                ),
              ),
            )
          ],
        ),
      ),
      NavigationBarData(
        widget: const MyProfile(),
        title: TIM_t("我的"),
        selectedIcon: ColorFiltered(
            child: Image.asset(
              "assets/profile_active.png",
              width: 24,
              height: 24,
            ),
            colorFilter: ColorFilter.mode(
                theme.primaryColor ?? CommonColor.primaryColor,
                BlendMode.srcATop)),
        unselectedIcon: Image.asset(
          "assets/profile.png",
          width: 24,
          height: 24,
        ),
      ),
    ];

    return bottomNavigatorList;
  }

  List<NavigationBarData> bottomNavigatorList(theme) {
    return getBottomNavigatorList(context, theme);
  }

  ///关闭
  close() {
    Navigator.of(context).pop();
  }

  Widget? getTitle(LocalSetting localSetting) {
    final theme = Provider.of<DefaultThemeData>(context).theme;
    return Text(
      pageTitle(localSetting)[currentIndex]!,
      style: TextStyle(
        color: theme.darkTextColor,
        fontSize: 19,
        fontWeight: FontWeight.w700,
      ),
    );
  }

  _handleTapTooltipItem(String id) {
    switch (id) {
      case "addFriend":
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (context) => const AddFriend(),
          ),
        );
        break;
      case "addGroup":
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (context) => const AddGroup(),
          ),
        );
        break;
      case "createConv":
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (context) => const CreateGroup(
              convType: GroupTypeForUIKit.single,
            ),
          ),
        );
        break;
      case "createGroup":
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (context) => const CreateGroupIntroduction(),
          ),
        );
        break;
    }
  }

  List<(IconData, String, String)> get _quickActions {
    if (currentIndex == 1) {
      return const [
        (Icons.person_add_alt_1, '添加好友', 'addFriend'),
        (Icons.group_add_outlined, '添加群聊', 'addGroup'),
      ];
    }
    return const [
      (Icons.chat_bubble_outline, '发起会话', 'createConv'),
      (Icons.group_add_outlined, '创建群聊', 'createGroup'),
    ];
  }

  void _showTooltip(BuildContext context) {
    final actions = _quickActions;
    showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: TIM_t('关闭'),
      barrierColor: Colors.transparent,
      transitionDuration: const Duration(milliseconds: 180),
      pageBuilder: (dialogContext, animation, secondaryAnimation) {
        final top = MediaQuery.of(dialogContext).padding.top + 54;
        return Stack(
          children: [
            Positioned(
              top: top,
              right: 12,
              child: _QuickActionMenu(
                actions: actions,
                onSelected: (id) {
                  Navigator.of(dialogContext).pop();
                  _handleTapTooltipItem(id);
                },
              ),
            ),
          ],
        );
      },
      transitionBuilder: (dialogContext, animation, secondaryAnimation, child) {
        final curve = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic);
        return FadeTransition(
          opacity: curve,
          child: Align(
            alignment: Alignment.topRight,
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.92, end: 1.0).animate(curve),
              child: child,
            ),
          ),
        );
      },
    );
  }

  //如果点击的导航页不是当前项，切换
  void _changePage(int index, BuildContext context) {
    if (index != currentIndex) {
      setState(() {
        currentIndex = index;
        if (index == 1) {
          pageName = 'concat';
        }
        if (index == 2) {
          pageName = 'userProfile';
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final LocalSetting localSetting = Provider.of<LocalSetting>(context);
    ScreenUtil.init(
      context,
      designSize: const Size(750, 1624),
      minTextAdapt: true,
    );
    final theme = Provider.of<DefaultThemeData>(context).theme;
    return TencentPage(
        child: Scaffold(
            appBar: AppBar(
              // 原来是大面积蓝紫渐变 + 白色标题，改为浅色底 + 主题色标题，
              // 右下角换成圆形「+」，整体更接近主流 IM 的清爽风格。
              elevation: 0,
              scrolledUnderElevation: 0,
              shadowColor: Colors.transparent,
              automaticallyImplyLeading: false,
              leading: null,
              centerTitle: false,
              titleSpacing: 16,
              backgroundColor: theme.weakBackgroundColor,
              title: getTitle(localSetting),
              shape: Border(
                bottom:
                    BorderSide(color: theme.weakDividerColor ?? const Color(0x1F000000), width: 0.5),
              ),
              actions: [
                if ([0, 1].contains(currentIndex))
                  Builder(builder: (BuildContext c) {
                    return Padding(
                      padding: const EdgeInsets.only(right: 12),
                      child: InkWell(
                        onTap: () {
                          _showTooltip(c);
                        },
                        borderRadius: BorderRadius.circular(22),
                        child: Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: (theme.primaryColor ?? CommonColor.primaryColor)
                                .withOpacity(0.10),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.add,
                            size: 20,
                            color:
                                theme.primaryColor ?? CommonColor.primaryColor,
                          ),
                        ),
                      ),
                    );
                  })
              ],
            ),
            body: IndexedStack(
              index: currentIndex,
              children:
                  bottomNavigatorList(theme).map((res) => res.widget!).toList(),
            ),
            bottomNavigationBar: _FloatingBottomBar(
              items: bottomNavigatorList(theme),
              currentIndex: currentIndex,
              primary: theme.primaryColor ?? CommonColor.primaryColor,
              onTap: (index) {
                _changePage(index, context);
                if (isNeedMoveToConversation && index == 0 && currentIndex == 0) {
                  conversationKey.currentState?.scrollToNextUnreadConversation();
                }
                isNeedMoveToConversation = true;
                Future.delayed(const Duration(milliseconds: 300), () {
                  isNeedMoveToConversation = false;
                });
              },
            )),
        name: pageName);
  }
}

/// 底部导航栏数据对象
class NavigationBarData {
  /// 未选择时候的图标
  final Widget unselectedIcon;

  /// 选择后的图标
  final Widget selectedIcon;

  /// 标题内容
  final String title;

  /// 页面组件
  final Widget? widget;

  final ValueChanged<int>? onTap;

  final int? index;

  NavigationBarData(
      {required this.unselectedIcon,
      required this.selectedIcon,
      required this.title,
      this.widget,
      this.onTap,
      this.index});
}

/// iOS 26 风格悬浮导航栏：圆角、半透明毛玻璃、选中态平滑过渡。
class _FloatingBottomBar extends StatelessWidget {
  final List<NavigationBarData> items;
  final int currentIndex;
  final Color primary;
  final ValueChanged<int> onTap;

  const _FloatingBottomBar({
    Key? key,
    required this.items,
    required this.currentIndex,
    required this.primary,
    required this.onTap,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bottomInset = MediaQuery.of(context).padding.bottom;
    const duration = Duration(milliseconds: 240);

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, bottomInset + 10),
      child: SizedBox(
        height: 62,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              decoration: BoxDecoration(
                color: (isDark ? const Color(0xFF1F2023) : Colors.white)
                    .withOpacity(0.62),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(
                  color: (isDark ? Colors.white : Colors.white)
                      .withOpacity(isDark ? 0.10 : 0.75),
                  width: 0.8,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(isDark ? 0.35 : 0.10),
                    blurRadius: 24,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Row(
                children: List.generate(items.length, (index) {
                  final selected = index == currentIndex;
                  return Expanded(
                    child: InkWell(
                      onTap: () => onTap(index),
                      borderRadius: BorderRadius.circular(18),
                      child: AnimatedContainer(
                        duration: duration,
                        curve: Curves.easeOutCubic,
                        margin: const EdgeInsets.symmetric(
                          vertical: 6,
                          horizontal: 2,
                        ),
                        decoration: BoxDecoration(
                          color: selected
                              ? primary.withOpacity(isDark ? 0.20 : 0.12)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            AnimatedScale(
                              scale: selected ? 1.08 : 0.96,
                              duration: duration,
                              curve: Curves.easeOutBack,
                              child: SizedBox(
                                width: 26,
                                height: 26,
                                child: selected
                                    ? items[index].selectedIcon
                                    : items[index].unselectedIcon,
                              ),
                            ),
                            const SizedBox(height: 3),
                            AnimatedDefaultTextStyle(
                              duration: duration,
                              curve: Curves.easeOutCubic,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: selected
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                                color: selected
                                    ? primary
                                    : AppColors.weakTextOf(context),
                              ),
                              child: Text(items[index].title),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 无 scrim 的轻量操作菜单：圆角毛玻璃卡片 + 顶部小箭头。
class _QuickActionMenu extends StatelessWidget {
  final List<(IconData, String, String)> actions;
  final ValueChanged<String> onSelected;

  const _QuickActionMenu({
    Key? key,
    required this.actions,
    required this.onSelected,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final glass = (isDark ? const Color(0xFF26272A) : Colors.white).withOpacity(0.82);
    final primary = Theme.of(context).colorScheme.primary;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          top: -6,
          right: 18,
          child: Transform.rotate(
            angle: 0.785398,
            child: Container(width: 13, height: 13, color: glass),
          ),
        ),
        ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
            child: Container(
              width: 184,
              padding: const EdgeInsets.symmetric(vertical: 6),
              decoration: BoxDecoration(
                color: glass,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: (isDark ? Colors.white : Colors.black)
                      .withOpacity(isDark ? 0.08 : 0.05),
                  width: 0.8,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(isDark ? 0.38 : 0.14),
                    blurRadius: 22,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < actions.length; i++) ...[
                    if (i > 0)
                      Divider(
                        height: 1,
                        thickness: 0.6,
                        indent: 12,
                        endIndent: 12,
                        color: AppColors.dividerOf(context),
                      ),
                    InkWell(
                      onTap: () => onSelected(actions[i].$3),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 11,
                        ),
                        child: Row(
                          children: [
                            Icon(actions[i].$1, size: 18, color: primary),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                TIM_t(actions[i].$2),
                                style: TextStyle(
                                  fontSize: 14,
                                  color: AppColors.onSurfaceOf(context),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
