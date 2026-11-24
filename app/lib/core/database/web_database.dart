import 'package:sqflite/sqflite.dart' show databaseFactory;
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';

/// 웹(사용자 테스트 빌드) — 브라우저 안의 SQLite(wasm)로 같은 스키마를 연다.
///
/// 기록은 그 브라우저의 IndexedDB 에만 남는다(서버로 가지 않는다). 공유 워커 대신
/// 메인 스레드 구현을 쓴다 — 테스트 한 번은 탭 하나에서 끝나고, 워커 파일 캐시가
/// 어긋나 DB 가 열리지 않는 경우를 줄인다. web/sqlite3.wasm 은
/// `dart run sqflite_common_ffi_web:setup` 이 만든다.
void useWebDatabase() {
  databaseFactory = databaseFactoryFfiWebNoWebWorker;
}
