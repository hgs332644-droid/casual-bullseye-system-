import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../core/models.dart';

/// 設定と取得状態を JSON ファイルとして保存する。
///
/// - accounts.json : 推しアカウントの一覧と詳細設定
/// - settings.json : アプリ設定
/// - state.json    : タイムラインと既読管理
class Store {
  Store(this.dir);

  final Directory dir;

  static Future<Store> open() async {
    final base = await getApplicationSupportDirectory();
    final dir = Directory('${base.path}${Platform.pathSeparator}oshi_notifier');
    await dir.create(recursive: true);
    return Store(dir);
  }

  File _file(String name) => File('${dir.path}${Platform.pathSeparator}$name');

  Future<Object?> _read(String name) async {
    final f = _file(name);
    if (!await f.exists()) return null;
    try {
      return jsonDecode(await f.readAsString());
    } on FormatException {
      // 壊れたファイルは退避して空から始める
      await f.rename('${f.path}.broken');
      return null;
    }
  }

  final Map<String, Future<void>> _pending = {};

  /// 一時ファイルに書いてからリネームして、書き込み途中の破損を防ぐ。
  /// 同じファイルへの書き込みは順番に行う。
  Future<void> _write(String name, Object json) {
    final data = jsonEncode(json);
    final previous = _pending[name] ?? Future<void>.value();
    final next = previous.catchError((Object _) {}).then((_) async {
      final f = _file(name);
      final tmp = File('${f.path}.tmp');
      await tmp.writeAsString(data, flush: true);
      await tmp.rename(f.path);
    });
    _pending[name] = next;
    return next;
  }

  Future<List<Account>> loadAccounts() async {
    final j = await _read('accounts.json');
    if (j is! Map || j['accounts'] is! List) return [];
    return [
      for (final a in j['accounts'] as List)
        if (a is Map<String, dynamic>) Account.fromJson(a),
    ];
  }

  Future<void> saveAccounts(List<Account> accounts) => _write('accounts.json', {
    'version': 1,
    'accounts': accounts.map((a) => a.toJson()).toList(),
  });

  Future<AppSettings> loadSettings() async {
    final j = await _read('settings.json');
    return j is Map<String, dynamic> ? AppSettings.fromJson(j) : const AppSettings();
  }

  Future<void> saveSettings(AppSettings s) => _write('settings.json', s.toJson());

  Future<FeedState> loadState() async {
    final j = await _read('state.json');
    return j is Map<String, dynamic> ? FeedState.fromJson(j) : FeedState();
  }

  Future<void> saveState(FeedState s) => _write('state.json', s.toJson());
}
