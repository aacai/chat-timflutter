import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

/// 分片消息的 cloudCustomData 载荷版本。不做旧协议兼容：v1 消息一律忽略，
/// 避免旧字段缺校验导致坏片被合并进最终文件。
const int chunkProtocolVersion = 2;

final RegExp _md5Pattern = RegExp(r'^[0-9a-fA-F]{32}$');

/// 单个分片的元信息，随消息的 cloudCustomData 一起下发，不放进文件名。
class ChunkHeader {
  final String fileId;
  final String conversationID;
  final String fileName;
  final int fileSize;
  final int totalChunks;
  final int index;

  /// 实际上传的字节数。加密时是密文长度，未加密时等于 [plainChunkSize]。
  final int chunkSize;

  /// 历史字段：明文分片的 MD5；老版本加密消息也用它校验解密后的内容。
  final String chunkMd5;

  /// 该分片是否经过端到端加密（字节已被加密信封替换）。
  final bool encrypted;

  /// 整个文件的 MD5，合并完成后做最终校验。
  final String fileMd5;

  /// 网络上实际传输字节的 MD5（加密时即密文 MD5）。
  final String wireMd5;

  /// 解密后明文分片的 MD5；未加密时与 [chunkMd5] 相同。
  final String plainMd5;

  /// 解密后明文分片大小；老版本消息该值为 0。
  final int plainChunkSize;

  /// 收到该分片所在的消息 ID，用于断点续传时重下缺失分片。
  final String messageID;

  const ChunkHeader({
    required this.fileId,
    this.conversationID = '',
    required this.fileName,
    required this.fileSize,
    required this.totalChunks,
    required this.index,
    required this.chunkSize,
    required this.chunkMd5,
    this.encrypted = false,
    this.fileMd5 = '',
    this.wireMd5 = '',
    this.plainMd5 = '',
    this.plainChunkSize = 0,
    this.messageID = '',
  });

  Map<String, dynamic> _toJson() => {
        "v": chunkProtocolVersion,
        "fid": fileId,
        "cid": conversationID,
        "name": fileName,
        "size": fileSize,
        "total": totalChunks,
        "idx": index,
        "csize": chunkSize,
        "md5": chunkMd5,
        "enc": encrypted,
        "fmd5": fileMd5,
        "wmd5": wireMd5,
        "pmd5": plainMd5,
        "psize": plainChunkSize,
        "mid": messageID,
      };

  String encode() => jsonEncode(_toJson());

  /// 只有我们自己的分片消息才带这个标记，其它消息一律返回 null，交回给正常渲染。
  ///
  /// 这里顺手做完整的结构校验：坏消息不能被当成有效分片，否则会污染合并状态。
  static ChunkHeader? decode(String? cloudCustomData) {
    if (cloudCustomData == null ||
        cloudCustomData.isEmpty ||
        !cloudCustomData.startsWith("{")) {
      return null;
    }
    try {
      final json = jsonDecode(cloudCustomData);
      if (json is! Map || json["v"] != chunkProtocolVersion) {
        return null;
      }
      final fileId = json["fid"] as String? ?? "";
      final conversationID = json["cid"] as String? ?? "";
      final fileSize = (json["size"] as num?)?.toInt() ?? 0;
      final totalChunks = (json["total"] as num?)?.toInt() ?? 0;
      final index = (json["idx"] as num?)?.toInt() ?? -1;
      final chunkSize = (json["csize"] as num?)?.toInt() ?? 0;
      final chunkMd5 = json["md5"] as String? ?? "";
      if (fileId.isEmpty ||
          fileSize <= 0 ||
          totalChunks <= 0 ||
          index < 0 ||
          index >= totalChunks ||
          chunkSize <= 0) {
        return null;
      }
      final fileMd5 = json["fmd5"] as String? ?? "";
      final wireMd5 = json["wmd5"] as String? ?? "";
      final plainMd5 = json["pmd5"] as String? ?? "";
      final plainChunkSize = (json["psize"] as num?)?.toInt() ?? 0;
      if (fileId.isEmpty ||
          conversationID.isEmpty ||
          fileSize <= 0 ||
          totalChunks <= 0 ||
          index < 0 ||
          index >= totalChunks ||
          chunkSize <= 0 ||
          plainChunkSize <= 0 ||
          [chunkMd5, fileMd5, wireMd5, plainMd5].any((s) => !_md5Pattern.hasMatch(s)) ||
          chunkMd5 != plainMd5) {
        return null;
      }
      return ChunkHeader(
        fileId: fileId,
        conversationID: conversationID,
        fileName: json["name"] as String? ?? "",
        fileSize: fileSize,
        totalChunks: totalChunks,
        index: index,
        chunkSize: chunkSize,
        chunkMd5: chunkMd5,
        encrypted: json["enc"] as bool? ?? false,
        fileMd5: fileMd5,
        wireMd5: wireMd5,
        plainMd5: plainMd5,
        plainChunkSize: plainChunkSize,
        messageID: json["mid"] as String? ?? "",
      );
    } catch (_) {
      return null;
    }
  }

