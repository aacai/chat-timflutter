import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class UpdateMirror {
  final String label;
  final String prefix;
  final bool official;

  const UpdateMirror({
    required this.label,
    required this.prefix,
    this.official = false,
  });

  String resolve(String githubUrl) => '$prefix$githubUrl';
}

class MirrorProbe {
  final UpdateMirror mirror;
  final int latencyMs;
  final bool ok;
  final String? error;

  const MirrorProbe({
    required this.mirror,
    required this.latencyMs,
    required this.ok,
    this.error,
  });
}

class UpdateAsset {
  final String name;
  final int size;
  final String downloadUrl;

  const UpdateAsset({
    required this.name,
    required this.size,
    required this.downloadUrl,
  });
}

class UpdateRelease {
  final String tag;
  final String version;
  final String notes;
  final String htmlUrl;
  final List<UpdateAsset> assets;

  const UpdateRelease({
    required this.tag,
    required this.version,
    required this.notes,
    required this.htmlUrl,
    required this.assets,
  });
}

/// GitHub Releases 更新检查 + 下载镜像测速。
///
/// 版本元数据只认 GitHub API；镜像只用于替换资产下载地址的前缀。
class UpdateService {
  UpdateService._();

  static final UpdateService instance = UpdateService._();

  static const String _repo = 'aacai/chat-timflutter';
  static const String _apiUrl =
      'https://api.github.com/repos/$_repo/releases/latest';
  static const String _probeUrl = 'https://github.com/$_repo/releases/latest';
  static const String _mirrorPreferenceKey = 'update_mirror_prefix';

  static const List<UpdateMirror> mirrors = [
    UpdateMirror(label: 'https://github.com/（官方源）', prefix: '', official: true),
    UpdateMirror(label: 'https://v4.gh-proxy.org/', prefix: 'https://v4.gh-proxy.org/'),
    UpdateMirror(label: 'https://v6.gh-proxy.org/', prefix: 'https://v6.gh-proxy.org/'),
    UpdateMirror(label: 'https://cdn.gh-proxy.org/', prefix: 'https://cdn.gh-proxy.org/'),
    UpdateMirror(label: 'https://xiwuxian.gh-proxy.org/', prefix: 'https://xiwuxian.gh-proxy.org/'),
  ];

