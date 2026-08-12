import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';

/// SQLite 로컬 DB (8개 테이블). 개인 데이터는 이 기기 내부에만 저장된다.
/// 스키마는 SOT('클로드 기록 정리') ERD 8테이블 기준.
class DatabaseHelper {
  DatabaseHelper._();

  static Database? _database;

  static Future<Database> get database async {
    _database ??= await _initDatabase();
    return _database!;
  }

  static Future<Database> _initDatabase() async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, 'daily.db');
    return openDatabase(
      path,
      version: 8,
      onCreate: _createTables,
      onUpgrade: _onUpgrade,
    );
  }

  /// 정기 항목 발생 기록: 어떤 템플릿의 어떤 날짜 인스턴스를 이미 만들었는지.
  /// 사용자가 인스턴스를 지워도 다음 실행에서 되살리지 않기 위한 원장(ledger).
  static Future<void> _createRecurrenceLog(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS recurrence_log (
        kind        TEXT NOT NULL,
        template_id INTEGER NOT NULL,
        occ_date    TEXT NOT NULL,
        PRIMARY KEY (kind, template_id, occ_date)
      )
    ''');
  }

  /// 통합 검색용 FTS5 인덱스(한국어 부분검색 위해 trigram). 미지원 환경이면 조용히 건너뜀
  /// → SearchRepository 가 LIKE 폴백.
  static Future<void> _createSearchFts(Database db) async {
    try {
      await db.execute(
        "CREATE VIRTUAL TABLE IF NOT EXISTS search_fts "
        "USING fts5(label, sub, kind UNINDEXED, ref_id UNINDEXED, tokenize='trigram')",
      );
    } catch (_) {
      try {
        await db.execute(
          "CREATE VIRTUAL TABLE IF NOT EXISTS search_fts "
          "USING fts5(label, sub, kind UNINDEXED, ref_id UNINDEXED)",
        );
      } catch (_) {
        // FTS5 자체 미지원 → 폴백
      }
    }
  }

  /// 월 예산: category NULL 행이 '전체 월 예산', 나머지는 카테고리별 예산.
  /// 월별 이력 없이 현재 설정 1세트만 유지(뱅크샐러드식 단순 모델).
  static Future<void> _createBudgets(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS budgets (
        id       INTEGER PRIMARY KEY AUTOINCREMENT,
        category TEXT,
        amount   REAL NOT NULL
      )
    ''');
  }

  static Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      // 정기 일정: calendar 에 반복 규칙 컬럼 추가
      await db.execute(
        "ALTER TABLE calendar ADD COLUMN repeat TEXT DEFAULT 'none'",
      );
    }
    if (oldVersion < 3) {
      // 저축 목표 우선순위(waterfall 배분 순서). 낮을수록 먼저 채움.
      await db.execute('ALTER TABLE goals ADD COLUMN priority INTEGER');
    }
    if (oldVersion < 4) {
      // 계층형 하위 목표 + 분배 방식
      await db.execute('ALTER TABLE goals ADD COLUMN parent_id INTEGER');
      await db.execute('ALTER TABLE goals ADD COLUMN alloc_strategy TEXT');
      await db.execute('ALTER TABLE goals ADD COLUMN alloc_ratio REAL');
    }
    if (oldVersion < 5) {
      // 정기 지출(월세·구독 등)
      await db.execute('ALTER TABLE expenses ADD COLUMN is_recurring INTEGER DEFAULT 0');
      await db.execute('ALTER TABLE expenses ADD COLUMN recur_day INTEGER');
    }
    if (oldVersion < 6) {
      await _createSearchFts(db);
    }
    if (oldVersion < 7) {
      await _createRecurrenceLog(db);
    }
    if (oldVersion < 8) {
      await _createBudgets(db);
    }
  }

  static Future<void> _createTables(Database db, int version) async {
    await db.execute('''
      CREATE TABLE goals (
        id            INTEGER PRIMARY KEY AUTOINCREMENT,
        title         TEXT NOT NULL,
        type          TEXT NOT NULL,
        status        TEXT NOT NULL DEFAULT 'not_started',
        deadline      TEXT,
        progress      REAL DEFAULT 0,
        target_value  REAL,
        current_value REAL DEFAULT 0,
        template_key   TEXT,
        blocked_dates  TEXT,
        priority       INTEGER,
        parent_id      INTEGER,
        alloc_strategy TEXT,
        alloc_ratio    REAL,
        created_at     TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE tasks (
        id             INTEGER PRIMARY KEY AUTOINCREMENT,
        goal_id        INTEGER NOT NULL,
        title          TEXT NOT NULL,
        scheduled_date TEXT,
        is_done        INTEGER DEFAULT 0,
        week_number    INTEGER,
        source         TEXT,
        is_rescheduled INTEGER DEFAULT 0,
        completed_at   TEXT,
        FOREIGN KEY (goal_id) REFERENCES goals(id)
      )
    ''');

    await db.execute('''
      CREATE TABLE calendar (
        id         INTEGER PRIMARY KEY AUTOINCREMENT,
        title      TEXT NOT NULL,
        date       TEXT NOT NULL,
        time       TEXT,
        alarm_yn   INTEGER DEFAULT 0,
        memo       TEXT,
        repeat     TEXT DEFAULT 'none',
        created_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE expenses (
        id           INTEGER PRIMARY KEY AUTOINCREMENT,
        amount       REAL NOT NULL,
        category     TEXT,
        merchant     TEXT,
        date         TEXT NOT NULL,
        memo         TEXT,
        source       TEXT DEFAULT 'manual',
        is_recurring INTEGER DEFAULT 0,
        recur_day    INTEGER,
        created_at   TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE incomes (
        id           INTEGER PRIMARY KEY AUTOINCREMENT,
        amount       REAL NOT NULL,
        category     TEXT,
        date         TEXT NOT NULL,
        is_recurring INTEGER DEFAULT 0,
        recur_day    INTEGER,
        memo         TEXT,
        created_at   TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE nudge_log (
        id      INTEGER PRIMARY KEY AUTOINCREMENT,
        goal_id INTEGER NOT NULL,
        message TEXT NOT NULL,
        sent_at TEXT NOT NULL,
        is_read INTEGER DEFAULT 0,
        FOREIGN KEY (goal_id) REFERENCES goals(id)
      )
    ''');

    await db.execute('''
      CREATE TABLE mood_log (
        id          INTEGER PRIMARY KEY AUTOINCREMENT,
        mood_level  INTEGER NOT NULL,
        recorded_at TEXT NOT NULL,
        note        TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE user_rewards (
        id          INTEGER PRIMARY KEY AUTOINCREMENT,
        reward_type TEXT NOT NULL,
        reward_key  TEXT NOT NULL,
        is_unlocked INTEGER DEFAULT 0,
        is_active   INTEGER DEFAULT 0,
        unlocked_at TEXT
      )
    ''');

    await db.execute('CREATE INDEX idx_tasks_goal_id ON tasks(goal_id, is_done)');
    await db.execute('CREATE INDEX idx_tasks_scheduled_date ON tasks(scheduled_date)');
    await db.execute('CREATE INDEX idx_expenses_date ON expenses(date)');
    await db.execute('CREATE INDEX idx_nudge_log_goal_id ON nudge_log(goal_id, sent_at)');

    await _createSearchFts(db);
    await _createRecurrenceLog(db);
    await _createBudgets(db);
  }
}