  ChunkHeader copyWith({
    String? fileId,
    String? conversationID,
    String? fileName,
    int? fileSize,
    int? totalChunks,
    int? index,
    int? chunkSize,
    String? chunkMd5,
    bool? encrypted,
    String? fileMd5,
    String? wireMd5,
    String? plainMd5,
    int? plainChunkSize,
    String? messageID,
  }) {
    return ChunkHeader(
      fileId: fileId ?? this.fileId,
      conversationID: conversationID ?? this.conversationID,
      fileName: fileName ?? this.fileName,
      fileSize: fileSize ?? this.fileSize,
      totalChunks: totalChunks ?? this.totalChunks,
      index: index ?? this.index,
      chunkSize: chunkSize ?? this.chunkSize,
      chunkMd5: chunkMd5 ?? this.chunkMd5,
      encrypted: encrypted ?? this.encrypted,
      fileMd5: fileMd5 ?? this.fileMd5,
      wireMd5: wireMd5 ?? this.wireMd5,
      plainMd5: plainMd5 ?? this.plainMd5,
      plainChunkSize: plainChunkSize ?? this.plainChunkSize,
      messageID: messageID ?? this.messageID,
    );
  }

  /// 同一个文件的所有分片必须共用一套元信息，否则坚决不合并且报错。
  bool sameTransfer(ChunkHeader other) =>
      fileId == other.fileId &&
      conversationID == other.conversationID &&
      fileName == other.fileName &&
      fileSize == other.fileSize &&
      totalChunks == other.totalChunks &&
      encrypted == other.encrypted &&
      fileMd5 == other.fileMd5;

  /// 同一下标再次出现时，只有字节内容也一致才算重复消息。
  bool sameChunk(ChunkHeader other) =>
      sameTransfer(other) &&
      index == other.index &&
      chunkSize == other.chunkSize &&
      chunkMd5 == other.chunkMd5 &&
      wireMd5 == other.wireMd5 &&
      plainMd5 == other.plainMd5 &&
      plainChunkSize == other.plainChunkSize;
}

/// 切分出来的一个分片。
class ChunkArtifact {
  final int index;
  final String path;
  final int size;
  final String md5;

  const ChunkArtifact({
    required this.index,
    required this.path,
    required this.size,
    required this.md5,
  });
}

/// 大文件分片的纯文件算法，不依赖 IM，可单独测试。
///
/// 读写全部走 64KB 缓冲的流式拷贝。
/// 单片上限恢复为 90MB，具体用多大由发送端设置决定；接收端从消息头读取每片大小，
/// 不依赖本地设置。超过分片阈值但配置值 >= 文件大小时，发送端会至少切成两片。
class ChunkCodec {
  static const int maxChunkBytes = 90 * 1024 * 1024;
  static const int _copyBufferSize = 64 * 1024;

  static String chunkFileName(String fileId, int index) => "$fileId.part$index.chunk";

  static String md5OfBytes(List<int> bytes) {
    final digest = ChunkDigest();
    digest.add(bytes);
    return digest.finish();
  }

  static Future<String> md5OfFile(String path) {
    final digest = ChunkDigest();
    return File(path).openRead().forEach(digest.add).then((_) => digest.finish());
  }

  /// 生成一个不会撞车的传输 ID；已有整文件 MD5 时让它参与，便于跨设备识别同一文件。
  static String newFileId(String fileName, int fileSize, {String fileMd5 = ''}) {
    final nonce = fileMd5.isEmpty ? const Uuid().v4() : fileMd5;
    return md5.convert(utf8.encode("$fileName|$fileSize|$nonce")).toString();
  }

  /// 把源文件切成 chunkBytes 大小的分片，落到 [directory]，返回每片的路径 / 大小 / MD5。
  static Future<List<ChunkArtifact>> split({
    required String sourcePath,
    required String directory,
    required String fileId,
    int chunkBytes = maxChunkBytes,
  }) async {
    final source = File(sourcePath);
    final fileSize = await source.length();
    if (chunkBytes <= 0) {
      throw ArgumentError.value(chunkBytes, "chunkBytes", "必须大于 0");
    }
    final totalChunks = (fileSize / chunkBytes).ceil();
    final artifacts = <ChunkArtifact>[];
    final raf = await source.open();
    try {
      for (var i = 0; i < totalChunks; i++) {
        final offset = i * chunkBytes;
        final length = fileSize - offset < chunkBytes ? fileSize - offset : chunkBytes;
        final chunkPath = p.join(directory, chunkFileName(fileId, i));
        final digest = ChunkDigest();
        final out = File(chunkPath);
        final IOSink outSink = out.openWrite();
        try {
          await raf.setPosition(offset);
          var remaining = length;
          while (remaining > 0) {
            final buffer = await raf.read(remaining < _copyBufferSize ? remaining : _copyBufferSize);
            if (buffer.isEmpty) {
              throw FileSystemException("源文件意外结束", sourcePath);
            }
            remaining -= buffer.length;
            outSink.add(buffer);
            digest.add(buffer);
          }
        } finally {
          await outSink.close();
        }
        artifacts.add(ChunkArtifact(index: i, path: chunkPath, size: length, md5: digest.finish()));
      }
    } finally {
      await raf.close();
    }
    return artifacts;
  }

