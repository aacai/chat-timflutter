import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:tencent_cloud_chat_sdk/enum/message_elem_type.dart';
import 'package:tencent_cloud_chat_sdk/models/v2_tim_message.dart'
    if (dart.library.html) 'package:tencent_cloud_chat_sdk/web/compatible_models/v2_tim_message.dart';
import 'package:tencent_cloud_chat_sdk/tencent_im_sdk_plugin.dart';
import 'package:tencent_cloud_chat_uikit/ui/controller/tim_uikit_chat_controller.dart';
import 'package:tencent_cloud_chat_uikit/business_logic/view_models/tui_chat_global_model.dart';
import 'package:tencent_cloud_chat_uikit/data_services/services_locatar.dart';

import '../secure_channel/encryption_service.dart';
import 'chunk_codec.dart';

/// 一次大文件传输的本地记录：发送端记源文件，接收端记合并结果。
class TransferRecord {
  final String fileId;
  final String fileName;
  final int fileSize;
  final int totalChunks;
  final String localPath;
  final String fileMd5;

  const TransferRecord({
    required this.fileId,
    required this.fileName,
    required this.fileSize,
    required this.totalChunks,
    required this.localPath,
    required this.fileMd5,
  });

  Map<String, dynamic> toJson() => {
        "fid": fileId,
        "name": fileName,
        "size": fileSize,
        "total": totalChunks,
        "path": localPath,
        "fmd5": fileMd5,
      };

  static TransferRecord? fromJson(dynamic json) {
    if (json is! Map || json["fid"] is! String || json["path"] is! String) {
      return null;
    }
    return TransferRecord(
      fileId: json["fid"] as String,
      fileName: json["name"] as String? ?? "",
      fileSize: (json["size"] as num?)?.toInt() ?? 0,
      totalChunks: (json["total"] as num?)?.toInt() ?? 0,
      localPath: json["path"] as String,
      fileMd5: json["fmd5"] as String? ?? "",
    );
  }
}

/// 未完成传输的落盘快照。冷启动后靠它继续合并，不再只依赖聊天历史。
class PendingTransferSnapshot {
  final ChunkHeader template;
  final Map<int, ChunkHeader> headers;
  final Map<int, String> paths;

  const PendingTransferSnapshot({
    required this.template,
    required this.headers,
    required this.paths,
  });

  Map<String, dynamic> toJson() => {
        "template": jsonDecode(template.encode()),
        "headers": {
          for (final entry in headers.entries) entry.key.toString(): jsonDecode(entry.value.encode())
        },
        "paths": {for (final entry in paths.entries) entry.key.toString(): entry.value},
      };

  static PendingTransferSnapshot? fromJson(dynamic json) {
    if (json is! Map) return null;
    final rawHeaders = json["headers"];
    if (rawHeaders is! Map || rawHeaders.isEmpty) return null;
    final headers = <int, ChunkHeader>{};
    rawHeaders.forEach((key, value) {
      final index = int.tryParse(key.toString());
      final header = ChunkHeader.decode(jsonEncode(value));
      if (index != null && header != null && header.index == index) {
        headers[index] = header;
      }
    });
    if (headers.isEmpty) return null;
    final rawPaths = json["paths"];
    final paths = <int, String>{};
    if (rawPaths is Map) {
      rawPaths.forEach((key, value) {
        final index = int.tryParse(key.toString());
        if (index != null && value is String && value.isNotEmpty) {
          paths[index] = value;
        }
      });
    }
    final rawTemplate = json["template"];
    final template = rawTemplate == null
        ? headers.values.first
        : ChunkHeader.decode(jsonEncode(rawTemplate)) ?? headers.values.first;
    return PendingTransferSnapshot(template: template, headers: headers, paths: paths);
  }
}

/// 大文件分片传输的编排：发送端切片逐片发送，接收端补齐分片后合并。
///
/// 分片消息对 UI 不可见（index != 0 全隐藏），只留第 0 片当门面：气泡上的文件名
/// 和大小都是整个文件的，合并完把本地路径指向合并结果，看起来就是一条普通文件消息。
class FileTransferService {
  FileTransferService._();

