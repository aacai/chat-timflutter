import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:tencent_chat_i18n_tool/tencent_chat_i18n_tool.dart';
import 'package:tencent_cloud_chat_demo/config.dart';
import 'package:tencent_cloud_chat_demo/src/provider/theme.dart';
import 'package:tencent_cloud_chat_demo/utils/app_colors.dart';
import 'package:tencent_cloud_chat_demo/utils/toast.dart';
import 'package:tencent_cloud_chat_demo/utils/update_service.dart';
import 'package:tencent_cloud_chat_sdk/manager/v2_tim_manager.dart';
import 'package:tencent_cloud_chat_uikit/tencent_cloud_chat_uikit.dart';
import 'package:url_launcher/url_launcher.dart';

const String _projectUrl = 'https://github.com/aacai/chat-timflutter';
const String _termsUrl =
    'https://web.sdk.qcloud.com/document/Tencent-IM-User-Agreement.html';
const String _privacyUrl =
    'https://privacy.qq.com/document/preview/1cfe904fb7004b8ab1193a55857f7272';

class AboutUs extends StatefulWidget {
  final VoidCallback closeFunc;
  const AboutUs({Key? key, required this.closeFunc}) : super(key: key);

  @override
  State<AboutUs> createState() => _AboutUsState();
}

class _AboutUsState extends State<AboutUs> {
  final V2TIMManager sdkInstance = TIMUIKitCore.getSDKInstance();
  String sdkVersion = 'null';

