import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:open_file/open_file.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';
import 'package:tencent_cloud_chat_demo/src/provider/theme.dart';
import 'package:tencent_cloud_chat_demo/utils/android_downloads.dart';
import 'package:tencent_cloud_chat_demo/utils/file_transfer/chunk_codec.dart';
import 'package:tencent_cloud_chat_demo/utils/file_transfer/file_transfer_service.dart';
import 'package:tencent_cloud_chat_demo/utils/theme.dart';
import 'package:tencent_cloud_chat_demo/utils/toast.dart';
import 'package:tencent_chat_i18n_tool/tencent_chat_i18n_tool.dart';
import 'package:tencent_cloud_chat_sdk/enum/V2TimAdvancedMsgListener.dart';
import 'package:tencent_cloud_chat_sdk/enum/message_elem_type.dart';
import 'package:tencent_cloud_chat_sdk/models/v2_tim_file_elem.dart'
    if (dart.library.html) 'package:tencent_cloud_chat_sdk/web/compatible_models/v2_tim_file_elem.dart';
import 'package:tencent_cloud_chat_sdk/models/v2_tim_message.dart'
    if (dart.library.html) 'package:tencent_cloud_chat_sdk/web/compatible_models/v2_tim_message.dart';
import 'package:tencent_cloud_chat_sdk/models/v2_tim_message_download_progress.dart'
    if (dart.library.html) 'package:tencent_cloud_chat_sdk/web/compatible_models/v2_tim_message_download_progress.dart';
import 'package:tencent_cloud_chat_sdk/tencent_im_sdk_plugin.dart';
import 'package:tencent_cloud_chat_uikit/ui/utils/platform.dart';
import 'package:tencent_cloud_chat_uikit/ui/utils/permission.dart';
import 'package:tencent_cloud_chat_uikit/ui/utils/screen_utils.dart';
import 'package:tencent_cloud_chat_uikit/ui/views/TIMUIKitChat/TIMUIKitMessageItem/tim_uikit_chat_file_icon.dart';
import 'package:universal_html/html.dart' as html;
import 'package:url_launcher/url_launcher.dart';

/// 自绘文件消息气泡：下载全部落到应用私有目录并校验字节数，
/// 校验通过后才能打开或复制到系统下载目录，杜绝“进度 100% 但未下载好”。
class FileMessageBubble extends StatefulWidget {
  final V2TimMessage message;

  const FileMessageBubble({Key? key, required this.message}) : super(key: key);

  @override
  State<FileMessageBubble> createState() => _FileMessageBubbleState();
}

class _FileMessageBubbleState extends State<FileMessageBubble> {
  static const double _mobileWidth = 232;
  static const double _desktopWidth = 312;

  int _progress = 0;
  int _downloadedBytes = 0;
  int _totalBytes = 0;
  double _speedBytesPerSec = 0;
  int _lastSpeedBytes = 0;
  DateTime? _lastSpeedTick;
  bool _downloading = false;
  bool _finished = false;
  int _retryCount = 0;
  String _localPath = "";
  String _targetPath = "";
  V2TimAdvancedMsgListener? _listener;

  V2TimFileElem get _fileElem => widget.message.fileElem!;

  ChunkHeader? get _header => ChunkHeader.decode(widget.message.cloudCustomData);

  String get _fileName => _fileElem.fileName ?? "";

  int get _expectedSize => _header?.fileSize ?? _fileElem.fileSize ?? 0;

  String? get _fileFormat {
    final parts = _fileName.split(".");
    if (parts.length > 1 && parts.last.isNotEmpty) return parts.last;
    return null;
  }

  bool get _isFromSelf => widget.message.isSelf ?? true;

  @override
  void initState() {
    super.initState();
    FileTransferService.instance.revision.addListener(_onTransferRevision);
    _checkLocalFile();
  }

  @override
  void dispose() {
    FileTransferService.instance.revision.removeListener(_onTransferRevision);
    _removeListener();
    super.dispose();
  }

  void _onTransferRevision() {
    if (mounted) _checkLocalFile();
  }

  bool _isDarkTheme(BuildContext context) {
    final themeData = Provider.of<DefaultThemeData>(context, listen: false);
    return themeData.themeMode == ThemeMode.dark ||
        (themeData.themeMode == ThemeMode.system && DefTheme.isPlatformDark);
  }

  bool _isValidLocalFile(String? path, {int? expectedSize}) {
    if (path == null || path.isEmpty) return false;
    try {
      final file = File(path);
      if (!file.existsSync()) return false;
      final size = file.lengthSync();
      if (size <= 0) return false;
      final expected = expectedSize ?? _expectedSize;
      return expected <= 0 || size == expected;
    } catch (_) {
      return false;
    }
  }

