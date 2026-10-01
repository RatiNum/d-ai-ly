"""iPhone 미러링으로 Trace(AI 캘린더 앱)에 compare_50 문장을 넣고 캡처를 남긴다 (채점은 캡처를 보고 손으로).

usage: python3 finetune/compare_mirror_trace.py --ids 1,2,45 -o out.json [--shots DIR]
문장마다: Esc×2(열린 시트 닫기) → + 탭 → Delete×60(입력창 비우기) → 맥 한글 IME 로 타이핑 →
3초 뒤 캡처(미리보기 카드) → Return(바로 생성) → 3초 뒤 캡처(달력 결과).
맥 입력 소스는 한글(2벌식)이어야 하고, 미러링 창은 696,175 / 318×701 위치여야 한다.
"""
import argparse, json, os, subprocess, sys, time
from datetime import date
S = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, S)
from hangul_keys import keys as hkeys
import Quartz

ROOT = '/Users/ratinum/d-ai-ly'
CASES = f'{ROOT}/docs/experiments/compare_50.json'
PLUS = (967, 771)          # 우측 하단 + (pt)
FIELD = (930, 808)         # 입력 시트의 입력창(pt)
KEY = {'a':0,'s':1,'d':2,'f':3,'h':4,'g':5,'z':6,'x':7,'c':8,'v':9,'b':11,'q':12,'w':13,'e':14,'r':15,'y':16,'t':17,
       '1':18,'2':19,'3':20,'4':21,'6':22,'5':23,'=':24,'9':25,'7':26,'-':27,'8':28,'0':29,']':30,'o':31,'u':32,'[':33,'i':34,'p':35,
       'l':37,'j':38,"'":39,'k':40,';':41,'\\':42,',':43,'/':44,'n':45,'m':46,'.':47,' ':49,'\n':36,'\t':48,'?':44}

def press(code, flags=0, pause=0.07):
    for down in (True, False):
        ev = Quartz.CGEventCreateKeyboardEvent(None, code, down)
        Quartz.CGEventSetFlags(ev, flags)
        Quartz.CGEventPost(Quartz.kCGHIDEventTap, ev); time.sleep(0.02)
    time.sleep(pause)

def type_keys(s):
    for ch in s:
        if ch == '|':
            press(124)
        elif ch == '?':
            press(KEY['/'], Quartz.kCGEventFlagMaskShift)
        elif ch.isupper():
            press(KEY[ch.lower()], Quartz.kCGEventFlagMaskShift)
        else:
            press(KEY[ch])

def click(x, y):
    pt = Quartz.CGPointMake(x, y)
    for kind, btn in ((Quartz.kCGEventMouseMoved, 0), (Quartz.kCGEventLeftMouseDown, Quartz.kCGMouseButtonLeft), (Quartz.kCGEventLeftMouseUp, Quartz.kCGMouseButtonLeft)):
        Quartz.CGEventPost(Quartz.kCGHIDEventTap, Quartz.CGEventCreateMouseEvent(None, kind, pt, btn)); time.sleep(0.1)

def ensure_korean():
    """맥 입력 소스가 ABC 면 Ctrl+Space 로 한글로 바꾼다(2벌식 조합이 맥 IME 에서 일어난다)."""
    r = subprocess.run(['defaults', 'read', os.path.expanduser('~/Library/Preferences/com.apple.HIToolbox'), 'AppleSelectedInputSources'], capture_output=True, text=True).stdout
    if 'KeyboardLayout Name" = ABC' in r or 'KeyboardLayout Name = ABC' in r:
        press(49, Quartz.kCGEventFlagMaskControl); time.sleep(0.6)

CAL_TAB = (752, 828)       # 하단 탭바 '일정'(pt)

def sheet_open():
    """입력 시트가 열려 있으면 화면 하단(탭바 자리)이 시트 색(49,49,53)이다."""
    from PIL import Image
    tmp = '/tmp/compare_shots/_state.png'; subprocess.run(['screencapture', '-x', tmp])
    im = Image.open(tmp).convert('RGB'); sx = im.size[0] / 2000
    r, g, b = im.getpixel((int(1000 * sx), int(995 * sx)))
    return abs(r - 49) <= 6 and abs(g - 49) <= 6 and abs(b - 53) <= 6

def open_sheet():
    """시트가 열려 있으면 그대로 두고, 닫혀 있으면 '일정' 탭으로 간 뒤 + 를 누른다. 두 번까지 확인."""
    for _ in range(3):
        if sheet_open():
            return True
        click(*CAL_TAB); time.sleep(1.0)
        click(*PLUS); time.sleep(1.6)
    return sheet_open()

def shot(path):
    subprocess.run(['screencapture', '-x', path])

def main():
    ap = argparse.ArgumentParser(); ap.add_argument('--ids'); ap.add_argument('-o', required=True); ap.add_argument('--shots', default='/tmp/compare_shots')
    a = ap.parse_args()
    cases = [c for c in json.load(open(CASES, encoding='utf-8'))['cases'] if c['type'] != 'G']
    if a.ids:
        keep = set()
        for part in a.ids.split(','):
            lo, _, hi = part.partition('-'); keep.update(range(int(lo), int(hi or lo) + 1))
        cases = [c for c in cases if c['id'] in keep]
    os.makedirs(a.shots, exist_ok=True)
    subprocess.run(['osascript', '-e', 'tell application "iPhone Mirroring" to activate']); time.sleep(1.2)
    results = []
    for c in cases:
        cid, text = c['id'], c['text']
        t0 = time.time()
        open_sheet()
        click(*FIELD); time.sleep(0.6)                  # 입력창 탭(초점)
        for _ in range(70): press(51, pause=0.005)      # 뒤로 지우기
        for _ in range(70): press(117, pause=0.005)     # 앞으로 지우기(커서가 앞에 있을 때)
        time.sleep(0.4)
        ensure_korean()
        type_keys(hkeys(text) + ' ')
        time.sleep(3.0)
        pre = os.path.join(a.shots, f'trace_{cid:03d}_pre.png'); shot(pre)
        press(36); time.sleep(3.0)                      # Return = 바로 생성
        post = os.path.join(a.shots, f'trace_{cid:03d}_post.png'); shot(post)
        rec = {'id': cid, 'mode': 'trace', 'text': text, 'calls': [], 'q': False, 'unhandled': False,
               'route': 'mirror', 'ms': int((time.time() - t0) * 1000), 'error': None, 'review': True, 'shot': pre, 'shot_post': post}
        results.append(rec)
        print(f'{cid:>3} {c["type"]} {rec["ms"]}ms {text}', flush=True)
    json.dump({'today': date.today().isoformat(), 'mode': 'trace', 'results': results}, open(a.o, 'w', encoding='utf-8'), ensure_ascii=False, indent=1)
    print(f'wrote {a.o} ({len(results)}문장, 캡처 검토 필요)')

if __name__ == '__main__':
    main()
