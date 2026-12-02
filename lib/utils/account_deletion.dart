import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tencent_chat_i18n_tool/tencent_chat_i18n_tool.dart';
import 'package:tencent_cloud_chat_demo/src/routes.dart';
import 'package:tencent_cloud_chat_demo/utils/app_colors.dart';
import 'package:tencent_cloud_chat_demo/utils/auto_login_store.dart';
import 'package:tencent_cloud_chat_demo/utils/request.dart';
import 'package:tencent_cloud_chat_demo/utils/toast.dart';
import 'package:tencent_cloud_chat_uikit/tencent_cloud_chat_uikit.dart';

const Color _dangerColor = Color(0xFFFA5151);

/// 请求注销当前账号：成功返回 null，失败返回可直接展示的错误信息。
Future<String?> deleteCurrentAccount() async {
  final prefs = await SharedPreferences.getInstance();
  final userID = prefs.getString("smsLoginUserID") ?? "";
  final token = prefs.getString("smsLoginToken") ?? "";
  final appID = prefs.getString("sdkAppId") ?? "";

  final response = await appRequest(
    path:
        "/base/v1/auth_users/user_delete?apaasUserId=$userID&userId=$userID&token=$token&apaasAppId=$appID",
    method: "get",
    data: <String, dynamic>{
      "apaasUserId": userID,
      "userId": userID,
      "token": token,
      "apaasAppId": appID,
    },
  );

  final res = response.data;
  if (res == null) return TIM_t("注销失败，请稍后重试");
  if (res['errorCode'] == 0) return null;

  ToastUtils.log(res);
  final message = res['codeStr'] ?? res['errorMessage'];
  return message?.toString() ?? TIM_t("注销失败，请稍后重试");
}

/// 注销成功后退出登录并回到登录页。
Future<void> logoutAfterDeletion() async {
  final res = await TIMUIKitCore.getInstance().logout();
  if (res.code == 0) {
    await AutoLoginStore.clearAll();
    Routes().directToLoginPage();
  }
}

/// 直接弹出注销确认框，无需跳转到独立的注销页面。
/// 返回 true 表示用户确认且注销请求成功。
Future<bool> showDeleteAccountDialog(
  BuildContext context, {
  required String userID,
}) async {
  var loading = false;

  final confirmed = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) {
      return StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            backgroundColor: AppColors.elevatedSurfaceOf(context),
            surfaceTintColor: Colors.transparent,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            titlePadding: const EdgeInsets.fromLTRB(24, 22, 24, 0),
            contentPadding: const EdgeInsets.fromLTRB(24, 16, 24, 4),
            actionsPadding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            title: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: _dangerColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.warning_amber_rounded,
                    color: _dangerColor,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    TIM_t("确认注销账号"),
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                      color: AppColors.onSurfaceOf(context),
                    ),
                  ),
                ),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  TIM_t("注销后，当前账号的所有数据将被永久删除且无法找回，请谨慎操作。"),
                  style: TextStyle(
                    fontSize: 14,
                    height: 1.5,
                    color: AppColors.onSurfaceOf(context),
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.inputFillOf(context),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    TIM_t_para(
                      "当前账号 ID：{{option1}}",
                      "当前账号 ID：$userID",
                    )(option1: userID),
                    style: TextStyle(
                      fontSize: 13,
                      color: AppColors.weakTextOf(context),
                    ),
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed:
                    loading ? null : () => Navigator.of(context).pop(false),
                child: Text(
                  TIM_t("取消"),
                  style: TextStyle(color: AppColors.weakTextOf(context)),
                ),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: _dangerColor,
                  foregroundColor: AppColors.onPrimary,
                  minimumSize: const Size(92, 40),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                onPressed: loading
                    ? null
                    : () async {
                        setDialogState(() => loading = true);
                        final error = await deleteCurrentAccount();
                        if (error == null) {
                          if (dialogContext.mounted) {
                            Navigator.of(dialogContext).pop(true);
                          }
                          return;
                        }
                        if (dialogContext.mounted) {
                          setDialogState(() => loading = false);
                        }
                        ToastUtils.toast(error);
                      },
                child: loading
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppColors.onPrimary,
                        ),
                      )
                    : Text(TIM_t("确认注销")),
              ),
            ],
          );
        },
      );
    },
  );

  if (confirmed != true) return false;
  await logoutAfterDeletion();
  return true;
}