  static final FileTransferService instance = FileTransferService._();

  /// 超过 50MB 走分片。分片大小可由设置页修改，但接收端完全按消息头里的
  /// chunkSize/fileSize 处理，不读取本地配置，所以双方设置不同也能互相收发。
  static const int singleFileLimitBytes = 50 * 1024 * 1024;
  static const int minChunkBytes = 1024 * 1024;

  int _chunkSizeBytes = ChunkCodec.maxChunkBytes;
  int get chunkSizeBytes => _chunkSizeBytes;

  /// 设置页写入时夹到合法区间。
  set chunkSizeBytes(int value) {
    _chunkSizeBytes = value.clamp(minChunkBytes, ChunkCodec.maxChunkBytes);
  }

  /// 实际发送用的分片大小：尊重用户设置，但配置值 >= 文件大小且文件已超过
  /// 分片阈值时，至少切成两片，避免 60MB APK 变成一条 60MB 单文件消息。
  int effectiveChunkSizeBytes(int fileSize) {
    if (fileSize > singleFileLimitBytes && chunkSizeBytes >= fileSize) {
      return (fileSize ~/ 2).clamp(minChunkBytes, ChunkCodec.maxChunkBytes);
    }
    return chunkSizeBytes;
  }

  final Map<String, _PendingTransfer> _pending = {};
  final Map<String, TransferRecord> _records = {};

  /// 接收完成 / 失败时递增，文件气泡监听后刷新为可打开状态。
  final ValueNotifier<int> revision = ValueNotifier<int>(0);

  TransferRecord? recordOf(String fileId) => _records[fileId];

  bool hasPending(String fileId) => _pending.containsKey(fileId);

  /// 分片与索引都放在应用私有目录，卸载即清。
  Future<Directory>? _workDirCached;

  Future<Directory> _workDir() => _workDirCached ??= getApplicationSupportDirectory().then((support) {
        final dir = Directory(p.join(support.path, "file_transfer"));
        if (!dir.existsSync()) {
          dir.createSync(recursive: true);
        }
        return dir;
      });

  Future<File> _indexFile() async => File(p.join((await _workDir()).path, "index.json"));

  Future<File> _pendingFile() async => File(p.join((await _workDir()).path, "pending.json"));

  Future<void> _persistTail = Future.value();

  Future<void> _enqueuePersist(Future<void> Function() action) {
    final next = _persistTail.then((_) => action());
    _persistTail = next.catchError((_) {});
    return next;
  }

  /// 恢复已完成记录和未完成快照，App 启动时调用一次。
  Future<void> restore() async {
    try {
      final index = await _indexFile();
      if (await index.exists()) {
        final list = jsonDecode(await index.readAsString());
        if (list is List) {
          for (final item in list) {
            final record = TransferRecord.fromJson(item);
            if (record != null) {
              _records[record.fileId] = record;
            }
          }
        }
      }
      final pendingFile = await _pendingFile();
      if (await pendingFile.exists()) {
        final map = jsonDecode(await pendingFile.readAsString());
        if (map is Map) {
          map.forEach((key, value) {
            final snapshot = PendingTransferSnapshot.fromJson(value);
            if (snapshot == null || _records.containsKey(key.toString())) return;
            final transfer = _PendingTransfer.fromSnapshot(snapshot);
            _pending[transfer.fileId] = transfer;
          });
        }
      }
    } catch (e) {
      debugPrint("分片传输索引读取失败：$e");
    }
  }

  Future<void> _persist() => _enqueuePersist(() async {
        try {
          await (await _indexFile())
              .writeAsString(jsonEncode(_records.values.map((e) => e.toJson()).toList()));
          await (await _pendingFile()).writeAsString(jsonEncode({
            for (final entry in _pending.entries) entry.key: entry.value.toSnapshot().toJson()
          }));
        } catch (e) {
          debugPrint("分片传输索引写入失败：$e");
        }
      });

