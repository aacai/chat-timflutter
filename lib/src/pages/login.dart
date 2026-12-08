// ignore_for_file: unused_import, avoid_print

import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:tencent_cloud_chat_demo/utils/app_colors.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tencent_calls_uikit/tencent_calls_uikit.dart';
import 'package:tencent_chat_i18n_tool/tencent_chat_i18n_tool.dart';
import 'package:tencent_cloud_chat_demo/config.dart';
import 'package:tencent_cloud_chat_demo/src/pages/home_page.dart';
import 'package:tencent_cloud_chat_demo/src/pages/privacy/privacy_webview.dart';
import 'package:tencent_cloud_chat_demo/src/provider/theme.dart';
import 'package:tencent_cloud_chat_demo/src/routes.dart';
import 'package:tencent_cloud_chat_demo/utils/GenerateTestUserSig.dart';
import 'package:tencent_cloud_chat_demo/utils/auto_login_store.dart';
import 'package:tencent_cloud_chat_demo/utils/commonUtils.dart';
import 'package:tencent_cloud_chat_demo/utils/secure_channel/encryption_service.dart';
import 'package:tencent_cloud_chat_demo/utils/toast.dart';
import 'package:tencent_cloud_chat_uikit/tencent_cloud_chat_uikit.dart';
import 'package:tencent_cloud_chat_uikit/theme/color.dart';

class LoginPage extends StatelessWidget {
  final Function? initIMSDK;
  const LoginPage({Key? key, this.initIMSDK}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return WillPopScope(
        onWillPop: () async {
          return false;
        },
        child: Scaffold(
          body: AppLayout(initIMSDK: initIMSDK),
          // 移动端弹键盘时要上推布局，否则输入框被遮挡；
          // 桌面端没有软键盘，这个属性无副作用。
          resizeToAvoidBottomInset: true,
        ));
  }
}

class AppLayout extends StatelessWidget {
  final Function? initIMSDK;
  const AppLayout({Key? key, this.initIMSDK}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        // 宽屏（桌面/平板）左右分栏，窄屏（手机）上下结构。
        final isWide = constraints.maxWidth >= 900;
        if (isWide) {
          return Row(
            children: [
              const Expanded(flex: 5, child: AppLogo()),
              Expanded(
                flex: 4,
                child: LoginForm(initIMSDK: initIMSDK),
              ),
            ],
          );
        }
        return Column(
          children: [
            const AppLogo(compact: true),
            Expanded(
              child: LoginForm(initIMSDK: initIMSDK),
            ),
          ],
        );
      },
    );
  }
}

class AppLogo extends StatelessWidget {
  /// true：窄屏顶部品牌头；false：宽屏左侧整栏品牌区。
  final bool compact;
  const AppLogo({Key? key, this.compact = false}) : super(key: key);

