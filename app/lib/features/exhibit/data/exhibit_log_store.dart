import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 전시 기록 저장소 — 이벤트 한 건을 JSON 한 줄로 파일 끝에 붙인다(JSONL).
///
/// 사용성 측정처럼 SharedPreferences 에 한 덩이로 두지 않는 이유: 이틀 전시면 수백~
/// 수천 건이고, 한 건마다 전체를 다시 쓰면 느려지고 중간에 꺼졌을 때 통째로 잃는다.
/// 붙이기만 하면 앱이 죽어도 그 앞까지는 남는다. 사용자 기록(DB)·백업과 섞지 않는다.
/// 기기 밖으로는 나가지 않는다(설정에서 진행자가 내보낼 때만).
class ExhibitLogStore {
  ExhibitLogStore({Future<Directory> Function()? directory})
    : _directory = directory ?? getApplicationSupportDirectory;

  static const enabledKey = 'exhibit_log_enabled';
  static const fileName = 'exhibit_log.jsonl';

  final Future<Directory> Function() _directory;

  /// 붙이기를 한 줄씩 차례로 — 두 이벤트가 동시에 와도 줄이 섞이지 않는다.
  Future<void> _tail = Future.value();

  Future<bool> enabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(enabledKey) ?? false;
  }

  Future<void> setEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(enabledKey, value);
  }

  Future<File> file() async {
    final dir = await _directory();
    final folder = Directory(p.join(dir.path, 'exhibit'));
    if (!await folder.exists()) await folder.create(recursive: true);
    return File(p.join(folder.path, fileName));
  }

  Future<void> append(Map<String, Object?> event) {
    final next = _tail.then((_) async {
      try {
        final f = await file();
        await f.writeAsString(
          '${jsonEncode(event)}\n',
          mode: FileMode.append,
          flush: true,
        );
      } catch (e) {
        debugPrint('exhibit log append failed(무시): $e');
      }
    });
    _tail = next;
    return next;
  }

  /// 기록 전체. 깨진 줄(쓰다 꺼진 마지막 줄 등)은 건너뛴다.
  Future<List<Map<String, Object?>>> readAll() async {
    await _tail;
    final f = await file();
    if (!await f.exists()) return const [];
    final out = <Map<String, Object?>>[];
    for (final line in await f.readAsLines()) {
      if (line.trim().isEmpty) continue;
      try {
        final j = jsonDecode(line);
        if (j is Map) out.add(Map<String, Object?>.from(j));
      } on FormatException {
        continue;
      }
    }
    return out;
  }

  Future<void> clear() async {
    await _tail;
    final f = await file();
    if (await f.exists()) await f.delete();
  }
}