  /// 除第 0 片以外的分片不参与渲染，UI 上就看不到一堆 part 气泡。
  static bool shouldHide(String? cloudCustomData) {
    final header = ChunkHeader.decode(cloudCustomData);
    return header != null && header.index != 0;
  }

  /// 把第 0 片打扮成完整文件：显示整体大小，本地路径指向合并结果。
  void decorate(V2TimMessage message) {
    final header = ChunkHeader.decode(message.cloudCustomData);
    if (header == null || header.index != 0) {
      return;
    }
    message.fileElem?.fileSize = header.fileSize;
    message.fileElem?.fileName = header.fileName;
    final record = _records[header.fileId];
    if (record != null &&
        record.fileSize == header.fileSize &&
        File(record.localPath).existsSync() &&
        File(record.localPath).lengthSync() == header.fileSize) {
      message.fileElem?.path = record.localPath;
      message.fileElem?.localUrl = record.localPath;
    } else {
      // 未合并前不能让气泡把某个分片当完整文件打开。
      message.fileElem?.path = "";
      message.fileElem?.localUrl = "";
    }
  }

  /// 统一的文件发送入口：未超限按普通文件发，超限切片逐片发，界面看到的都是同一条文件气泡。
  Future<void> send({
    required TIMUIKitChatController controller,
    required String sourcePath,
    required String conversationID,
  }) async {
    final source = File(sourcePath);
    final fileSize = await source.length();
    if (fileSize == 0) {
      throw ArgumentError("不支持 0KB 文件的传输");
    }
    final fileName = p.basename(sourcePath);

    if (fileSize < singleFileLimitBytes) {
      await _sendPart(
        controller: controller,
        partPath: sourcePath,
        fileName: fileName,
        header: null,
      );
      return;
    }

    final fileMd5 = await ChunkCodec.md5OfFile(sourcePath);
    final peerUserID = EncryptionService.isC2C(conversationID)
        ? _peerUserIDOf(conversationID)
        : null;
    final fileId = ChunkCodec.newFileId(fileName, fileSize, fileMd5: fileMd5);
    final dir = await _workDir();
    final parts = await ChunkCodec.split(
      sourcePath: sourcePath,
      directory: dir.path,
      fileId: fileId,
      chunkBytes: effectiveChunkSizeBytes(fileSize),
    );
    final generatedPaths = parts.map((e) => e.path).toList();
    try {
      String? headerMsgID;
      for (int i = 0; i < parts.length; i++) {
        final part = parts[i];
        // 这里进内存的是当前分片，不是整个文件；分片大小由设置页决定。
        final plainBytes = await File(part.path).readAsBytes();
        final wireBytes = await EncryptionService.instance.encryptFile(
          peerUserID: peerUserID ?? '',
          context: fileId,
          data: plainBytes,
        );
        final isEncrypted = !identical(wireBytes, plainBytes);
        late final String partPath;
        late final int partSize;
        if (isEncrypted) {
          partPath = p.join(dir.path, '$fileId.part${part.index}.enc');
          await File(partPath).writeAsBytes(wireBytes);
          generatedPaths.add(partPath);
          partSize = wireBytes.length;
        } else {
          partPath = part.path;
          partSize = part.size;
        }
        final msgID = await _sendPart(
          controller: controller,
          partPath: partPath,
          fileName: fileName,
          header: ChunkHeader(
            fileId: fileId,
            fileName: fileName,
            fileSize: fileSize,
            totalChunks: parts.length,
            index: part.index,
            chunkSize: partSize,
            chunkMd5: part.md5,
            encrypted: isEncrypted,
            fileMd5: fileMd5,
            wireMd5: ChunkCodec.md5OfBytes(wireBytes),
            plainMd5: part.md5,
            plainChunkSize: part.size,
          ),
        );
        if (i == 0) {
          headerMsgID = msgID;
        }
        if (headerMsgID != null) {
          _setSendProgress(headerMsgID, ((i + 1) / parts.length * 100).round());
        }
      }
      _records[fileId] = TransferRecord(
        fileId: fileId,
        fileName: fileName,
        fileSize: fileSize,
        totalChunks: parts.length,
        localPath: sourcePath,
        fileMd5: fileMd5,
      );
      await _persist();
      revision.value++;
    } finally {
      await ChunkCodec.deleteChunks(generatedPaths);
    }
  }

