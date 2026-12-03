import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum ConnectStatus{
  success,
  failed,
  connecting
}

/// 大文件分片大小预设（MB）。发送端可配置；接收端按每条消息头里的 chunkSize
/// 自适应，双方设置不同也能正确合并。
const List<int> chunkSizePresetsMB = [10, 30, 90];
const int defaultChunkSizeMB = 90;

class LocalSetting with ChangeNotifier {
  final Future<SharedPreferences> _prefs = SharedPreferences.getInstance();

  /// Record is show reading status in historical message list
  bool? _isShowReadingStatus;

  /// Record is show online status of other users
  bool? _isShowOnlineStatus;

  /// The connection status to Tencent Server
  ConnectStatus? _connectStatus;

  /// Interface Language
  String? _language;

  /// 大文件分片大小（MB），默认 10。
  int? _chunkSizeMB;

  ConnectStatus get connectStatus => _connectStatus ?? ConnectStatus.success;

  set connectStatus(ConnectStatus value) {
    _connectStatus = value;
    notifyListeners();
  }

  bool get isShowReadingStatus => _isShowReadingStatus ?? false;

  set isShowReadingStatus(bool value) {
    _isShowReadingStatus = value;
    notifyListeners();
    updateSettingsToLocal("isShowReadingStatus", value);
  }

  String? get language => _language;

  set language(String? value) {
    _language = value;
    notifyListeners();
    updateSettingsToLocalString("language", value ?? "en");
  }

  updateLanguageWithoutWriteLocal(String? value) {
    _language ??= value;
    notifyListeners();
  }

  bool get isShowOnlineStatus => _isShowOnlineStatus ?? true;

  set isShowOnlineStatus(bool value) {
    _isShowOnlineStatus = value;
    notifyListeners();
    updateSettingsToLocal("isShowOnlineStatus", value);
  }

  int get chunkSizeMB {
    final value = _chunkSizeMB ?? defaultChunkSizeMB;
    if (chunkSizePresetsMB.contains(value)) return value;
    // 非预设档位自动夹到最接近的合法值。
    return chunkSizePresetsMB.reduce((a, b) =>
        (a - value).abs() <= (b - value).abs() ? a : b);
  }

  set chunkSizeMB(int value) {
    final safe = chunkSizePresetsMB.contains(value) ? value : defaultChunkSizeMB;
    _chunkSizeMB = safe;
    notifyListeners();
    _prefs.then((prefs) => prefs.setInt("chunkSizeMB", safe));
  }

  loadSettingsFromLocal() async {
    SharedPreferences prefs = await _prefs;
    _isShowOnlineStatus = prefs.getBool("isShowOnlineStatus");
    _language = prefs.getString("language");
    _isShowReadingStatus = prefs.getBool("isShowReadingStatus");
    _chunkSizeMB = prefs.getInt("chunkSizeMB");
    notifyListeners();
  }

  updateSettingsToLocal(String setting, bool value) async{
    SharedPreferences prefs = await _prefs;
    prefs.setBool(setting, value);
  }

  updateSettingsToLocalString(String setting, String value) async{
    SharedPreferences prefs = await _prefs;
    prefs.setString(setting, value);
  }

  LocalSetting(){
    loadSettingsFromLocal();
  }
}