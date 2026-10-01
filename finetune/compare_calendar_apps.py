# -*- coding: utf-8 -*-
"""compare_calendar_apps.py — 상대 앱(Siri · Google 캘린더 Gemini · Dola) 열을 맥에서 돌려
compare_score.py 가 읽는 결과 JSON 으로 남긴다.

채점 근거는 앱의 응답 화면이 아니라 실제로 생긴 일정이다. 맥 캘린더 앱에 iCloud 와 Google
계정을 붙여 두면 Siri 가 만든 일정과 Gemini·Dola 가 Google 캘린더에 만든 일정을 같은
AppleScript 로 읽을 수 있다. 문장마다 (1) 일정 UID 스냅숏 → (2) 문장 입력 → (3) 새 일정이
동기화될 때까지 기다림 → (4) 스냅숏 차이를 호출로 변환 한다.

    # Siri 1차(원문) · 2차(명령형). 입력까지 자동(손쉬운 사용 권한 필요)
    python3 finetune/compare_calendar_apps.py --app siri --pass raw -o /tmp/cmp_siri_raw.json
    python3 finetune/compare_calendar_apps.py --app siri --pass cmd -o /tmp/cmp_siri_cmd.json
    # Google 캘린더(Gemini 앱). 크롬에 로그인돼 있고 Gemini 에 Google Workspace 연결이 켜져 있어야 한다
    python3 finetune/compare_calendar_apps.py --app gemini -o /tmp/cmp_gemini.json
    # Dola 또는 무엇이든 손으로: 문장을 클립보드에 넣어 주고 Enter 를 기다린다
    python3 finetune/compare_calendar_apps.py --app manual --mode-name dola -o /tmp/cmp_dola.json

    python3 finetune/compare_score.py /tmp/cmp_siri_raw.json --md

자동 모드는 되묻기(Q)와 미처리를 화면으로만 알 수 있어서, 문장마다 응답 화면을
`--shots` 폴더에 캡처해 둔다. 새 일정이 없던 문장은 결과에 `review: true` 가 붙는다.
캡처를 보고 `q` 또는 `unhandled` 를 true 로 고친 뒤 채점한다. 수동 모드는 Enter 대신
q(되묻기)·u(미처리)를 입력하면 바로 기록한다.

`--cleanup` 을 주면 이 실행이 만든 일정을 끝에서 지운다(채점 결과에는 영향 없음).
"""
import argparse
import json
import os
import re
import subprocess
import sys
import time
from datetime import date

ROOT = os.path.join(os.path.dirname(__file__), "..")
CASES = os.path.join(ROOT, "docs", "experiments", "compare_50.json")
OTHER = os.path.join(ROOT, "docs", "experiments", "compare_50_other_apps.md")

ALARM_IDS = {25}  # 알람만 기대하는 문장. 31·34·35 는 일정+알람이라 일정으로도 채점된다.


# ── 문장 ─────────────────────────────────────────────────────────────────
def load_sentences(pass_name):
    """→ [(id, type, text)]. raw 는 compare_50.json 원문, cmd 는 상대 앱 표의 명령형."""
    with open(CASES, encoding="utf-8") as f:
        cases = [c for c in json.load(f)["cases"] if c["type"] != "G"]
    if pass_name == "raw":
        return [(c["id"], c["type"], c["text"]) for c in cases]
    cmd = parse_other_apps_table(open(OTHER, encoding="utf-8").read())
    return [(c["id"], c["type"], cmd[c["id"]]) for c in cases if cmd.get(c["id"]) not in (None, "2차 없음")]


def parse_other_apps_table(md):
    """compare_50_other_apps.md 의 문장 표 → {id: 명령형}."""
    out = {}
    for line in md.splitlines():
        m = re.match(r"^\|\s*(\d+)\s*\|[^|]*\|[^|]*\|\s*(.+?)\s*\|\s*$", line)
        if m:
            out[int(m.group(1))] = m.group(2)
    return out


# ── 캘린더 읽기(AppleScript) ───────────────────────────────────────────────
READ_SCRIPT = r'''
on run argv
  set d1 to (current date) - ((item 1 of argv) as integer) * days
  set d2 to (current date) + ((item 2 of argv) as integer) * days
  set calNames to item 3 of argv
  set out to ""
  tell application "Calendar"
    repeat with c in calendars
      if calNames is "" or calNames contains ("|" & (name of c) & "|") then
        set evs to (every event of c whose start date ≥ d1 and start date ≤ d2)
        repeat with e in evs
          set s to (start date of e) as «class isot» as string
          set out to out & (uid of e) & tab & (summary of e) & tab & s & tab & (allday event of e) & tab & (name of c) & linefeed
        end repeat
      end if
    end repeat
  end tell
  return out
end run
'''


def osa(script, *args):
    r = subprocess.run(["osascript", "-e", script, *args], capture_output=True, text=True)
    if r.returncode != 0:
        raise RuntimeError(r.stderr.strip())
    return r.stdout