  String? _localPathOf(V2TimMessage message) {
    for (final candidate in [
      message.fileElem?.path,
      message.fileElem?.localUrl,
    ]) {
      if (candidate != null && candidate.isNotEmpty && File(candidate).existsSync()) {
        return candidate;
      }
    }
    return null;
  }

  Future<void> _checkLocalFile() async {
    if (PlatformUtils().isWeb) return;
    final header = _header;
    String? path;
    if (header != null) {
      final record = FileTransferService.instance.recordOf(header.fileId);
      if (record != null && _isValidLocalFile(record.localPath, expectedSize: header.fileSize)) {
        path = record.localPath;
      }
    }
    path ??= _fileElem.localUrl ?? _fileElem.path;
    if (!_isValidLocalFile(path)) return;
    if (!mounted) return;
    setState(() {
      _localPath = path!;
      _progress = 100;
      _downloading = false;
    });
  }

  Future<void> _handleTap() async {
    try {
      if (PlatformUtils().isWeb) {
        await _downloadWebFile();
        return;
      }
      if (_isValidLocalFile(_localPath)) {
        await _openLocalFile();
        return;
      }
      _localPath = "";
      final header = _header;
      if (header != null) {
        ToastUtils.toast(TIM_t("分片文件仍在接收中，请稍候"));
        await FileTransferService.instance.retryPending();
        return;
      }
      if (_downloading) {
        ToastUtils.toast(
          "${TIM_t("正在下载中")} $_progress% · ${_formatSpeed(_speedBytesPerSec)}",
        );
        return;
      }
      _retryCount = 0;
      await _startDownload();
    } catch (e) {
      ToastUtils.toast(TIM_t("文件处理异常") + " $e");
    }
  }

  Future<void> _ensureStoragePermission() async {
    if (!PlatformUtils().isAndroid) return;
    final androidInfo = await DeviceInfoPlugin().androidInfo;
    if (androidInfo.version.sdkInt < 33) {
      final ok = await Permissions.checkPermission(
          context, Permission.storage.value, null, false);
      if (!ok) throw StateError(TIM_t("需要存储权限才能下载文件"));
    }
  }

  Future<String> _nextTargetPath() async {
    final support = await getApplicationSupportDirectory();
    final dir = Directory(p.join(support.path, "downloads"));
    if (!dir.existsSync()) dir.createSync(recursive: true);
    final name = _safeName(_fileName.isEmpty ? "file" : _fileName);
    return p.join(dir.path, "${DateTime.now().microsecondsSinceEpoch}_$name");
  }

  String _safeName(String value) =>
      value.replaceAll(RegExp(r'[\\/:*?"<>|]'), "_");

  Future<void> _startDownload() async {
    final msgID = widget.message.msgID ?? "";
    if (msgID.isEmpty) return;
    await _ensureStoragePermission();

    _targetPath = await _nextTargetPath();
    _finished = false;
    _progress = 0;
    _downloadedBytes = 0;
    _totalBytes = 0;
    _speedBytesPerSec = 0;
    _lastSpeedBytes = 0;
    _lastSpeedTick = null;
    _addListener();
    if (mounted) setState(() => _downloading = true);
    await _requestDownload(msgID, _targetPath);
  }

  Future<void> _requestDownload(String msgID, String target) async {
    try {
      final res = await TencentImSDKPlugin.v2TIMManager.getMessageManager().downloadMessage(
            msgID: msgID,
            messageType: MessageElemType.V2TIM_ELEM_TYPE_FILE,
            imageType: 0,
            isSnapshot: false,
            downloadPath: target,
            onDownloadFinished: (finished) {
              _finalizeDownload(_localPathOf(finished) ?? target);
            },
          );
      if (res.code != 0 && !_finished) {
        _finished = true;
        if (mounted) setState(() => _downloading = false);
        _removeListener();
        ToastUtils.toast(TIM_t("下载失败") + " ${res.desc}");
      }
    } catch (e) {
      if (!_finished) {
        _finished = true;
        if (mounted) setState(() => _downloading = false);
        _removeListener();
        ToastUtils.toast(TIM_t("下载失败") + " $e");
      }
    }
  }

