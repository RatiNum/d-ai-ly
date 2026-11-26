import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

/// SQLite 로컬 DB (8개 테이블). 개인 데이터는 이 기기 내부에만 저장된다.
/// 스키마는 SOT('클로드 기록 정리') ERD 8테이블 기준.
class DatabaseHelper {
  DatabaseHelper._();

  static Database? _database;

  /// 테스트에서 인메모리 DB 로 갈아끼우기 위한 경로 오버라이드.
  /// null 이면 기기의 기본 경로를 쓴다(운영 동작 불변).
  static String? _pathOverride;

  static Future<Database> get database async {
    _database ??= await _initDatabase();
    return _database!;
  }

  /// 테스트 격리: 열려 있는 DB 를 닫고 **인메모리**로 다시 연다.
  /// 파일 DB 를 쓰면 테스트끼리 상태가 새고, 마이그레이션 검증도 어려워진다.
  @visibleForTesting
  static Future<void> resetForTest({String? path}) async {
    await _database?.close();
    _database = null;
    _pathOverride = path ?? inMemoryDatabasePath;
  }

  static Future<Database> _initDatabase() async {
    final override = _pathOverride;
    if (override != null) {
      return openDatabase(
        override,
        version: 15,
        onCreate: _createTables,
        onUpgrade: _onUpgrade,
      );
    }
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, 'daily.db');
    return openDatabase(
      path,
      version: 15,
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

  /// 수입이 저축 목표에 나눠 넣은 돈 — 목표마다 한 행. 그 수입을 지우거나 되돌리면
  /// 이만큼 목표에서 빼고(SavingService.releaseIncome), 지우기를 되돌리면 다시 넣는다.
  /// 배분이 바꾼 목표 상태도 남겨, 그 배분이 완료시킨 목표만 진행 중으로 돌린다.
  static Future<void> _createSavingDeposits(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS saving_deposits (
        id            INTEGER PRIMARY KEY AUTOINCREMENT,
        income_id     INTEGER NOT NULL,
        goal_id       INTEGER NOT NULL,
        amount        REAL NOT NULL,
        status_before TEXT NOT NULL,
        status_after  TEXT NOT NULL,
        created_at    TEXT NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_saving_deposits_income '
      'ON saving_deposits(income_id)',
    );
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

  static Future<void> _onUpgrade(
    Database db,
    int oldVersion,
    int newVersion,
  ) async {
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
      await db.execute(
        'ALTER TABLE expenses ADD COLUMN is_recurring INTEGER DEFAULT 0',
      );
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
    if (oldVersion < 9) {
      await _createInteractionLog(db);
    }
    if (oldVersion < 10) {
      // 미분류 카테고리를 리터럴 '기타' 에서 NULL 로 — 로케일 중립 저장
      // (core/utils/category.dart 참조). budgets 는 건드리지 않는다: 그쪽은 NULL 이
      // '전체 월 예산' 이라는 다른 뜻이라, '기타' 이름의 카테고리 예산은 그대로 둔다.
      for (final t in ['expenses', 'incomes']) {
        await db.execute(
          "UPDATE $t SET category = NULL WHERE category IN ('기타','Other','other','etc','misc')",
        );
      }
    }
    if (oldVersion < 11) {
      // 끝 시각(시간표 사진의 칸 범위). 없으면 시작 시각만 있는 일정.
      await db.execute('ALTER TABLE calendar ADD COLUMN end_time TEXT');
    }
    if (oldVersion < 12) {
      // 수입별 저축 배분 기록 — 그 전 수입은 기록이 없어 지워도 배분이 남는다.
      await _createSavingDeposits(db);
    }
    if (oldVersion < 13) {
      // 기기 캘린더에 같이 쓴 일정의 그쪽 id — 고치고 지울 때 짝을 찾는다. 미러를 켜기
      // 전 일정은 NULL 그대로(거꾸로 채우지 않는다).
      await db.execute('ALTER TABLE calendar ADD COLUMN device_event_id TEXT');
    }
    if (oldVersion < 14) {
      await _createDateIndexes(db);
    }
    if (oldVersion < 15) {
      // 일정 분류(업무·약속 …, 11-26). NULL 이면 제목으로 짐작, 'none' 이면 분류 없음.
      await db.execute('ALTER TABLE calendar ADD COLUMN category TEXT');
    }
  }

  /// 수입·일정의 날짜 인덱스 — 달·주 단위로 읽는 화면(가계부 수입, 캘린더, 자주 쓰는 기록,
  /// 반복 감지)이 표 전체를 훑지 않게. 지출은 처음부터 있었다(idx_expenses_date).
  static Future<void> _createDateIndexes(Database db) async {
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_incomes_date ON incomes(date)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_calendar_date ON calendar(date)',
    );
  }

  /// 상호작용 로그 + 메타데이터 — 프리미엄 기능(회고·패턴 분석·변화 추적)의 재료.
  ///
  /// ■ 왜 '대화'가 아니라 '상호작용'인가
  /// 이 앱은 채팅이 아니다. 사용자가 한 문장을 넣으면 시스템이 함수 호출로 답한다.
  /// 그래서 user/assistant 턴 대신 **입력 문장 + 그 결과로 실행된 함수**를 남긴다.
  /// 나중에 대화형 UI 가 생기면 같은 테이블에 `role` 을 덧붙여 확장할 수 있다.
  ///
  /// ■ 원문과 메타데이터를 왜 두 테이블로 나누는가
  /// 메타데이터 추출(감정·주제·목표 언급)은 LLM 이 하는 비동기 작업이고 **실패할 수
  /// 있다**. 한 테이블에 두면 추출 실패가 원문 저장을 되돌리거나, 반쯤 채워진 행이
  /// 남는다. 분리하면 원문은 언제나 남고 메타데이터는 나중에 채워 넣으면 된다.
  ///
  /// ■ 저장 위치
  /// **기기 로컬이 기본이다.** 서버 동기화는 사용자가 명시적으로 동의했을 때만
  /// 일어난다(`sync_state` 컬럼이 그 상태를 들고 있다). 개인 데이터를 기본으로
  /// 서버에 보내지 않는 것이 이 앱의 전제다.
  static Future<void> _createInteractionLog(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS interaction_log (
        id            INTEGER PRIMARY KEY AUTOINCREMENT,
        session_id    TEXT NOT NULL,
        occurred_at   TEXT NOT NULL,
        -- 사용자가 실제로 친 문장. 이 앱의 원문(raw)에 해당한다.
        input_text    TEXT NOT NULL,
        -- 어느 탭에서 입력했는가(home/goals/calendar/expenses).
        context_tab   TEXT,
        -- 온라인 /parse 인지 온디바이스 강등인지 — 품질 분석 시 구분이 필요하다.
        source        TEXT NOT NULL DEFAULT 'backend',
        -- 실행된 함수 호출 목록(JSON 배열). 결과가 없으면 '[]'.
        functions_json TEXT NOT NULL DEFAULT '[]',
        -- 동의 기반 서버 동기화 상태: local_only | pending | synced
        sync_state    TEXT NOT NULL DEFAULT 'local_only'
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_interaction_occurred '
      'ON interaction_log (occurred_at)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_interaction_session '
      'ON interaction_log (session_id)',
    );

    // 메타데이터는 별도 테이블 — 추출이 실패해도 위 원문은 그대로 남는다.
    await db.execute('''
      CREATE TABLE IF NOT EXISTS interaction_meta (
        interaction_id  INTEGER PRIMARY KEY,
        -- 'positive' | 'neutral' | 'negative' 등 라벨. 점수와 별개로 둔다.
        emotion         TEXT,
        -- -1.0 ~ 1.0
        sentiment_score REAL,
        -- JSON 배열(주제·언급된 목표) — SQLite 에 배열 타입이 없다.
        topics_json     TEXT,
        goals_json      TEXT,
        session_summary TEXT,
        extracted_at    TEXT NOT NULL,
        -- 어떤 모델이 뽑았는지. 모델을 바꾸면 재추출 대상을 고를 수 있어야 한다.
        extractor       TEXT,
        FOREIGN KEY (interaction_id) REFERENCES interaction_log(id) ON DELETE CASCADE
      )
    ''');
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
        end_time   TEXT,
        device_event_id TEXT,
        category   TEXT,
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

    await db.execute(
      'CREATE INDEX idx_tasks_goal_id ON tasks(goal_id, is_done)',
    );
    await db.execute(
      'CREATE INDEX idx_tasks_scheduled_date ON tasks(scheduled_date)',
    );
    await db.execute('CREATE INDEX idx_expenses_date ON expenses(date)');
    await _createDateIndexes(db);
    await db.execute(
      'CREATE INDEX idx_nudge_log_goal_id ON nudge_log(goal_id, sent_at)',
    );

    await _createSearchFts(db);
    await _createRecurrenceLog(db);
    await _createBudgets(db);
    await _createInteractionLog(db);
    await _createSavingDeposits(db);
  }
}