  Widget _mark(BuildContext context, bool compact, bool isDark) {
    final border = AppColors.dividerOf(context);
    return Container(
      width: compact ? 42 : 56,
      height: compact ? 42 : 56,
      padding: EdgeInsets.all(compact ? 9 : 12),
      decoration: BoxDecoration(
        color: AppColors.elevatedSurfaceOf(context),
        borderRadius: BorderRadius.circular(compact ? 12 : 16),
        border: Border.all(color: border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(isDark ? 0.24 : 0.05),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Image.asset(
        "assets/logo_transparent.png",
        fit: BoxFit.contain,
      ),
    );
  }

  Widget _feature(
    BuildContext context,
    IconData icon,
    String label,
    Color primary,
    Color onSurface,
    Color border,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: primary.withOpacity(0.06),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: primary),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(fontSize: 12, color: onSurface),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Provider.of<DefaultThemeData>(context).theme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primary = theme.primaryColor ?? CommonColor.primaryColor;
    final surface = AppColors.surfaceOf(context);
    final onSurface = AppColors.onSurfaceOf(context);
    final weak = AppColors.weakTextOf(context);
    final border = AppColors.dividerOf(context);

    final title = Text(
      "可达",
      style: TextStyle(
        color: onSurface,
        fontSize: compact ? 19 : 34,
        fontWeight: FontWeight.w700,
        letterSpacing: compact ? 0.5 : 1,
      ),
    );

    final subtitle = Text(
      TIM_t("端到端加密的团队沟通工具"),
      style: TextStyle(color: weak, fontSize: compact ? 11.5 : 14),
    );

    if (compact) {
      return Container(
        width: double.infinity,
        padding: EdgeInsets.only(
          top: MediaQuery.of(context).padding.top + 20,
          bottom: 16,
          left: 24,
          right: 24,
        ),
        color: surface,
        child: Row(
          children: [
            _mark(context, true, isDark),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  title,
                  const SizedBox(height: 2),
                  subtitle,
                ],
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      color: surface,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 48),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _mark(context, false, isDark),
              const SizedBox(height: 24),
              title,
              const SizedBox(height: 10),
              subtitle,
              const SizedBox(height: 32),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  _feature(context, Icons.lock_outlined,
                      TIM_t("端到端加密"), primary, onSurface, border),
                  _feature(context, Icons.bolt_outlined,
                      TIM_t("消息秒达"), primary, onSurface, border),
                  _feature(context, Icons.insert_drive_file_outlined,
                      TIM_t("文件安全传输"), primary, onSurface, border),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class LoginForm extends StatefulWidget {
  final Function? initIMSDK;
  const LoginForm({Key? key, required this.initIMSDK}) : super(key: key);

  @override
  _LoginFormState createState() => _LoginFormState();
}

class _LoginFormState extends State<LoginForm> {
  final CoreServicesImpl coreInstance = TIMUIKitCore.getInstance();

  static const String _termsUrl =
      'https://web.sdk.qcloud.com/document/Tencent-IM-User-Agreement.html';
  static const String _privacyUrl =
      'https://privacy.qq.com/document/preview/1cfe904fb7004b8ab1193a55857f7272';

  String userID = 'n';
  final TextEditingController _userIdController = TextEditingController(text: 'n');
  bool _autoLogin = true;
  String? _loginError;

  @override
  initState() {
    super.initState();
    checkFirstEnter();
    loadSavedUserInfo();
    if (widget.initIMSDK != null) {
      widget.initIMSDK!();
    }
  }

  TextSpan webViewLink(String title, String url) {
    final theme = Provider.of<DefaultThemeData>(context, listen: false).theme;
    final color = theme.primaryColor ?? CommonColor.primaryColor;
    return TextSpan(
      text: TIM_t(title),
      style: TextStyle(color: color),
      recognizer: TapGestureRecognizer()
        ..onTap = () {
          Navigator.push(context, MaterialPageRoute(builder: (context) => PrivacyDocument(title: title, url: url)));
        },
    );
  }

  void checkFirstEnter() async {
    Future<SharedPreferences> _prefs = SharedPreferences.getInstance();
    SharedPreferences prefs = await _prefs;
    String? firstTime = prefs.getString("firstTime");
    if (firstTime != null && firstTime == "true") {
      return;
    }
    // 读取 SharedPreferences 是异步的，这期间页面可能已经被卸载，
    // 此时再弹窗等于往已 dispose 的 Navigator 里塞路由。
    if (!mounted) {
      return;
    }
    showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        final theme = Provider.of<DefaultThemeData>(dialogContext).theme;
        final primary = theme.primaryColor ?? CommonColor.primaryColor;
        final surface = AppColors.elevatedSurfaceOf(dialogContext);
        final onSurface = AppColors.onSurfaceOf(dialogContext);
        final weak = AppColors.weakTextOf(dialogContext);
        final border = AppColors.dividerOf(dialogContext);

        return Dialog(
          backgroundColor: surface,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(28, 28, 28, 22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: primary.withOpacity(0.08),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: border),
                    ),
                    child: Image.asset(
                      "assets/logo_transparent.png",
                      fit: BoxFit.contain,
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    TIM_t("隐私与安全"),
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: onSurface,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text.rich(
                    TextSpan(
                      style:
                          TextStyle(fontSize: 13.5, height: 1.6, color: weak),
                      children: [
                        TextSpan(
                          text: TIM_t(
                            "欢迎使用可达。我们采用端到端加密保护你的消息与文件，只有你和对话对象能够读取内容。继续使用前，请阅读并同意",
                          ),
                        ),
                        webViewLink("《用户协议》", _termsUrl),
                        TextSpan(text: TIM_t("和")),
                        webViewLink("《隐私政策》", _privacyUrl),
                        TextSpan(text: TIM_t("。")),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: () => exit(0),
                        child: Text(
                          TIM_t("不同意并退出"),
                          style: TextStyle(color: weak, fontSize: 13),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: primary,
                          foregroundColor: AppColors.onPrimary,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 14,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: () {
                          prefs.setString("firstTime", "true");
                          Navigator.of(dialogContext).pop(true);
                        },
                        child: Text(TIM_t("同意并继续")),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  void loadSavedUserInfo() async {
    // 退出登录会清掉保存的用户名，这里读不到就说明上一次是主动退出或已被踢下线。
    final savedUserID = await AutoLoginStore.savedUserID();
    final enabled = await AutoLoginStore.isEnabled();
    final autoLoginUserID = await AutoLoginStore.usableUserID();
    if (!mounted) {
      return;
    }
    setState(() {
      _autoLogin = enabled;
      if (savedUserID != null && savedUserID.isNotEmpty) {
        userID = savedUserID;
        _userIdController.text = savedUserID;
      }
    });

    if (autoLoginUserID == null) {
      return;
    }
    Future.delayed(const Duration(milliseconds: 500), () {
      if (mounted) {
        userLogin();
      }
    });
  }

  Future<void> saveUserInfo() async {
    await AutoLoginStore.save(userID.trim(), enabled: _autoLogin);
  }

  /// 自动登录失败时关掉开关但保留用户名，否则被踢下线会形成登录-被踢死循环。
  Future<void> _disableAutoLogin() async {
    await AutoLoginStore.disable();
    if (mounted) {
      setState(() {
        _autoLogin = false;
      });
    }
  }

  directToHomePage() {
    Routes().directToHomePage();
  }

  bool _isLoggingIn = false;

  userLogin() async {
    if (_isLoggingIn) {
      return;
    }
    if (userID.trim() == '') {
      ToastUtils.toast(TIM_t("请输入用户名"));
      return;
    }

    String key = IMDemoConfig.key;
    int sdkAppId = IMDemoConfig.sdkAppID;
    if (key == "" || sdkAppId == 0) {
      ToastUtils.toast(TIM_t("请在 im_credentials.dart 中输入 sdkAppID 和 key"));
      return;
    }
    if (!mounted) {
      return;
    }
    setState(() {
      _loginError = null;
    });
    _isLoggingIn = true;
    try {
      GenerateTestUserSig generateTestUserSig = GenerateTestUserSig(
        sdkappid: sdkAppId,
        key: key,
      );

      String userSig = generateTestUserSig.genSig(identifier: userID, expire: 99999);

      // 音视频通话 TUICallKit 在桌面端（macOS/Windows）支持有限，login 可能抛错，
      // 这里隔离它，失败不能阻塞 IM 登录本身，否则整个登录都会失败。
      try {
        await TUICallKit.instance.login(sdkAppId, userID, userSig);
      } catch (callKitError) {
        debugPrint("TUICallKit login skipped: $callKitError");
      }

      var data = await coreInstance.login(
        userID: userID,
        userSig: userSig,
      );
      if (data.code != 0) {
        final option1 = data.desc;
        final msg = TIM_t_para("登录失败{{option1}}", "登录失败$option1")(option1: option1);
        if (!mounted) {
          return;
        }
        setState(() {
          _loginError = msg;
        });
        ToastUtils.toast(msg);
        // 自动登录失败不再保留开关，交给用户手动登录，避免反复弹登录失败。
        await _disableAutoLogin();
        return;
      }

      // 登录成功后才落盘登录态，保存失败不影响本次会话。
      await saveUserInfo();

      // 生成并发布端到端加密身份公钥（个人签名），供对端取用。
      await EncryptionService.instance.init();

      directToHomePage();
    } catch (e, s) {
      // 登录过程抛异常（网络/SDK 等）时静默失败无提示，这里显式暴露原因。
      debugPrint("login failed: $e\n$s");
      final msg = "登录失败：$e";
      if (mounted) {
        setState(() {
          _loginError = msg;
        });
      }
      ToastUtils.toast(msg);
    } finally {
      _isLoggingIn = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Provider.of<DefaultThemeData>(context).theme;
    final primary = theme.primaryColor ?? CommonColor.primaryColor;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surface = AppColors.elevatedSurfaceOf(context);
    final onSurface = AppColors.onSurfaceOf(context);
    final weak = AppColors.weakTextOf(context);
    final border = AppColors.dividerOf(context);
    final isWide = MediaQuery.of(context).size.width >= 900;

    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.symmetric(
          horizontal: isWide ? 48 : 24,
          vertical: 24,
        ).copyWith(bottom: MediaQuery.of(context).viewInsets.bottom + 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 430),
          child: Container(
            padding: const EdgeInsets.fromLTRB(28, 30, 28, 26),
            decoration: BoxDecoration(
              color: surface,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: border),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(isDark ? 0.32 : 0.05),
                  blurRadius: 28,
                  offset: const Offset(0, 12),
                ),
              ],
            ),
            child: Form(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: primary.withOpacity(0.08),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: border),
                        ),
                        child: Image.asset(
                          "assets/logo_transparent.png",
                          fit: BoxFit.contain,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              TIM_t("欢迎回来"),
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w700,
                                color: onSurface,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              TIM_t("登录以继续"),
                              style: TextStyle(fontSize: 12.5, color: weak),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 28),
                  Text(
                    TIM_t("账号"),
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: onSurface,
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _userIdController,
                    autofocus: false,
                    style: TextStyle(color: onSurface, fontSize: 15),
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => userLogin(),
                    decoration: InputDecoration(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 15,
                      ),
                      hintText: TIM_t("请输入用户名"),
                      hintStyle: TextStyle(fontSize: 14, color: weak),
                      filled: true,
                      fillColor: AppColors.inputFillOf(context),
                      prefixIcon: Icon(Icons.person_outline, size: 18, color: weak),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(13),
                        borderSide: BorderSide(color: border),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(13),
                        borderSide: BorderSide(color: border),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(13),
                        borderSide: BorderSide(color: primary, width: 1.5),
                      ),
                    ),
                    keyboardType: TextInputType.text,
                    onChanged: (v) {
                      setState(() {
                        userID = v;
                      });
                    },
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      SizedBox(
                        width: 20,
                        height: 20,
                        child: Checkbox(
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
                          value: _autoLogin,
                          activeColor: primary,
                          side: BorderSide(color: border),
                          onChanged: (bool? value) {
                            setState(() {
                              _autoLogin = value ?? false;
                            });
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        TIM_t("自动登录"),
                        style: TextStyle(fontSize: 13, color: weak),
                      ),
                    ],
                  ),
                  if (_loginError != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 14),
                      child: Text(
                        _loginError!,
                        style: const TextStyle(
                          color: Color(0xFFE5484D),
                          fontSize: 13,
                        ),
                      ),
                    ),
                  const SizedBox(height: 24),
                  SizedBox(
                    height: 50,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: primary,
                        foregroundColor: AppColors.onPrimary,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onPressed: _isLoggingIn ? null : userLogin,
                      child: _isLoggingIn
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                color: AppColors.onPrimary,
                                strokeWidth: 2,
                              ),
                            )
                          : Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  TIM_t("登录"),
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                const Icon(Icons.arrow_forward_rounded, size: 16),
                              ],
                            ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Center(
                    child: Text(
                      TIM_t("首次登录将自动创建账号"),
                      style: TextStyle(fontSize: 11.5, color: weak),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Center(
                    child: Text.rich(
                      TextSpan(
                        style: TextStyle(fontSize: 11, color: weak),
                        children: [
                          TextSpan(text: TIM_t("继续即表示同意")),
                          webViewLink("《用户协议》", _termsUrl),
                          TextSpan(text: TIM_t("和")),
                          webViewLink("《隐私政策》", _privacyUrl),
                        ],
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