  void _addListener() {
    if (_listener != null) return;
    _listener = V2TimAdvancedMsgListener(
      onMessageDownloadProgressCallback: (V2TimMessageDownloadProgress progress) {
        if (progress.msgID != widget.message.msgID || _finished) return;
        if (progress.errorCode != 0) {
          _finished = true;
          if (mounted) setState(() => _downloading = false);
          _removeListener();
          ToastUtils.toast(TIM_t("下载失败"));
          return;
        }
        if (progress.totalSize > 0) {
          _downloadedBytes = progress.currentSize;
          _totalBytes = progress.totalSize;
          final value = (progress.currentSize / progress.totalSize * 100).floor().clamp(0, 99);
          var changed = value != _progress;
          _progress = value;

          final now = DateTime.now();
          _lastSpeedTick ??= now;
          final elapsedMs = now.difference(_lastSpeedTick!).inMilliseconds;
          if (elapsedMs >= 300) {
            final delta = progress.currentSize - _lastSpeedBytes;
            final instant = delta <= 0 ? 0.0 : delta / (elapsedMs / 1000);
            final smoothed = _speedBytesPerSec == 0
                ? instant
                : _speedBytesPerSec * 0.6 + instant * 0.4;
            changed = changed || (smoothed - _speedBytesPerSec).abs() > 1024;
            _speedBytesPerSec = smoothed;
            _lastSpeedBytes = progress.currentSize;
            _lastSpeedTick = now;
          }
          if (changed && mounted) setState(() {});
        }
      },
    );
    TencentImSDKPlugin.v2TIMManager
        .getMessageManager()
        .addAdvancedMsgListener(listener: _listener!);
  }

  void _removeListener() {
    if (_listener != null) {
      TencentImSDKPlugin.v2TIMManager
          .getMessageManager()
          .removeAdvancedMsgListener(listener: _listener!);
      _listener = null;
    }
  }

  Future<void> _finalizeDownload(String? path) async {
    if (_finished) return;
    final validPath = _isValidLocalFile(path) ? path : null;
    if (validPath == null && _retryCount < 1) {
      _retryCount++;
      try {
        await ChunkCodec.deleteChunks([_targetPath]);
      } catch (_) {}
      final nextTarget = await _nextTargetPath();
      _targetPath = nextTarget;
      await _requestDownload(widget.message.msgID ?? "", nextTarget);
      return;
    }
    _finished = true;
    _removeListener();
    if (validPath == null) {
      if (mounted) setState(() {
        _downloading = false;
        _progress = 0;
      });
      ToastUtils.toast(TIM_t("文件尚未下载完整，请重新下载"));
      return;
    }
    widget.message.fileElem?.path = validPath;
    widget.message.fileElem?.localUrl = validPath;
    if (mounted) setState(() {
      _localPath = validPath;
      _progress = 100;
      _downloading = false;
    });
  }

  Future<void> _openLocalFile() async {
    if (!_isValidLocalFile(_localPath)) {
      ToastUtils.toast(TIM_t("文件尚未下载完整，请重新下载"));
      return;
    }
    try {
      if (PlatformUtils().isDesktop && !PlatformUtils().isWindows) {
        await launchUrl(Uri.file(_localPath));
        return;
      }
      final result = await OpenFile.open(_localPath);
      if (AndroidDownloads.isAndroid && result.type != 'done') {
        final opened = await AndroidDownloads.openWithSystem(_localPath);
        if (!opened) ToastUtils.toast(TIM_t("没有找到可打开此文件的的应用"));
      }
    } catch (_) {
      final opened = await AndroidDownloads.openWithSystem(_localPath);
      if (!opened) {
        try {
          final result = await OpenFile.open(_localPath);
          if (result.type != 'done') ToastUtils.toast(TIM_t("打开文件失败"));
        } catch (_) {
          ToastUtils.toast(TIM_t("打开文件失败"));
        }
      }
    }
  }

  Future<void> _saveToDownloads() async {
    if (!_isValidLocalFile(_localPath)) {
      ToastUtils.toast(TIM_t("请先下载完成"));
      return;
    }
    try {
      if (AndroidDownloads.isAndroid) {
        final saved = await AndroidDownloads.saveToDownloads(
          filePath: _localPath,
          displayName: _fileName.isEmpty ? "file" : _safeName(_fileName),
        );
        ToastUtils.toast(saved == null ? TIM_t("保存失败") : TIM_t("已保存到下载目录"));
        return;
      }
      final dir = await getDownloadsDirectory();
      if (dir == null) {
        ToastUtils.toast(TIM_t("保存失败"));
        return;
      }
      if (!dir.existsSync()) dir.createSync(recursive: true);
      await File(_localPath).copy(p.join(dir.path, _safeName(_fileName)));
      ToastUtils.toast(TIM_t("已保存到下载目录"));
    } catch (e) {
      ToastUtils.toast(TIM_t("保存失败") + " $e");
    }
  }

  Future<void> _downloadWebFile() async {
    final url = _fileElem.path ?? "";
    if (url.isEmpty) return;
    try {
      final response = await http.get(
        Uri.parse(url),
        headers: {'Content-Type': 'application/x-www-form-urlencoded'},
      );
      final anchor = html.document.createElement('a') as html.AnchorElement;
      final blob = html.Blob([response.bodyBytes]);
      anchor.href = html.Url.createObjectUrlFromBlob(blob);
      anchor.download = _fileName;
      anchor.click();
    } catch (e) {
      html.AnchorElement(href: url)
        ..setAttribute("download", _fileName)
        ..setAttribute("target", '_blank')
        ..style.display = "none"
        ..click();
    }
  }

