import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tencent_cloud_chat_sdk/enum/group_member_filter_enum.dart';
import 'package:tencent_cloud_chat_sdk/models/v2_tim_user_full_info.dart'
    if (dart.library.html) 'package:tencent_cloud_chat_sdk/web/compatible_models/v2_tim_user_full_info.dart';
import 'package:tencent_cloud_chat_sdk/tencent_im_sdk_plugin.dart';

import 'secure_channel.dart';

/// 严格端到端加密总线。
///
/// 不做明文降级：拿不到收件人公钥、格式不匹配、解密失败都直接抛错。
/// 群聊采用“内容密钥 + 每成员公钥封装”的方式，消息只发一份密文，
/// 每个成员从 header 里取自己那一份被封装的内容密钥。
/// C2C 使用双方 userID 排序派生的统一上下文，避免两端 conversationID 不同导致解不开。
class EncryptionService {
  EncryptionService._();

  static final EncryptionService instance = EncryptionService._();

  static const String _privKeyPref = 'e2ee_private_key';
  static const String _pubKeyMarker = '§K1§';
  static const String _envelopeMarker = '§E2§';
  static const int _wrapHeaderBytes = 32 + 12 + 16;

  static final Uint8List _envelopeMarkerBytes =
      Uint8List.fromList(utf8.encode(_envelopeMarker));

  final X25519 _x25519 = X25519();
  final Chacha20 _cipher = Chacha20.poly1305Aead();
  final Hkdf _kdf = Hkdf(hmac: Hmac.sha256(), outputLength: 32);

  SimpleKeyPair? _identity;
  final Map<String, List<int>> _peerCache = {};
  String? _cachedSelfUserID;

  Future<SimpleKeyPair> get identity async {
    if (_identity == null) await _ensureLoaded();
    return _identity!;
  }