  /// 按 index 顺序合并分片，逐片校验传输字节与明文，最后校验整文件大小和 MD5。
  ///
  /// 写临时文件成功后才原子改名，失败时删除临时文件，绝不留下半个目标文件。
  static Future<String> merge({
    required List<ChunkHeader> expected,
    required Map<int, String> chunkPathByIndex,
    required String destinationPath,
    bool encrypted = false,
    Future<Uint8List> Function(Uint8List)? decrypt,
  }) async {
    if (expected.isEmpty) {
      throw StateError("分片列表为空");
    }
    final ordered = [...expected]..sort((a, b) => a.index.compareTo(b.index));
    for (var i = 0; i < ordered.length; i++) {
      if (ordered[i].index != i) {
        throw StateError("分片序号不连续：缺少第 $i 片");
      }
      if (!ordered[i].sameTransfer(ordered.first)) {
        throw const FormatException("同一文件的分片元数据不一致");
      }
    }
    final first = ordered.first;
    if (encrypted != first.encrypted) {
      throw const FormatException("分片加密标记与元数据不一致");
    }
    if (encrypted && decrypt == null) {
      throw StateError("加密分片缺少解密器");
    }

    final tempPath = "$destinationPath.partial";
    final temp = File(tempPath);
    if (await temp.exists()) {
      await temp.delete();
    }
    final sink = temp.openWrite();
    final wholeFileDigest = ChunkDigest();
    try {
      for (final header in ordered) {
        final path = chunkPathByIndex[header.index];
        if (path == null) {
          throw StateError("缺少第 ${header.index} 片");
        }
        final chunkFile = File(path);
        if (!await chunkFile.exists()) {
          throw FileSystemException("分片文件不存在", path);
        }
        if (await chunkFile.length() != header.chunkSize) {
          throw FormatException("第 ${header.index} 片大小与元数据不符");
        }
        if (await md5OfFile(path) != header.wireMd5) {
          throw FormatException("第 ${header.index} 片内容校验失败");
        }
        if (header.encrypted) {
          final plain = await decrypt!(await chunkFile.readAsBytes());
          if (plain.length != header.plainChunkSize) {
            throw FormatException("第 ${header.index} 片解密后大小不符");
          }
          if (md5OfBytes(plain) != header.plainMd5) {
            throw FormatException("第 ${header.index} 片解密后 MD5 校验失败");
          }
          sink.add(plain);
          wholeFileDigest.add(plain);
        } else {
          await sink.addStream(chunkFile.openRead().map((bytes) {
            wholeFileDigest.add(bytes);
            return bytes;
          }));
        }
      }
      await sink.flush();
      await sink.close();
    } catch (e) {
      try {
        await sink.close();
      } catch (_) {}
      try {
        if (await temp.exists()) await temp.delete();
      } catch (_) {}
      rethrow;
    }

    final mergedSize = await temp.length();
    if (mergedSize != first.fileSize) {
      await temp.delete();
      throw const FormatException("合并后大小与元数据不符");
    }
    if (wholeFileDigest.finish() != first.fileMd5) {
      await temp.delete();
      throw const FormatException("合并后文件 MD5 与元数据不符");
    }

    final target = File(destinationPath);
    if (await target.exists()) {
      await target.delete();
    }
    await temp.rename(destinationPath);
    return destinationPath;
  }

  static Future<void> deleteChunks(Iterable<String> paths) async {
    for (final path in paths) {
      try {
        await File(path).delete();
      } catch (_) {
        // 分片已被清理过不该影响主流程
      }
    }
  }
}

/// 边读边算 MD5，不用把整个文件读进内存。
class ChunkDigest {
  final _collector = _DigestCollector();
  late final _input = md5.startChunkedConversion(_collector);

  void add(List<int> bytes) {
    _input.add(bytes is Uint8List ? bytes : Uint8List.fromList(bytes));
  }

  String finish() {
    _input.close();
    return _collector.digest.toString();
  }
}

class _DigestCollector implements Sink<Digest> {
  Digest? digest;

  @override
  void add(Digest data) => digest = data;

  @override
  void close() {}
}