  /// C2C 会话 ID 形如 c2c_<userID>，取出对端 userID；其它返回 null。
  static String? _peerUserIDOf(String conversationID) {
    const prefix = 'c2c_';
    if (conversationID.startsWith(prefix) && conversationID.length > prefix.length) {
      return conversationID.substring(prefix.length);
    }
    return null;
  }

  /// [header] 为空就是普通文件；非空时把气泡伪装成整个文件，并且只有第 0 片计入未读。
  Future<String?> _sendPart({
    required TIMUIKitChatController controller,
    required String partPath,
    required String fileName,
    ChunkHeader? header,
  }) async {
    final created = await TencentImSDKPlugin.v2TIMManager
        .getMessageManager()
        .createFileMessage(filePath: partPath, fileName: fileName);
    final messageInfo = created.data?.messageInfo;
    if (messageInfo == null) {
      throw StateError("创建文件消息失败：${created.code} ${created.desc}");
    }
    if (header != null) {
      // 关键：SDK 下载的是这一片，fileSize 必须写实际分片长度。
      // 整文件大小只在 UI 装饰第 0 片时展示，不能污染下载判定。
      messageInfo.fileElem?.fileSize = header.chunkSize;
    }
    final res = await controller.sendMessage(
      messageInfo: messageInfo,
      cloudCustomData: header?.encode(),
      isExcludedFromUnreadCount: header != null && header.index != 0,
    );
    if (res == null || res.code != 0) {
      throw StateError("文件发送失败：${res?.desc ?? "无返回"}");
    }
    return res.data?.msgID;
  }

  void _setSendProgress(String msgID, int percent) {
    try {
      serviceLocator<TUIChatGlobalModel>().setMessageProgress(msgID, percent);
    } catch (_) {}
  }

  /// 收到（或从历史里读到）一条分片消息时调用；补齐后自动合并。
  Future<void> onChunkMessage(V2TimMessage message) async {
    // 接收端只信消息头：fileSize 是整包大小，chunkSize 是这一片实际大小。
    // 本地设置只影响发送，不参与这里，因此两端分片大小不同也能兼容。
    final decoded = ChunkHeader.decode(message.cloudCustomData);
    if (decoded == null) return;
    final header = decoded.copyWith(messageID: message.msgID ?? '');
    if (header.messageID.isEmpty) return;

    final record = _records[header.fileId];
    if (record != null) {
      if (record.fileSize == header.fileSize &&
          File(record.localPath).existsSync() &&
          File(record.localPath).lengthSync() == header.fileSize) {
        return;
      }
      _records.remove(header.fileId);
      await _persist();
    }

    final transfer = _pending.putIfAbsent(header.fileId, () => _PendingTransfer(header));
    if (!transfer.absorb(header)) {
      onFailed?.call(header.fileId, "同一文件的分片元数据不一致");
      return;
    }

    final cached = transfer.paths[header.index];
    if (cached != null && await _isValidPart(cached, header)) {
      await _tryMerge(transfer);
      return;
    }
    if (cached != null) {
      transfer.paths.remove(header.index);
      await ChunkCodec.deleteChunks([cached]);
    }

    final local = _localPathOf(message);
    String? downloaded;
    if (local != null && await _isValidPart(local, header)) {
      downloaded = local;
    } else {
      downloaded = await _download(message, header);
    }
    if (downloaded == null) {
      await _persist();
      return;
    }
    transfer.paths[header.index] = downloaded;
    await _persist();
    await _tryMerge(transfer);
  }

  String? _localPathOf(V2TimMessage message) {
    final path = message.fileElem?.path;
    final localUrl = message.fileElem?.localUrl;
    for (final candidate in [path, localUrl]) {
      if (candidate != null && candidate.isNotEmpty && File(candidate).existsSync()) {
        return candidate;
      }
    }
    return null;
  }