  String _formatSize(int? fileSize) {
    if (fileSize == null || fileSize <= 0) return "";
    if (fileSize < 1024) return "$fileSize" "B";
    if (fileSize < 1024 * 1024) return (fileSize / 1024).toStringAsFixed(2) + "KB";
    if (fileSize < 1024 * 1024 * 1024) {
      return (fileSize / 1024 / 1024).toStringAsFixed(2) + "MB";
    }
    return (fileSize / 1024 / 1024 / 1024).toStringAsFixed(2) + "GB";
  }

  String _formatSpeed(double bytesPerSec) {
    if (bytesPerSec <= 0) return "--";
    if (bytesPerSec >= 1024 * 1024) {
      return "${(bytesPerSec / 1024 / 1024).toStringAsFixed(1)} MB/s";
    }
    if (bytesPerSec >= 1024) {
      return "${(bytesPerSec / 1024).toStringAsFixed(0)} KB/s";
    }
    return "${bytesPerSec.round()} B/s";
  }

  BorderRadius _bubbleRadius(bool isSelf) {
    return BorderRadius.only(
      topLeft: Radius.circular(isSelf ? 16 : 4),
      topRight: Radius.circular(isSelf ? 4 : 16),
      bottomLeft: const Radius.circular(16),
      bottomRight: const Radius.circular(16),
    );
  }

  Widget _actionButton({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
    bool filled = false,
  }) {
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Container(
          height: 34,
          decoration: BoxDecoration(
            color: filled ? color : color.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(10),
            border: filled ? null : Border.all(color: color.withValues(alpha: 0.25)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 15, color: filled ? Colors.white : color),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: filled ? Colors.white : color,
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
    final appTheme = Provider.of<DefaultThemeData>(context).theme;
    final isDark = _isDarkTheme(context);
    final isDesktop =
        TUIKitScreenUtils.getFormFactor(context) == DeviceType.Desktop;
    final bubbleWidth = isDesktop ? _desktopWidth : _mobileWidth;
    final primary = appTheme.primaryColor ?? const Color(0xFF147AFF);
    final background = isDark ? const Color(0xFF24262B) : Colors.white;
    final borderColor = isDark ? const Color(0xFF373A42) : const Color(0xFFE6E9EF);
    final subtitle = appTheme.weakTextColor;
    final ready = _isValidLocalFile(_localPath);
    final status = _downloading
        ? "${TIM_t("下载中")} $_progress%"
        : ready
            ? TIM_t("已就绪")
            : _header != null
                ? TIM_t("分片接收中")
                : TIM_t("点击下载");

    return Container(
      width: bubbleWidth,
      decoration: BoxDecoration(
        color: background,
        border: Border.all(color: borderColor),
        borderRadius: _bubbleRadius(_isFromSelf),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.18 : 0.06),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: _handleTap,
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: primary.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: TIMUIKitFileIcon(fileFormat: _fileFormat),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _fileName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: appTheme.darkTextColor,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          [
                            _formatSize(_expectedSize),
                            status,
                          ].where((s) => s.isNotEmpty).join(" · "),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12, color: subtitle),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (_downloading) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: LinearProgressIndicator(
                        minHeight: 6,
                        value: _progress / 100,
                        backgroundColor: primary.withValues(alpha: 0.1),
                        valueColor: AlwaysStoppedAnimation(primary),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    "$_progress%",
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: primary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 5),
              Text(
                "${_downloadedBytes > 0 ? _formatSize(_downloadedBytes) : "0 B"} / "
                "${_totalBytes > 0 ? _formatSize(_totalBytes) : "--"}  ·  "
                "${_formatSpeed(_speedBytesPerSec)}",
                style: TextStyle(fontSize: 11, color: subtitle),
              ),
            ],
            const SizedBox(height: 10),
            Container(height: 1, color: borderColor),
            const SizedBox(height: 8),
            Row(
              children: [
                if (ready) ...[
                  _actionButton(
                    icon: Icons.open_in_new_rounded,
                    label: TIM_t("打开"),
                    color: primary,
                    filled: true,
                    onTap: _openLocalFile,
                  ),
                  const SizedBox(width: 8),
                  _actionButton(
                    icon: Icons.download_rounded,
                    label: TIM_t("保存到下载"),
                    color: primary,
                    onTap: _saveToDownloads,
                  ),
                ] else
                  _actionButton(
                    icon: _header != null ? Icons.hourglass_top_rounded : Icons.download_rounded,
                    label: _header != null ? TIM_t("接收中") : TIM_t("下载"),
                    color: primary,
                    onTap: _header != null ? () => _handleTap() : _startDownload,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