  Future<void> _ensureLoaded() async {
    if (_identity != null) return;
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_privKeyPref);
    if (raw != null && raw.isNotEmpty) {
      _identity = await SecureChannel.identityFrom(base64Decode(raw));
    } else {
      final priv = await SecureChannel.generatePrivateKey();
      _identity = await SecureChannel.identityFrom(priv);
      await prefs.setString(_privKeyPref, base64Encode(priv));
    }
  }

  Future<List<int>> get publicKey async => SecureChannel.publicKeyOf(await identity);

  /// 当前登录 userID：缓存优先，缺失时回退到 IM SDK。
  Future<String> get currentUserID async {
    if (_cachedSelfUserID != null && _cachedSelfUserID!.isNotEmpty) {
      return _cachedSelfUserID!;
    }
    final res = await TencentImSDKPlugin.v2TIMManager.getLoginUser();
    final id = res.data ?? '';
    if (id.isNotEmpty) _cachedSelfUserID = id;
    return id;
  }

  /// 登录后调用：确保身份密钥就绪，并把公钥发布到个人签名。
  Future<void> init() async {
    await _ensureLoaded();
    await publishPublicKey();
  }

  Future<void> publishPublicKey() async {
    final pk = base64Encode(await publicKey);
    try {
      await TencentImSDKPlugin.v2TIMManager.setSelfInfo(
        userFullInfo: V2TimUserFullInfo(selfSignature: '$_pubKeyMarker$pk'),
      );
    } catch (e) {
      debugPrint("发布 E2EE 公钥失败：$e");
    }
  }

  Future<List<int>?> peerPublicKey(String userID) async {
    if (userID.isEmpty) return null;
    if (_peerCache.containsKey(userID)) return _peerCache[userID];
    try {
      final res = await TencentImSDKPlugin.v2TIMManager
          .getUsersInfo(userIDList: [userID]);
      final list = res.data;
      if (list != null && list.isNotEmpty) {
        final key = _parse(list.first.selfSignature ?? '');
        if (key != null) {
          _peerCache[userID] = key;
          return key;
        }
      }
    } catch (e) {
      debugPrint("获取对端公钥失败：$e");
    }
    return null;
  }

  List<int>? _parse(String signature) {
    if (!signature.startsWith(_pubKeyMarker)) return null;
    try {
      return base64Decode(signature.substring(_pubKeyMarker.length));
    } catch (_) {
      return null;
    }
  }

  /// 登出/切换账号时清掉对端缓存和登录 ID，避免串号。
  void clearPeerCache() {
    _peerCache.clear();
    _cachedSelfUserID = null;
  }

  static bool isC2C(String conversationID) =>
      conversationID.isEmpty || !conversationID.startsWith('group_');

  Future<String> _selfUserID() async {
    final id = await currentUserID;
    if (id.isEmpty) throw StateError('未登录，无法使用端到端加密');
    return id;
  }

  static String _peerUserIDFromConversation(String conversationID) {
    const prefix = 'c2c_';
    if (conversationID.startsWith(prefix) && conversationID.length > prefix.length) {
      return conversationID.substring(prefix.length);
    }
    return conversationID;
  }

  /// C2C 上下文与“我从哪个会话看”无关，双方算出的值必须一致。
  Future<String> _contextForConversation(String conversationID) async {
    if (!isC2C(conversationID)) return conversationID;
    final self = await _selfUserID();
    final peer = _peerUserIDFromConversation(conversationID);
    if (self.isEmpty || peer.isEmpty) return conversationID;
    return SecureChannel.pairContext(self, peer);
  }

  /// 会话收件人：C2C 为双方；群聊为全部当前成员，始终包含自己。
  Future<List<String>> _recipientsFor(String conversationID) async {
    final self = await _selfUserID();
    final ids = <String>{self};
    if (isC2C(conversationID)) {
      final peer = conversationID.startsWith('c2c_') && conversationID.length > 4
          ? conversationID.substring(4)
          : conversationID;
      if (peer.isNotEmpty) ids.add(peer);
      return ids.toList();
    }
    final groupID = conversationID.substring('group_'.length);
    var nextSeq = '0';
    for (var page = 0; page < 20; page++) {
      final res = await TencentImSDKPlugin.v2TIMManager
          .getGroupManager()
          .getGroupMemberList(
            groupID: groupID,
            filter: GroupMemberFilterTypeEnum.V2TIM_GROUP_MEMBER_FILTER_ALL,
            nextSeq: nextSeq,
            count: 100,
          );
      if (res.code != 0) break;
      final members = res.data?.memberInfoList ?? const [];
      for (final member in members) {
        final id = member.userID;
        if (id.isNotEmpty) ids.add(id);
      }
      final next = res.data?.nextSeq ?? '0';
      if (next.isEmpty || next == '0' || members.isEmpty) break;
      nextSeq = next;
    }
    if (ids.length < 2) {
      throw StateError('无法获取群成员，禁止明文降级');
    }
    return ids.toList();
  }

  Future<List<int>> _randomContentKey() async =>
      List<int>.generate(32, (_) => Random.secure().nextInt(256));

  Future<String> _wrapKey({
    required List<int> key,
    required String userID,
    required String context,
  }) async {
    final pk = await peerPublicKey(userID);
    if (pk == null) {
      throw StateError('缺少 $userID 的公钥，已取消发送而不是明文降级');
    }
    final ephemeral = await _x25519.newKeyPair();
    final shared = await _x25519.sharedSecretKey(
      keyPair: ephemeral,
      remotePublicKey: SimplePublicKey(pk, type: KeyPairType.x25519),
    );
    final kek = await _kdf.deriveKey(
      secretKey: shared,
      nonce: utf8.encode('chat-e2ee-v2-wrap|$context'),
    );
    final box = await _cipher.encrypt(key, secretKey: kek);
    return base64Encode([
      ...await SecureChannel.publicKeyOf(ephemeral),
      ...box.nonce,
      ...box.mac.bytes,
      ...box.cipherText,
    ]);
  }

  Future<List<int>> _unwrapKey({
    required String wrapped,
    required String context,
  }) async {
    final body = base64Decode(wrapped);
    if (body.length < _wrapHeaderBytes) {
      throw const FormatException('密钥信封不完整');
    }
    final shared = await _x25519.sharedSecretKey(
      keyPair: await identity,
      remotePublicKey: SimplePublicKey(
        body.sublist(0, 32),
        type: KeyPairType.x25519,
      ),
    );
    final kek = await _kdf.deriveKey(
      secretKey: shared,
      nonce: utf8.encode('chat-e2ee-v2-wrap|$context'),
    );
    return _cipher.decrypt(
      SecretBox(
        body.sublist(_wrapHeaderBytes),
        nonce: body.sublist(32, 44),
        mac: Mac(body.sublist(44, _wrapHeaderBytes)),
      ),
      secretKey: kek,
    );
  }

  Future<Map<String, dynamic>> _buildHeader({
    required String conversationID,
    required String context,
    required List<int> contentKey,
    required List<int> nonce,
    required List<int> mac,
  }) async {
    final recipients = await _recipientsFor(conversationID);
    final wrapped = <String, String>{};
    for (final userID in recipients) {
      wrapped[userID] = await _wrapKey(
        key: contentKey,
        userID: userID,
        context: context,
      );
    }
    return {
      'v': 2,
      'c': conversationID,
      'x': context,
      'r': wrapped,
      'n': base64Encode(nonce),
      'm': base64Encode(mac),
    };
  }

  /// 解密时上下文完全以信封头为准：C2C 双方 conversationID 不同，
  /// 不能用本地会话 ID 去校验，否则对方永远解不开。
  Future<_OpenedEnvelope> _open({
    required Map<String, dynamic> header,
    required List<int> cipherText,
  }) async {
    if (header['v'] != 2) {
      throw const FormatException('不是 E2EE v2 信封');
    }
    final storedContext = header['x'];
    if (storedContext is! String || storedContext.isEmpty) {
      throw const FormatException('加密信封上下文缺失');
    }
    final rawRecipients = header['r'];
    if (rawRecipients is! Map) {
      throw const FormatException('加密信封缺少收件人');
    }
    final self = await _selfUserID();
    final wrapped = rawRecipients[self];
    if (wrapped is! String) {
      throw StateError('当前账号不在收件人列表，无法解密');
    }
    final contentKey = await _unwrapKey(wrapped: wrapped, context: storedContext);
    final plain = await _cipher.decrypt(
      SecretBox(
        cipherText,
        nonce: base64Decode(header['n'] as String),
        mac: Mac(base64Decode(header['m'] as String)),
      ),
      secretKey: SecretKey(contentKey),
    );
    return _OpenedEnvelope(plain: plain, sender: rawRecipients.keys.first.toString());
  }

  /// 文本消息：§E2§ + base64(header) + "." + base64(cipherText)。
  Future<String> encryptText({
    required String conversationID,
    required String plain,
  }) async {
    final context = await _contextForConversation(conversationID);
    final keyBytes = await _randomContentKey();
    final box = await _cipher.encrypt(utf8.encode(plain), secretKey: SecretKey(keyBytes));
    final header = await _buildHeader(
      conversationID: conversationID,
      context: context,
      contentKey: keyBytes,
      nonce: box.nonce,
      mac: box.mac.bytes,
    );
    return '$_envelopeMarker'
        '${base64Encode(utf8.encode(jsonEncode(header)))}.'
        '${base64Encode(box.cipherText)}';
  }

  Future<List<int>> decryptText({
    required String conversationID,
    required String envelope,
  }) async {
    if (!envelope.startsWith(_envelopeMarker)) {
      throw const FormatException('不是 E2EE v2 文本信封');
    }
    final body = envelope.substring(_envelopeMarker.length);
    final parts = body.split('.');
    if (parts.length != 2) throw const FormatException('文本信封格式错误');
    final header = jsonDecode(utf8.decode(base64Decode(parts[0]))) as Map<String, dynamic>;
    return (await _open(
      header: header,
      cipherText: base64Decode(parts[1]),
    )).plain;
  }

  /// 文件分片：§E2§ + 4字节 header 长度 + header + cipherText。
  Future<Uint8List> encryptFileBytes({
    required String conversationID,
    required String context,
    required Uint8List data,
  }) async {
    final keyBytes = await _randomContentKey();
    final box = await _cipher.encrypt(data, secretKey: SecretKey(keyBytes));
    final header = await _buildHeader(
      conversationID: conversationID,
      context: context,
      contentKey: keyBytes,
      nonce: box.nonce,
      mac: box.mac.bytes,
    );
    final headerBytes = utf8.encode(jsonEncode(header));
    final length = ByteData(4)..setUint32(0, headerBytes.length, Endian.big);
    return Uint8List(_envelopeMarkerBytes.length + 4 + headerBytes.length + box.cipherText.length)
      ..setRange(0, _envelopeMarkerBytes.length, _envelopeMarkerBytes)
      ..setRange(_envelopeMarkerBytes.length, _envelopeMarkerBytes.length + 4, length.buffer.asUint8List())
      ..setRange(_envelopeMarkerBytes.length + 4, _envelopeMarkerBytes.length + 4 + headerBytes.length, headerBytes)
      ..setRange(
        _envelopeMarkerBytes.length + 4 + headerBytes.length,
        _envelopeMarkerBytes.length + 4 + headerBytes.length + box.cipherText.length,
        box.cipherText,
      );
  }

  Future<Uint8List> decryptFileBytes({
    required String conversationID,
    required String context,
    required Uint8List data,
  }) async {
    if (!_startsWith(data, _envelopeMarkerBytes)) {
      throw const FormatException('不是 E2EE v2 文件信封');
    }
    final offset = _envelopeMarkerBytes.length;
    if (data.length < offset + 4) throw const FormatException('文件信封不完整');
    final headerLength = ByteData.sublistView(data, offset, offset + 4).getUint32(0, Endian.big);
    final headerStart = offset + 4;
    final cipherStart = headerStart + headerLength;
    if (data.length < cipherStart) throw const FormatException('文件信封不完整');
    final header = jsonDecode(utf8.decode(data.sublist(headerStart, cipherStart))) as Map<String, dynamic>;
    final plain = await _open(
      header: header,
      cipherText: data.sublist(cipherStart),
    );
    return Uint8List.fromList(plain.plain);
  }

  static bool _startsWith(List<int> bytes, List<int> prefix) {
    if (bytes.length < prefix.length) return false;
    for (var i = 0; i < prefix.length; i++) {
      if (bytes[i] != prefix[i]) return false;
    }
    return true;
  }
}

class _OpenedEnvelope {
  final List<int> plain;
  final String sender;

  const _OpenedEnvelope({required this.plain, required this.sender});
}
