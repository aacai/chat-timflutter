import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

/// Android 下载目录与系统打开能力的薄封装。
///
/// 保存到公共 Download 目录走 MediaStore（Android 10+）/公共目录（旧版本），
/// 不依赖 IM SDK 默认下载路径，避免“进度完成但文件没落盘”。
class AndroidDownloads {
  static const MethodChannel _channel = MethodChannel('chat_timflutter/downloads');

  static bool get isAndroid => Platform.isAndroid;

  /// 把已完成校验的本地文件复制到系统 Download 目录，返回 MediaStore URI 或绝对路径。
  static Future<String?> saveToDownloads({
    required String filePath,
    String? displayName,
  }) async {
    if (!Platform.isAndroid) return null;
    try {
      return await _channel.invokeMethod<String>('saveToDownloads', <String, dynamic>{
        'path': filePath,
        'displayName': p.basename(displayName ?? filePath),
      });
    } on MissingPluginException {
      return null;
    }
  }

  /// 用系统推荐应用打开本地文件；APK 会交给安装器。
  static Future<bool> openWithSystem(String filePath) async {
    if (!Platform.isAndroid) return false;
    try {
      final result = await _channel.invokeMethod<bool>(
        'openWithSystem',
        <String, dynamic>{'path': filePath},
      );
      return result ?? false;
    } on MissingPluginException {
      return false;
    }
  }
}