  Future<bool> _isValidPart(String path, ChunkHeader header) async {
    try {
      final file = File(path);
      if (!await file.exists() || await file.length() != header.chunkSize) {
        return false;
      }
      return await ChunkCodec.md5OfFile(path) == header.wireMd5;
    } catch (_) {
      return false;
    }
  }

  Future<String?> _download(V2TimMessage message, ChunkHeader header) =>
      _downloadByHeader(header, message.msgID);

  Future<String?> _downloadByHeader(ChunkHeader header, String? msgID) async {
    if (msgID == null || msgID.isEmpty) return null;
    final dir = await _workDir();
    final target = p.join(dir.path, ChunkCodec.chunkFileName(header.fileId, header.index));
    final targetFile = File(target);
    if (await targetFile.exists()) {
      if (await _isValidPart(target, header)) return target;
      // 底层遇到同名文件会直接回成功但不回调，坏片必须先删再下。
      await targetFile.delete();
    }

    final completer = Completer<String?>();
    try {
      final res = await TencentImSDKPlugin.v2TIMManager.getMessageManager().downloadMessage(
            msgID: msgID,
            messageType: MessageElemType.V2TIM_ELEM_TYPE_FILE,
            imageType: 0,
            isSnapshot: false,
            downloadPath: target,
            onDownloadFinished: (finished) {
              final path = _localPathOf(finished) ?? target;
              _isValidPart(path, header).then((valid) {
                if (completer.isCompleted) return;
                completer.complete(valid ? path : null);
              });
            },
          );
      if (res.code != 0 && !completer.isCompleted) {
        debugPrint("分片下载失败：${res.code} ${res.desc}");
        completer.complete(null);
      }
    } catch (e) {
      if (!completer.isCompleted) completer.complete(null);
      debugPrint("分片下载异常：$e");
    }
    return completer.future.timeout(
      const Duration(minutes: 30),
      onTimeout: () => null,
    );
  }

  /// 从持久化快照继续下载缺失分片。进入会话、重新登录时调用。
  Future<void> retryPending() async {
    for (final transfer in _pending.values.toList()) {
      if (transfer.merging || transfer.retrying) continue;
      transfer.retrying = true;
      try {
        for (var i = 0; i < transfer.totalChunks; i++) {
          final header = transfer.headers[i];
          if (header == null || header.messageID.isEmpty) continue;
          final cached = transfer.paths[i];
          if (cached != null && await _isValidPart(cached, header)) continue;
          if (cached != null) {
            transfer.paths.remove(i);
            await ChunkCodec.deleteChunks([cached]);
          }
          final downloaded = await _downloadByHeader(header, header.messageID);
          if (downloaded != null) transfer.paths[i] = downloaded;
        }
        await _persist();
        await _tryMerge(transfer);
      } finally {
        transfer.retrying = false;
      }
    }
  }

  Future<void> _tryMerge(_PendingTransfer transfer) async {
    if (transfer.merging || !transfer.hasAllChunks) return;
    final ordered = List<ChunkHeader>.generate(transfer.totalChunks, (i) => transfer.headers[i]!);
    if (ordered.any((h) => !transfer.paths.containsKey(h.index))) return;

    transfer.merging = true;
    try {
      final dir = await _workDir();
      final destination = _uniqueDestination(dir.path, transfer.fileName);
      await ChunkCodec.merge(
        expected: ordered,
        chunkPathByIndex: transfer.paths,
        destinationPath: destination,
        encrypted: transfer.encrypted,
        decrypt: transfer.encrypted
            ? (data) async => EncryptionService.instance.decryptFile(
                  context: transfer.fileId,
                  data: data,
                )
            : null,
      );
      _records[transfer.fileId] = TransferRecord(
        fileId: transfer.fileId,
        fileName: transfer.fileName,
        fileSize: ordered.first.fileSize,
        totalChunks: transfer.totalChunks,
        localPath: destination,
        fileMd5: ordered.first.fileMd5,
      );
      await _persist();
      await ChunkCodec.deleteChunks(transfer.paths.values);
      _pending.remove(transfer.fileId);
      await _persist();
      revision.value++;
      onCompleted?.call(transfer.fileId, destination, transfer.fileName);
    } catch (e) {
      transfer.merging = false;
      onFailed?.call(transfer.fileId, "$e");
      debugPrint("大文件合并失败：$e");
    }
  }

