import 'package:flutter_test/flutter_test.dart';
import 'package:tencent_cloud_chat_demo/utils/file_transfer/chunk_codec.dart';
import 'package:tencent_cloud_chat_demo/utils/file_transfer/file_transfer_service.dart';

ChunkHeader _header({int index = 0, int totalChunks = 4}) => ChunkHeader(
      fileId: "f1",
      conversationID: "c2c_test",
      fileName: "movie.mp4",
      fileSize: 300 * 1024 * 1024,
      totalChunks: totalChunks,
      index: index,
      chunkSize: 20 * 1024 * 1024,
      chunkMd5: "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
      fileMd5: "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb",
      wireMd5: "cccccccccccccccccccccccccccccccc",
      plainMd5: "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
      plainChunkSize: 20 * 1024 * 1024,
      messageID: "msg-$index",
    );

void main() {
  group("分片消息对 UI 不可见", () {
    test("只有第 0 片参与渲染", () {
      expect(FileTransferService.shouldHide(_header(index: 0).encode()), isFalse);
      expect(FileTransferService.shouldHide(_header(index: 1).encode()), isTrue);
      expect(FileTransferService.shouldHide(_header(index: 3).encode()), isTrue);
    });

    test("非分片消息和旧协议一律照常渲染", () {
      for (final data in [
        null,
        "",
        "{}",
        "not json",
        '{"v":1,"fid":"x","idx":1}',
        '{"v":2,"fid":"x","idx":1}'
      ]) {
        expect(FileTransferService.shouldHide(data), isFalse, reason: "cloudCustomData=$data");
      }
    });

    test("其它业务占用 cloudCustomData 也不会被误判", () {
      expect(FileTransferService.shouldHide('{"fid":"chat_custom","idx":1}'), isFalse);
    });
  });

  group("传输索引", () {
    test("记录能原样序列化回来", () {
      const record = TransferRecord(
        fileId: "f1",
        fileName: "movie.mp4",
        fileSize: 300,
        totalChunks: 4,
        localPath: "/tmp/movie.mp4",
        fileMd5: "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb",
      );

      final restored = TransferRecord.fromJson(record.toJson());
      expect(restored, isNotNull);
      expect(restored!.fileId, record.fileId);
      expect(restored.fileName, record.fileName);
      expect(restored.fileSize, record.fileSize);
      expect(restored.totalChunks, record.totalChunks);
      expect(restored.localPath, record.localPath);
      expect(restored.fileMd5, record.fileMd5);
    });

    test("缺字段的脏数据直接丢弃", () {
      expect(TransferRecord.fromJson({"fid": "f1"}), isNull);
      expect(TransferRecord.fromJson({"path": "/tmp/a"}), isNull);
      expect(TransferRecord.fromJson("f1"), isNull);
    });
  });

  group("分片大小配置", () {
    test("90MB 档位可用，超出上限才夹住", () {
      final service = FileTransferService.instance;
      final original = service.chunkSizeBytes;
      try {
        service.chunkSizeBytes = 90 * 1024 * 1024;
        expect(service.chunkSizeBytes, 90 * 1024 * 1024);
        service.chunkSizeBytes = 120 * 1024 * 1024;
        expect(service.chunkSizeBytes, ChunkCodec.maxChunkBytes);
        service.chunkSizeBytes = 512 * 1024;
        expect(service.chunkSizeBytes, FileTransferService.minChunkBytes);
      } finally {
        service.chunkSizeBytes = original;
      }
    });

    test("配置值大于文件且文件超过阈值时至少切两片", () {
      final service = FileTransferService.instance;
      final original = service.chunkSizeBytes;
      try {
        service.chunkSizeBytes = 90 * 1024 * 1024;
        expect(
          service.effectiveChunkSizeBytes(60 * 1024 * 1024),
          30 * 1024 * 1024,
        );
        expect(
          service.effectiveChunkSizeBytes(300 * 1024 * 1024),
          90 * 1024 * 1024,
        );
      } finally {
        service.chunkSizeBytes = original;
      }
    });
  });
}
