import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tencent_cloud_chat_demo/utils/file_transfer/chunk_codec.dart';

Uint8List _pattern(int length, int seed) {
  final rand = Random(seed);
  return Uint8List.fromList(List<int>.generate(length, (_) => rand.nextInt(256)));
}

String _md5(List<int> bytes) => ChunkCodec.md5OfBytes(bytes);

List<ChunkHeader> _headers({
  required String fileId,
  required String name,
  required int totalSize,
  required String fileMd5,
  required List<ChunkArtifact> parts,
}) {
  return parts
      .map((part) => ChunkHeader(
            fileId: fileId,
            conversationID: "c2c_test",
            fileName: name,
            fileSize: totalSize,
            totalChunks: parts.length,
            index: part.index,
            chunkSize: part.size,
            chunkMd5: part.md5,
            fileMd5: fileMd5,
            wireMd5: part.md5,
            plainMd5: part.md5,
            plainChunkSize: part.size,
          ))
      .toList();
}

void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp("chunk_codec_test");
  });

  tearDown(() async {
    if (await dir.exists()) {
      await dir.delete(recursive: true);
    }
  });

  group("ChunkHeader", () {
    test("encode/decode 往返一致", () {
      const header = ChunkHeader(
        fileId: "f1",
        conversationID: "c2c_test",
        fileName: "报告.zip",
        fileSize: 1234567,
        totalChunks: 14,
        index: 13,
        chunkSize: 90 * 1024,
        chunkMd5: "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
        fileMd5: "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb",
        wireMd5: "cccccccccccccccccccccccccccccccc",
        plainMd5: "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
        plainChunkSize: 90 * 1024,
      );

      final decoded = ChunkHeader.decode(header.encode());

      expect(decoded, isNotNull);
      expect(decoded!.fileId, "f1");
      expect(decoded.fileName, "报告.zip");
      expect(decoded.totalChunks, 14);
      expect(decoded.index, 13);
      expect(decoded.fileMd5, header.fileMd5);
      expect(decoded.wireMd5, header.wireMd5);
      expect(decoded.plainChunkSize, header.plainChunkSize);
    });

    test("非分片和旧协议消息一律解不出来", () {
      expect(ChunkHeader.decode(null), isNull);
      expect(ChunkHeader.decode(""), isNull);
      expect(ChunkHeader.decode("not json"), isNull);
      expect(ChunkHeader.decode('{"messageFeature":{"needTyping":1,"version":1}}'), isNull);
      expect(ChunkHeader.decode('{"v":1,"fid":"x"}'), isNull);
      expect(ChunkHeader.decode('{"v":$chunkProtocolVersion}'), isNull);
    });

    test("缺校验字段的分片头被拒绝", () {
      const header = ChunkHeader(
        fileId: "f1",
        conversationID: "c2c_test",
        fileName: "a.bin",
        fileSize: 100,
        totalChunks: 1,
        index: 0,
        chunkSize: 100,
        chunkMd5: "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
      );
      final json = jsonDecode(header.encode()) as Map<String, dynamic>;
      json.remove("fmd5");
      expect(ChunkHeader.decode(jsonEncode(json)), isNull);
    });
  });

  group("ChunkCodec", () {
    test("按边界切分，末片为余数", () async {
      final bytes = _pattern(1000, 7);
      final source = File('${dir.path}/source.bin')..writeAsBytesSync(bytes);

      final parts = await ChunkCodec.split(
        sourcePath: source.path,
        directory: dir.path,
        fileId: "fid",
        chunkBytes: 300,
      );

      expect(parts.map((e) => e.size), [300, 300, 300, 100]);
      expect(parts.map((e) => e.index), [0, 1, 2, 3]);
      expect(parts.every((part) => File(part.path).lengthSync() == part.size), isTrue);
    });

    test("整除时不产生 0 字节末片", () async {
      final source = File('${dir.path}/exact.bin')..writeAsBytesSync(_pattern(600, 8));

      final parts = await ChunkCodec.split(
        sourcePath: source.path,
        directory: dir.path,
        fileId: "fid",
        chunkBytes: 300,
      );

      expect(parts.length, 2);
      expect(parts.last.size, 300);
    });

    test("切分再合并能还原原文件", () async {
      final bytes = _pattern(10 * 1024 * 1024 + 513, 9);
      final source = File('${dir.path}/big.bin')..writeAsBytesSync(bytes);

      final parts = await ChunkCodec.split(
        sourcePath: source.path,
        directory: dir.path,
        fileId: "fid",
        chunkBytes: 2 * 1024 * 1024,
      );
      final merged = await ChunkCodec.merge(
        expected: _headers(
          fileId: "fid",
          name: "big.bin",
          totalSize: bytes.length,
          fileMd5: _md5(bytes),
          parts: parts,
        ),
        chunkPathByIndex: {for (final part in parts) part.index: part.path},
        destinationPath: '${dir.path}/restored.bin',
      );

      expect(File(merged).readAsBytesSync(), bytes);
      expect(await ChunkCodec.md5OfFile(merged), _md5(bytes));
    });

    test("分片乱序到达仍按 index 合并", () async {
      final bytes = _pattern(1000, 77);
      final source = File('${dir.path}/shuffled.bin')..writeAsBytesSync(bytes);
      final parts = await ChunkCodec.split(
        sourcePath: source.path,
        directory: dir.path,
        fileId: "fid",
        chunkBytes: 250,
      );
      final shuffled = parts.reversed.toList();

      final merged = await ChunkCodec.merge(
        expected: _headers(
          fileId: "fid",
          name: "shuffled.bin",
          totalSize: bytes.length,
          fileMd5: _md5(bytes),
          parts: shuffled,
        ),
        chunkPathByIndex: {for (final part in shuffled) part.index: part.path},
        destinationPath: '${dir.path}/shuffled-out.bin',
      );

      expect(File(merged).readAsBytesSync(), bytes);
    });

    test("加密分片解密后校验明文 MD5", () async {
      final bytes = _pattern(2048, 91);
      final source = File('${dir.path}/encrypted.bin')..writeAsBytesSync(bytes);
      final parts = await ChunkCodec.split(
        sourcePath: source.path,
        directory: dir.path,
        fileId: "fid",
        chunkBytes: 512,
      );
      final wirePaths = <int, String>{};
      final headers = <ChunkHeader>[];
      for (final part in parts) {
        final plain = File(part.path).readAsBytesSync();
        final wire = Uint8List.fromList(plain.map((b) => b ^ 0xA5).toList());
        final wirePath = '${part.path}.enc';
        File(wirePath).writeAsBytesSync(wire);
        wirePaths[part.index] = wirePath;
        headers.add(ChunkHeader(
          fileId: "fid",
          conversationID: "c2c_test",
          fileName: "encrypted.bin",
          fileSize: bytes.length,
          totalChunks: parts.length,
          index: part.index,
          chunkSize: wire.length,
          chunkMd5: part.md5,
          encrypted: true,
          fileMd5: _md5(bytes),
          wireMd5: _md5(wire),
          plainMd5: part.md5,
          plainChunkSize: part.size,
        ));
      }

      final merged = await ChunkCodec.merge(
        expected: headers,
        chunkPathByIndex: wirePaths,
        destinationPath: '${dir.path}/decrypted.bin',
        encrypted: true,
        decrypt: (data) async => Uint8List.fromList(data.map((b) => b ^ 0xA5).toList()),
      );

      expect(File(merged).readAsBytesSync(), bytes);
    });

    test("缺片时合并不落地半个文件", () async {
      final bytes = _pattern(900, 10);
      final source = File('${dir.path}/missing.bin')..writeAsBytesSync(bytes);
      final parts = await ChunkCodec.split(
        sourcePath: source.path,
        directory: dir.path,
        fileId: "fid",
        chunkBytes: 300,
      );
      final destination = '${dir.path}/should_not_exist.bin';

      await expectLater(
        ChunkCodec.merge(
          expected: _headers(
            fileId: "fid",
            name: "missing.bin",
            totalSize: bytes.length,
            fileMd5: _md5(bytes),
            parts: parts,
          ),
          chunkPathByIndex: {for (final part in parts.take(2)) part.index: part.path},
          destinationPath: destination,
        ),
        throwsStateError,
      );
      expect(File(destination).existsSync(), isFalse);
    });

    test("分片被篡改时内容校验拦下来", () async {
      final bytes = _pattern(600, 11);
      final source = File('${dir.path}/tampered.bin')..writeAsBytesSync(bytes);
      final parts = await ChunkCodec.split(
        sourcePath: source.path,
        directory: dir.path,
        fileId: "fid",
        chunkBytes: 300,
      );
      File(parts.first.path).writeAsBytesSync(Uint8List(300));

      await expectLater(
        ChunkCodec.merge(
          expected: _headers(
            fileId: "fid",
            name: "tampered.bin",
            totalSize: bytes.length,
            fileMd5: _md5(bytes),
            parts: parts,
          ),
          chunkPathByIndex: {for (final part in parts) part.index: part.path},
          destinationPath: '${dir.path}/out.bin',
        ),
        throwsFormatException,
      );
    });

    test("整文件 MD5 不符时拒绝落地", () async {
      final bytes = _pattern(600, 12);
      final source = File('${dir.path}/filemd5.bin')..writeAsBytesSync(bytes);
      final parts = await ChunkCodec.split(
        sourcePath: source.path,
        directory: dir.path,
        fileId: "fid",
        chunkBytes: 300,
      );
      final headers = _headers(
        fileId: "fid",
        name: "filemd5.bin",
        totalSize: bytes.length,
        fileMd5: "00000000000000000000000000000000",
        parts: parts,
      );

      await expectLater(
        ChunkCodec.merge(
          expected: headers,
          chunkPathByIndex: {for (final part in parts) part.index: part.path},
          destinationPath: '${dir.path}/bad-md5.bin',
        ),
        throwsFormatException,
      );
      expect(File('${dir.path}/bad-md5.bin').existsSync(), isFalse);
    });

    test("newFileId 每次不同，传入文件 MD5 时稳定", () {
      expect(ChunkCodec.newFileId("a.bin", 1), isNot(ChunkCodec.newFileId("a.bin", 1)));
      expect(
        ChunkCodec.newFileId("a.bin", 1, fileMd5: "abc"),
        ChunkCodec.newFileId("a.bin", 1, fileMd5: "abc"),
      );
    });

    test("deleteChunks 忽略不存在的文件", () async {
      final source = File('${dir.path}/del.bin')..writeAsBytesSync(utf8.encode("x"));
      final parts = await ChunkCodec.split(
        sourcePath: source.path,
        directory: dir.path,
        fileId: "fid",
        chunkBytes: 1,
      );

      await ChunkCodec.deleteChunks([...parts.map((e) => e.path), '${dir.path}/ghost.chunk']);

      expect(parts.every((part) => !File(part.path).existsSync()), isTrue);
    });
  });
}