  String _uniqueDestination(String directory, String rawName) {
    final safeName = p.basename(rawName).replaceAll(RegExp(r'[\\/:*?"<>|]'), "_");
    final fileName = safeName.isEmpty ? "download" : safeName;
    final ext = p.extension(fileName);
    final base = p.basenameWithoutExtension(fileName);
    var candidate = p.join(directory, fileName);
    var i = 1;
    while (File(candidate).existsSync()) {
      candidate = p.join(directory, "$base($i)$ext");
      i++;
    }
    return candidate;
  }

  /// 合并完成 / 失败的回调，由界面层挂 Toast。
  void Function(String fileId, String path, String fileName)? onCompleted;
  void Function(String fileId, String error)? onFailed;
}

class _PendingTransfer {
  _PendingTransfer(ChunkHeader first)
      : fileId = first.fileId,
        fileName = first.fileName,
        fileSize = first.fileSize,
        totalChunks = first.totalChunks,
        encrypted = first.encrypted,
        fileMd5 = first.fileMd5;

  factory _PendingTransfer.fromSnapshot(PendingTransferSnapshot snapshot) {
    final transfer = _PendingTransfer(snapshot.template);
    for (final header in snapshot.headers.values) {
      if (!transfer.absorb(header)) return transfer;
    }
    for (final entry in snapshot.paths.entries) {
      final header = transfer.headers[entry.key];
      if (header == null) continue;
      final file = File(entry.value);
      if (file.existsSync() && file.lengthSync() == header.chunkSize) {
        transfer.paths[entry.key] = entry.value;
      }
    }
    return transfer;
  }

  final String fileId;
  final String fileName;
  final int fileSize;
  final int totalChunks;
  final bool encrypted;
  final String fileMd5;
  final Map<int, ChunkHeader> headers = {};
  final Map<int, String> paths = {};
  bool merging = false;
  bool retrying = false;

  bool get hasAllChunks {
    if (headers.length != totalChunks) return false;
    for (var i = 0; i < totalChunks; i++) {
      if (!headers.containsKey(i)) return false;
    }
    return true;
  }

  /// 同一下标收到内容不同的分片时，丢弃旧片段等待重新下载。
  bool absorb(ChunkHeader header) {
    if (header.fileId != fileId ||
        header.fileName != fileName ||
        header.fileSize != fileSize ||
        header.totalChunks != totalChunks ||
        header.encrypted != encrypted ||
        header.fileMd5 != fileMd5) {
      return false;
    }
    final old = headers[header.index];
    if (old != null && !old.sameChunk(header)) {
      final oldPath = paths.remove(header.index);
      if (oldPath != null) {
        try {
          File(oldPath).deleteSync();
        } catch (_) {}
      }
    }
    headers[header.index] = header;
    return true;
  }

  PendingTransferSnapshot toSnapshot() => PendingTransferSnapshot(
        template: headers.values.isNotEmpty ? headers.values.first : _templateHeader(),
        headers: Map<int, ChunkHeader>.from(headers),
        paths: Map<int, String>.from(paths),
      );

  ChunkHeader _templateHeader() => ChunkHeader(
        fileId: fileId,
        fileName: fileName,
        fileSize: fileSize,
        totalChunks: totalChunks,
        index: 0,
        chunkSize: 1,
        chunkMd5: ''.padLeft(32, '0'),
        encrypted: encrypted,
        fileMd5: fileMd5,
        wireMd5: ''.padLeft(32, '0'),
        plainMd5: ''.padLeft(32, '0'),
        plainChunkSize: 1,
      );
}