  Future<UpdateRelease> latestRelease() async {
    final client = http.Client();
    try {
      final response = await client
          .get(
            Uri.parse(_apiUrl),
            headers: const {'User-Agent': 'chat-timflutter-update-checker'},
          )
          .timeout(const Duration(seconds: 12));
      if (response.statusCode != 200) {
        throw StateError('GitHub 返回 ${response.statusCode}');
      }
      final dynamic decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('GitHub 返回格式异常');
      }
      final tag = decoded['tag_name']?.toString() ?? '';
      final assets = (decoded['assets'] as List<dynamic>? ?? [])
          .whereType<Map<String, dynamic>>()
          .map(
            (asset) => UpdateAsset(
              name: asset['name']?.toString() ?? '安装包',
              size: asset['size'] is int ? asset['size'] as int : 0,
              downloadUrl: asset['browser_download_url']?.toString() ?? '',
            ),
          )
          .where((asset) => asset.downloadUrl.isNotEmpty)
          .toList();
      return UpdateRelease(
        tag: tag,
        version: tag.replaceFirst(RegExp(r'^v'), ''),
        notes: decoded['body']?.toString() ?? '',
        htmlUrl: decoded['html_url']?.toString() ?? 'https://github.com/$_repo/releases',
        assets: assets,
      );
    } finally {
      client.close();
    }
  }

  String _shortError(Object error) {
    final text = error.toString().toLowerCase();
    if (text.contains('timeout') || text.contains('timeoutexception')) {
      return '超时';
    }
    if (text.contains('failed host lookup') ||
        text.contains('nodename nor servname') ||
        text.contains('socketexception')) {
      return '解析失败';
    }
    if (text.contains('handshake') || text.contains('certificate')) {
      return '证书错误';
    }
    return '连接失败';
  }

  /// 并发测速所有镜像，按可用性 + 延迟排序。
  Future<List<MirrorProbe>> probeMirrors() async {
    final client = http.Client();
    try {
      final results = await Future.wait(
        mirrors.map((mirror) async {
          final stopwatch = Stopwatch()..start();
          try {
            final response = await client
                .get(
                  Uri.parse(mirror.resolve(_probeUrl)),
                  headers: const {
                    'User-Agent': 'chat-timflutter-update-checker',
                    'Range': 'bytes=0-0',
                  },
                )
                .timeout(const Duration(seconds: 6));
            stopwatch.stop();
            final ok = response.statusCode < 500;
            return MirrorProbe(
              mirror: mirror,
              latencyMs: stopwatch.elapsedMilliseconds,
              ok: ok,
              error: ok ? null : 'HTTP ${response.statusCode}',
            );
          } catch (e) {
            stopwatch.stop();
            return MirrorProbe(
              mirror: mirror,
              latencyMs: stopwatch.elapsedMilliseconds,
              ok: false,
              error: _shortError(e),
            );
          }
        }),
      );
      results.sort((a, b) {
        if (a.ok != b.ok) return a.ok ? -1 : 1;
        return a.latencyMs.compareTo(b.latencyMs);
      });
      return results;
    } finally {
      client.close();
    }
  }

  Future<String?> preferredMirrorPrefix() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_mirrorPreferenceKey);
  }

  Future<void> setPreferredMirrorPrefix(String prefix) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_mirrorPreferenceKey, prefix);
  }

  UpdateMirror pickMirror(List<MirrorProbe> probes, String? preferredPrefix) {
    if (preferredPrefix != null) {
      for (final probe in probes) {
        if (probe.ok && probe.mirror.prefix == preferredPrefix) {
          return probe.mirror;
        }
      }
    }
    for (final probe in probes) {
      if (probe.ok) return probe.mirror;
    }
    return mirrors.first;
  }

  UpdateAsset? bestAsset(UpdateRelease release) {
    if (release.assets.isEmpty) return null;
    if (Platform.isMacOS) {
      for (final ext in ['.dmg', '.zip']) {
        final hit = release.assets.where(
          (asset) => asset.name.toLowerCase().endsWith(ext),
        );
        if (hit.isNotEmpty) return hit.first;
      }
    }
    if (Platform.isWindows) {
      for (final ext in ['.exe', '.msix']) {
        final hit = release.assets.where(
          (asset) => asset.name.toLowerCase().endsWith(ext),
        );
        if (hit.isNotEmpty) return hit.first;
      }
    }
    if (Platform.isAndroid) {
      final hit = release.assets.where(
        (asset) => asset.name.toLowerCase().endsWith('.apk'),
      );
      if (hit.isNotEmpty) return hit.first;
    }
    return release.assets.first;
  }

  String downloadUrl(UpdateAsset asset, UpdateMirror mirror) =>
      mirror.resolve(asset.downloadUrl);

  static bool isNewer(String latest, String current) {
    List<int> parts(String value) => value
        .replaceFirst(RegExp(r'^v'), '')
        .split(RegExp(r'[+.-]'))
        .take(3)
        .map(
          (part) => int.tryParse(RegExp(r'\d+').firstMatch(part)?.group(0) ?? '0') ?? 0,
        )
        .toList()
      ..addAll(List<int>.filled(3, 0));

    final a = parts(latest);
    final b = parts(current);
    for (var i = 0; i < 3; i++) {
      if (a[i] != b[i]) return a[i] > b[i];
    }
    return false;
  }

  static String formatBytes(int bytes) {
    if (bytes <= 0) return '';
    const units = ['B', 'KB', 'MB', 'GB'];
    var value = bytes.toDouble();
    var unit = 0;
    while (value >= 1024 && unit < units.length - 1) {
      value /= 1024;
      unit++;
    }
    return '${value.toStringAsFixed(value >= 10 ? 0 : 1)} ${units[unit]}';
  }
}