def snapshot(back_days, ahead_days, calendars):
    cal_arg = "" if not calendars else "|" + "|".join(calendars) + "|"
    rows = {}
    for line in osa(READ_SCRIPT, str(back_days), str(ahead_days), cal_arg).splitlines():
        parts = line.split("\t")
        if len(parts) >= 5:
            uid, title, start, allday, cal = parts[:5]
            rows[uid] = {"title": title, "start": start, "allday": allday == "true", "calendar": cal}
    return rows


def event_to_call(ev):
    """캘린더 일정 → 채점기 호출. 종일 일정은 시각 없음."""
    m = re.match(r"(\d{4}-\d{2}-\d{2})T(\d{2}):(\d{2})", ev["start"])
    args = {"title": ev["title"]}
    if m:
        args["date"] = m.group(1)
        if not ev["allday"]:
            args["time"] = f"{m.group(2)}:{m.group(3)}"
    return {"name": "add_calendar", "arguments": args}


def reload_calendars():
    """AppleScript 의 reload 만으로는 Google(CalDAV) 계정이 바로 갱신되지 않는다. 캘린더 앱의
    보기 > 캘린더 새로 고침 메뉴를 접근성으로 눌러 강제 동기화한다(앱이 최전면이 아니어도 됨)."""
    try:
        osa('tell application "Calendar" to reload calendars')
    except RuntimeError:
        pass
    try:
        osa('tell application "System Events" to tell process "Calendar" to click menu item "캘린더 새로 고침" of menu "보기" of menu bar 1')
    except RuntimeError:
        pass


def delete_events(uids):
    script = r'''
on run argv
  tell application "Calendar"
    repeat with c in calendars
      repeat with u in argv
        try
          delete (every event of c whose uid is (u as string))
        end try
      end repeat
    end repeat
  end tell
end run
'''
    if uids:
        osa(script, *uids)


# ── 입력 ─────────────────────────────────────────────────────────────────
def pbcopy(text):
    subprocess.run(["pbcopy"], input=text.encode("utf-8"), env={**os.environ, "LC_ALL": "en_US.UTF-8"}, check=True)


PASTE_RETURN = r'''
tell application "System Events"
  keystroke "v" using command down
  delay 0.4
  key code 36
end tell
'''


SIRI_FIELD = ('text field 1 of list 1 of group 1 of scroll area 1 of group 1 of group 1 '
              'of window "Notification Center" of application process "NotificationCenter"')


def send_siri(text):
    """'타이핑으로 Siri 사용'이 켜져 있어야 한다.

    Siri 입력창은 보통 창이 아니라 NotificationCenter 의 패널이고 `open -a Siri` 로는 최전면이
    되지 않는다. 그래서 Cmd+V 는 그때 최전면인 앱(터미널)으로 간다. 대신 손쉬운 사용 API 로
    그 텍스트 필드의 값을 직접 넣고 AXConfirm 으로 제출한다(키 입력 없음).
    """
    # quit 직후의 open 은 무시되기도 한다 — 입력창이 보일 때까지 몇 번 더 연다.
    for attempt in range(4):
        subprocess.run(["open", "-a", "Siri"], check=True)
        time.sleep(2 + attempt)
        try:
            osa(f'tell application "System Events" to get value of {SIRI_FIELD}')
            break
        except RuntimeError:
            continue
    else:
        raise RuntimeError("Siri 입력창이 뜨지 않는다 — '타이핑으로 Siri 사용' 설정 확인")
    esc = text.replace("\\", "\\\\").replace('"', '\\"')
    osa(f'tell application "System Events" to set value of {SIRI_FIELD} to "{esc}"')
    osa(f'tell application "System Events" to perform action "AXConfirm" of {SIRI_FIELD}')


def close_siri():
    """패널을 닫는다. Esc 키는 최전면 앱(터미널)으로 가므로 쓰지 않는다."""
    try:
        osa('tell application "Siri" to quit')
    except RuntimeError:
        pass
    time.sleep(2)


def send_gemini(text):
    """문장마다 새 채팅(앞 문장 맥락이 섞이지 않게). 평소 쓰는 크롬 프로필에 키 입력한다."""
    pbcopy(text)
    browser = os.environ.get("COMPARE_BROWSER", "Google Chrome")
    subprocess.run(["open", "-a", browser, "https://gemini.google.com/app"], check=True)
    time.sleep(6)
    # 새 채팅 페이지는 열리면 입력창에 커서가 있다. 키 입력(Cmd+V)은 Chrome 이 받지 않는 경우가
    # 있어 수정 > 붙여넣기 메뉴를 접근성으로 누른다(터미널 자동화 권한: System Events·Chrome).
    osa(f'tell application "System Events" to set frontmost of process "{browser}" to true')
    time.sleep(1.5)
    osa(f'tell application "System Events" to tell process "{browser}" to click menu item "붙여넣기" of menu "수정" of menu bar 1')
    time.sleep(0.8)
    osa('tell application "System Events" to key code 36')


def send_manual(text, idx, total):
    pbcopy(text)
    print(f"\n[{idx}/{total}] 클립보드에 넣었다 — 앱에 붙여 넣고 응답을 확인한 뒤")
    print(f"    {text}")
    ans = input("    Enter=완료 · q=되묻기 · u=미처리 > ").strip().lower()
    return {"q": ans == "q", "unhandled": ans == "u"}