  List<MirrorProbe> _probes = [];
  UpdateMirror? _selectedMirror;
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    _loadSdkVersion();
  }

  Future<void> _loadSdkVersion() async {
    final versionValue = await sdkInstance.getVersion();
    if (!mounted) return;
    setState(() => sdkVersion = versionValue.data ?? 'null');
  }

  Future<void> _openUrl(String url) async {
    final uri = Uri.parse(url);
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<void> _checkUpdate() async {
    if (_checking) return;
    setState(() => _checking = true);
    try {
      final release = await UpdateService.instance.latestRelease();
      final probes = await UpdateService.instance.probeMirrors();
      final preferred = await UpdateService.instance.preferredMirrorPrefix();
      if (!mounted) return;
      setState(() {
        _probes = probes;
        _selectedMirror = UpdateService.instance.pickMirror(probes, preferred);
        _checking = false;
      });
      _showUpdateDialog(release);
    } catch (e) {
      if (!mounted) return;
      setState(() => _checking = false);
      ToastUtils.toast('检查更新失败：$e');
    }
  }

  void _showUpdateDialog(UpdateRelease release) {
    const current = IMDemoConfig.appVersion;
    final hasUpdate = UpdateService.isNewer(release.version, current);
    final asset = UpdateService.instance.bestAsset(release);

    showDialog<void>(
      context: context,
      builder: (dialogContext) {
        final theme = Provider.of<DefaultThemeData>(dialogContext).theme;
        final primary = theme.primaryColor ?? const Color(0xFF147AFF);
        final surface = AppColors.elevatedSurfaceOf(dialogContext);
        final onSurface = AppColors.onSurfaceOf(dialogContext);
        final weak = AppColors.weakTextOf(dialogContext);
        final border = AppColors.dividerOf(dialogContext);

        return StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            return AlertDialog(
              backgroundColor: surface,
              surfaceTintColor: Colors.transparent,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
              title: Row(
                children: [
                  Icon(Icons.system_update_rounded, size: 20, color: primary),
                  const SizedBox(width: 10),
                  Text(
                    hasUpdate ? TIM_t('发现新版本') : TIM_t('已是最新版本'),
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: onSurface,
                    ),
                  ),
                ],
              ),
              content: SizedBox(
                width: 460,
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '$current  →  ${release.version}',
                        style: TextStyle(fontSize: 14, color: onSurface),
                      ),
                      if (release.notes.trim().isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Text(
                          TIM_t('更新说明'),
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: weak,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Container(
                          constraints: const BoxConstraints(maxHeight: 120),
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppColors.inputFillOf(dialogContext),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: border),
                          ),
                          child: SingleChildScrollView(
                            child: Text(
                              release.notes.trim(),
                              style: TextStyle(fontSize: 12, color: weak),
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 18),
                      Row(
                        children: [
                          Text(
                            TIM_t('镜像测速（并发）'),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: weak,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Divider(color: border, height: 1),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      ...List<Widget>.generate(_probes.length, (index) {
                        final probe = _probes[index];
                        final selected = _selectedMirror?.prefix ==
                            probe.mirror.prefix;
                        final fastest = index == 0 && probe.ok;
                        final status = probe.ok
                            ? '${probe.latencyMs} ms'
                            : (probe.error ?? TIM_t('不可用'));
                        return InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: probe.ok
                              ? () async {
                                  setDialogState(
                                    () => _selectedMirror = probe.mirror,
                                  );
                                  await UpdateService.instance
                                      .setPreferredMirrorPrefix(
                                    probe.mirror.prefix,
                                  );
                                }
                              : null,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 9,
                            ),
                            decoration: BoxDecoration(
                              color: selected
                                  ? primary.withOpacity(0.08)
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: selected ? primary : border,
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  selected
                                      ? Icons.radio_button_checked
                                      : Icons.radio_button_unchecked,
                                  size: 16,
                                  color: probe.ok ? primary : weak,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    probe.mirror.label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: probe.ok ? onSurface : weak,
                                    ),
                                  ),
                                ),
                                if (fastest)
                                  Container(
                                    margin: const EdgeInsets.only(right: 8),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: primary.withOpacity(0.10),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      TIM_t('最快'),
                                      style: TextStyle(
                                        fontSize: 10,
                                        color: primary,
                                      ),
                                    ),
                                  ),
                                SizedBox(
                                  width: 96,
                                  child: Tooltip(
                                    message: probe.error ?? status,
                                    child: Text(
                                      status,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      textAlign: TextAlign.right,
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: weak,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: Text(TIM_t('取消')),
                ),
                TextButton(
                  onPressed: () => _openUrl(release.htmlUrl),
                  child: Text(TIM_t('GitHub 详情')),
                ),
                if (asset != null && _selectedMirror != null)
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: primary,
                      foregroundColor: AppColors.onPrimary,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    onPressed: () => _openUrl(
                      UpdateService.instance.downloadUrl(
                        asset,
                        _selectedMirror!,
                      ),
                    ),
                    child: Text(
                      asset.name.isEmpty
                          ? TIM_t('下载')
                          : '${TIM_t('下载')} ${UpdateService.formatBytes(asset.size)}',
                    ),
                  ),
              ],
            );
          },
        );
      },
    );
  }

  void _showDisclaimer() {
    widget.closeFunc();
    showDialog<void>(
      context: context,
      builder: (dialogContext) {
        final surface = AppColors.elevatedSurfaceOf(dialogContext);
        final onSurface = AppColors.onSurfaceOf(dialogContext);
        final weak = AppColors.weakTextOf(dialogContext);
        return AlertDialog(
          backgroundColor: surface,
          surfaceTintColor: Colors.transparent,
          title: Text(
            TIM_t('免责声明'),
            style: TextStyle(color: onSurface, fontSize: 17),
          ),
          content: Text(
            TIM_t(
              '可达是基于腾讯云 IM SDK 构建的第三方客户端，仅用于功能体验。请遵守相关法律法规，不要传播违法或不当内容。',
            ),
            style: TextStyle(color: weak, fontSize: 13, height: 1.6),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(TIM_t('知道了')),
            ),
          ],
        );
      },
    );
  }

  TextSpan _link(
    BuildContext context,
    String title,
    String url,
    Color color,
  ) {
    return TextSpan(
      text: TIM_t(title),
      style: TextStyle(fontSize: 11.5, color: color),
      recognizer: TapGestureRecognizer()..onTap = () => _openUrl(url),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Provider.of<DefaultThemeData>(context).theme;
    final primary = theme.primaryColor ?? const Color(0xFF147AFF);
    final onSurface = AppColors.onSurfaceOf(context);
    final weak = AppColors.weakTextOf(context);
    final border = AppColors.dividerOf(context);

    return Stack(
      children: [
        Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(28, 24, 28, 72),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Container(
                  width: 64,
                  height: 64,
                  padding: const EdgeInsets.all(13),
                  decoration: BoxDecoration(
                    color: AppColors.elevatedSurfaceOf(context),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: border),
                  ),
                  child: Image.asset(
                    'assets/logo_transparent.png',
                    fit: BoxFit.contain,
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  TIM_t('可达'),
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                    color: onSurface,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  TIM_t('端到端加密的团队沟通工具'),
                  style: TextStyle(fontSize: 13, color: weak),
                ),
                const SizedBox(height: 22),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.inputFillOf(context),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: border),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '${TIM_t('应用版本')} ${IMDemoConfig.appVersion}',
                        style: TextStyle(fontSize: 12, color: weak),
                      ),
                      Container(
                        width: 1,
                        height: 12,
                        margin: const EdgeInsets.symmetric(horizontal: 12),
                        color: border,
                      ),
                      Text(
                        '${TIM_t('SDK 版本')} $sdkVersion',
                        style: TextStyle(fontSize: 12, color: weak),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 22),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: primary,
                        foregroundColor: AppColors.onPrimary,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(11),
                        ),
                      ),
                      onPressed: _checking ? null : _checkUpdate,
                      child: _checking
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                color: AppColors.onPrimary,
                                strokeWidth: 2,
                              ),
                            )
                          : Text(TIM_t('检查更新')),
                    ),
                    const SizedBox(width: 12),
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: onSurface,
                        side: BorderSide(color: border),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(11),
                        ),
                      ),
                      onPressed: () => _openUrl(_projectUrl),
                      child: Text(TIM_t('GitHub 项目')),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                TextButton(
                  onPressed: _showDisclaimer,
                  child: Text(
                    TIM_t('免责声明'),
                    style: TextStyle(fontSize: 12, color: weak),
                  ),
                ),
              ],
            ),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 12,
          child: Center(
            child: Text.rich(
              TextSpan(
                children: [
                  _link(context, 'GitHub', _projectUrl, primary),
                  _link(context, '  |  ', '', weak),
                  _link(context, '用户协议', _termsUrl, primary),
                  _link(context, '  |  ', '', weak),
                  _link(context, '隐私政策', _privacyUrl, primary),
                ],
              ),
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ],
    );
  }
}