def screenshot(path):
    subprocess.run(["screencapture", "-x", path])


# ── 실행 ─────────────────────────────────────────────────────────────────
def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--app", choices=["siri", "gemini", "manual"], required=True)
    ap.add_argument("--pass", dest="pass_name", choices=["raw", "cmd"], default="raw",
                    help="raw=원문, cmd=Siri 명령형(compare_50_other_apps.md)")
    ap.add_argument("--mode-name", help="결과의 mode 이름(기본: siri_raw·siri_cmd·gemini·manual)")
    ap.add_argument("-o", "--out", required=True)
    ap.add_argument("--ids", help="일부 문장만: 1,2,30-36")
    ap.add_argument("--calendars", help="읽을 캘린더 이름(쉼표). 기본은 전부")
    ap.add_argument("--wait", type=float, default=None, help="새 일정 동기화를 기다리는 최대 초")
    ap.add_argument("--shots", default="/tmp/compare_shots")
    ap.add_argument("--cleanup", action="store_true", help="끝에서 이 실행이 만든 일정을 지운다")
    a = ap.parse_args()

    sentences = load_sentences(a.pass_name)
    if a.ids:
        keep = set()
        for part in a.ids.split(","):
            lo, _, hi = part.partition("-")
            keep.update(range(int(lo), int(hi or lo) + 1))
        sentences = [s for s in sentences if s[0] in keep]
    mode = a.mode_name or (f"siri_{a.pass_name}" if a.app == "siri" else a.app)
    wait = a.wait if a.wait is not None else (8 if a.app == "siri" else 60)
    cals = [c.strip() for c in a.calendars.split(",")] if a.calendars else []
    os.makedirs(a.shots, exist_ok=True)

    results, created = [], []
    before = snapshot(30, 120, cals)
    for idx, (cid, ctype, text) in enumerate(sentences, 1):
        rec = {"id": cid, "mode": mode, "text": text, "calls": [], "q": False, "unhandled": False,
               "route": a.app, "ms": None, "error": None}
        t0 = time.time()
        try:
            if a.app == "siri":
                send_siri(text)
            elif a.app == "gemini":
                send_gemini(text)
            else:
                rec.update(send_manual(text, idx, len(sentences)))
        except Exception as e:  # noqa: BLE001
            rec["error"] = f"send {type(e).__name__}: {e}"
        # 새 일정이 동기화될 때까지 폴링. Google 쪽은 맥 캘린더에 늦게 들어온다.
        new = {}
        deadline = time.time() + (0 if a.app == "manual" and rec["unhandled"] else wait)
        while True:
            time.sleep(2)
            reload_calendars()
            after = snapshot(30, 120, cals)
            new = {u: e for u, e in after.items() if u not in before}
            if new or time.time() >= deadline:
                break
        if new:  # 한 문장이 두 건을 만들 수 있다 — 조금 더 기다려 둘째 건을 받는다
            time.sleep(3 if a.app == "siri" else 8)
            reload_calendars()
            after = snapshot(30, 120, cals)
            new = {u: e for u, e in after.items() if u not in before}
        rec["ms"] = int((time.time() - t0) * 1000)
        rec["calls"] = [event_to_call(e) for e in new.values()]
        rec["events"] = list(new.values())
        if a.app != "manual":
            shot = os.path.join(a.shots, f"{mode}_{cid:03d}.png")
            screenshot(shot)
            rec["shot"] = shot
            if not new:
                rec["review"] = True  # 되묻기인지 미처리인지 캡처로 확인
        if cid in ALARM_IDS and not new and a.app != "manual":
            rec["note"] = "알람은 캘린더에 안 남는다 — 시계 앱을 보고 맞으면 calls 에 set_alarm 을 적는다"
        created.extend(new.keys())
        if a.cleanup and new:
            # 바로 지운다. 끝에서 한꺼번에 지우면 뒤 문장이 같은 시각의 앞 일정과 겹쳐
            # "이미 있습니다. 그래도 설정할까요?" 같은 되묻기가 생겨 측정이 오염된다.
            delete_events(list(new.keys()))
            reload_calendars()
            after = snapshot(30, 120, cals)
        before = after
        results.append(rec)
        print(f"{cid:>3} {ctype} {len(rec['calls'])}건 {rec['ms']}ms {'REVIEW' if rec.get('review') else ''} {text}")
        if a.app == "siri":
            close_siri()

    with open(a.out, "w", encoding="utf-8") as f:
        json.dump({"today": date.today().isoformat(), "mode": mode, "results": results}, f, ensure_ascii=False, indent=1)
    print(f"wrote {a.out} ({len(results)}문장, 새 일정 {len(created)}건, 검토 필요 "
          f"{sum(1 for r in results if r.get('review'))}건)")
    if a.cleanup:
        delete_events(created)  # 문장마다 지웠지만 남은 것이 있으면 마저 지운다
        print(f"지움: {len(created)}건(문장마다 즉시 삭제 포함)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
