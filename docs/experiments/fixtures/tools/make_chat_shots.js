// 대화 스크린샷 합성 — 카카오톡·인스타그램 DM 화면을 HTML 로 다시 그려 PNG 로 찍고,
// 화면에 보이는 글자의 줄 상자(Apple Vision 이 줄마다 정확히 읽었다고 볼 때의 입력)를 함께 저장한다.
//
// 크기·색은 사용자가 준 실제 캡처(2026-11-25, iPhone 1179x2556)에서 쟀다
// (docs/experiments/chat/README.md '실제 스크린샷 확인'). 앱 로고·아이콘은 쓰지 않고 단순한 도형으로 그린다.
// 등장인물·대화는 모두 지어낸 것이다. 글꼴은 앱에 번들된 Pretendard(시스템 글꼴 대신).
//
//   cd docs/experiments/fixtures/tools && node make_chat_shots.js
//   → docs/experiments/chat/screenshots/synthetic/<id>.png, synthetic.json
//
// Playwright(Chromium)가 필요하다.
const { chromium } = require('playwright');
const fs = require('fs');
const path = require('path');

const ROOT = path.resolve(__dirname, '../../../..');
const OUT = path.join(ROOT, 'docs/experiments/chat/screenshots/synthetic');
const FONT = (w) => 'file://' + path.join(ROOT, `app/assets/fonts/Pretendard-${w}.otf`);
const W = 393, H = 852, DPR = 3;

// ── 시나리오 ────────────────────────────────────────────────────────────────
// 기기의 오늘은 2026-11-25(수). records 는 저장돼야 할 기록(사람이 정한 정답).
const SCENES = [
  {
    id: 'k1_kakao_light_1on1',
    desc: '카카오톡 새 디자인 밝은 화면, 1:1. 지난주 대화의 "다음 주 금요일"(대화한 날 기준이면 11/27, 오늘 기준이면 12/4)',
    app: 'kakao', theme: 'light', clock: '10:24', title: '민지',
    items: [
      { sep: '2026년 11월 18일 수요일', chevron: true },
      { who: 'other', name: '민지', texts: ['다음 주 금요일에 시간 돼?'], time: '오후 9:12' },
      { who: 'me', texts: ['응 저녁이면 괜찮아', '어디서 볼까?'], time: '오후 9:13' },
      { who: 'other', name: '민지', texts: ['성수역 근처 파스타집 어때? 저번에 가보고 싶다던 곳'], time: '오후 9:15' },
      { who: 'me', texts: ['좋아 7시에 거기서 보자'], time: '오후 9:15' },
      { who: 'other', name: '민지', texts: ['ㅇㅋ 예약해둘게'], time: '오후 9:16' },
    ],
    records: [{ kind: 'event', date: '2026-11-27', time: '19:00', about: '성수역 파스타집' }],
  },
  {
    id: 'k2_kakao_dark_group',
    desc: '카카오톡 새 디자인 어두운 화면, 단톡방 4명. 토요일 → 일요일로 바뀐 약속',
    app: 'kakao', theme: 'dark', clock: '7:31', title: '동기 모임', count: '4',
    items: [
      { sep: '2026년 11월 23일 월요일', chevron: true },
      { who: 'other', name: '지훈', texts: ['이번 주 토요일 저녁 다들 돼?'], time: '오후 7:02' },
      { who: 'other', name: '수아', texts: ['나 토요일은 안 돼ㅠ', '일요일은?'], time: '오후 7:05' },
      { who: 'me', texts: ['나도 일요일이 더 좋아'], time: '오후 7:06' },
      { who: 'other', name: '지훈', texts: ['그럼 일요일 6시 반 홍대입구역 3번 출구'], time: '오후 7:08' },
      { who: 'other', name: '수아', texts: ['ㅇㅋ'], time: '오후 7:08' },
      { who: 'other', name: '도윤', texts: ['난 조금 늦을 수도 있어 먼저 들어가 있어'], time: '오후 7:10' },
    ],
    records: [{ kind: 'event', date: '2026-11-29', time: '18:30', about: '홍대입구역 3번 출구' }],
  },
  {
    id: 'k3_kakao_light_two_days',
    desc: '카카오톡 새 디자인 밝은 화면, 1:1. 구분선 두 개(어제 말한 "내일"), 나눠 낸 밥값, 두 줄짜리 내 말풍선',
    app: 'kakao', theme: 'light', clock: '2:05', title: '서연',
    items: [
      { sep: '2026년 11월 20일 금요일', chevron: true },
      { who: 'me', texts: ['내일 점심 같이 먹을래?'], time: '오후 4:31' },
      { who: 'other', name: '서연', texts: ['좋아 12시 반에 학교 앞 김밥천국 어때'], time: '오후 4:40' },
      { who: 'me', texts: ['ㅇㅋ'], time: '오후 4:40' },
      { sep: '2026년 11월 21일 토요일', chevron: true },
      { who: 'other', name: '서연', texts: ['오늘 밥값 내가 계산했어 18,000원', '반띵해서 9,000원만 보내줘'], time: '오후 1:47' },
      { who: 'me', texts: ['방금 9,000원 보냈어 오늘 덕분에 잘 먹었다 다음엔 내가 살게'], time: '오후 1:52' },
    ],
    records: [
      { kind: 'event', date: '2026-11-21', time: '12:30', about: '김밥천국 점심' },
      { kind: 'expense', date: '2026-11-21', amount: 9000, about: '점심 나눠 낸 몫' },
    ],
  },
  {
    id: 'k4_kakao_dark_cancel',
    desc: '카카오톡 새 디자인 어두운 화면, 1:1. 잡았다가 취소한 약속(저장할 것 없음)',
    app: 'kakao', theme: 'dark', clock: '6:52', title: '하은',
    items: [
      { sep: '2026년 11월 24일 화요일', chevron: true },
      { who: 'other', name: '하은', texts: ['토요일 3시에 영화 볼래?'], time: '오후 2:10' },
      { who: 'me', texts: ['좋아 뭐 볼지 정하자'], time: '오후 2:12' },
      { who: 'other', name: '하은', texts: ['아 미안 토요일에 일이 생겼어', '다음에 보자ㅠ'], time: '오후 6:45' },
      { who: 'me', texts: ['괜찮아 다음에 보자'], time: '오후 6:47' },
    ],
    records: [],
  },
  {
    id: 'k5_kakao_classic',
    desc: '카카오톡 예전 디자인(하늘색 배경, 불투명 머리줄, 어두운 띠에 흰 글씨 날짜, > 없음), 1:1',
    app: 'kakao', theme: 'classic', clock: '11:05', title: '준호',
    items: [
      { sep: '2026년 11월 24일 화요일', chevron: false },
      { who: 'other', name: '준호', texts: ['모레 오후 3시에 스터디카페 ㄱ?'], time: '오후 11:02' },
      { who: 'me', texts: ['ㅇㅇ 정문 앞 거기 맞지?'], time: '오후 11:03' },
      { who: 'other', name: '준호', texts: ['ㅇㅇ 2층'], time: '오후 11:03' },
    ],
    records: [{ kind: 'event', date: '2026-11-26', time: '15:00', about: '스터디카페' }],
  },
  {
    id: 'i1_insta_light',
    desc: '인스타그램 DM 기본 밝은 화면, 1:1. 가운데 시각 줄("11월 23일 오후 8:14")이 날짜 구분',
    app: 'insta', theme: 'light', clock: '9:03', title: '도현', sub: '활동 중',
    items: [
      { ts: '11월 23일 오후 8:14' },
      { who: 'other', texts: ['이번 주 목요일에 전시 보러 갈래?', '홍익대 S동 강당에서 졸업 전시 한대'] },
      { who: 'me', texts: ['오 좋아 몇 시?'] },
      { who: 'other', texts: ['2시쯤?'] },
      { who: 'me', texts: ['ㅇㅋ 그때 정문에서 보자'], seen: '읽음' },
    ],
    records: [{ kind: 'event', date: '2026-11-26', time: '14:00', about: '졸업 전시' }],
  },
  {
    id: 'i2_insta_dark_reply',
    desc: '인스타그램 DM 기본 어두운 화면, 1:1. 답장 인용("회원님에게 답장을 보냈습니다"), 인당 금액',
    app: 'insta', theme: 'dark', clock: '1:40', title: '유나', sub: '최근 활동: 3시간 전',
    items: [
      { ts: '오늘 오후 1:05' },
      { who: 'me', texts: ['금요일 저녁에 방탈출 어때'] },
      { who: 'other', texts: ['좋아요 7시 30분으로 예약할게요'] },
      { who: 'other', reply: { label: '회원님에게 답장을 보냈습니다', quote: '금요일 저녁에 방탈출 어때' }, texts: ['예약 완료! 인당 22,000원이에요'] },
      { who: 'me', texts: ['바로 입금했어요'] },
    ],
    records: [
      { kind: 'event', date: '2026-11-27', time: '19:30', about: '방탈출' },
      { kind: 'expense', date: '2026-11-25', amount: 22000, about: '방탈출 내 몫' },
    ],
  },
];

// ── 화면 ────────────────────────────────────────────────────────────────────
const esc = (s) => s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');

const PALETTE = {
  kakao: {
    light: { bg: '#AFC0CF', other: '#FFFFFF', otherText: '#191919', me: '#F9E54D', meText: '#191919', name: '#2F3234', time: '#464D53', pill: 'rgba(0,0,0,0.04)', pillText: '#191919', glass: 'rgba(255,255,255,0.62)', glassText: '#191919', status: '#000' },
    dark: { bg: '#080808', other: '#282828', otherText: '#F2F2F2', me: '#F9E54D', meText: '#191919', name: '#CFCFCF', time: '#666666', pill: '#1C1C1C', pillText: '#E6E6E6', glass: 'rgba(44,44,46,0.82)', glassText: '#F2F2F2', status: '#FFF' },
    classic: { bg: '#BACEE0', other: '#FFFFFF', otherText: '#191919', me: '#FEE500', meText: '#191919', name: '#4A4F54', time: '#556270', pill: 'rgba(0,0,0,0.18)', pillText: '#FFFFFF', glass: '#BACEE0', glassText: '#191919', status: '#000' },
  },
  insta: {
    light: { bg: '#FFFFFF', other: '#EFEFEF', otherText: '#000000', meText: '#FFFFFF', text: '#000000', sub: '#737373', ts: '#737373', line: '#DBDBDB', status: '#000' },
    dark: { bg: '#000000', other: '#262626', otherText: '#FFFFFF', meText: '#FFFFFF', text: '#F5F5F5', sub: '#A8A8A8', ts: '#A8A8A8', line: '#363636', status: '#FFF' },
  },
};

const statusBar = (clock, color) => `
  <div class="status" style="color:${color}">
    <span class="clock">${clock}</span>
    <svg class="sicons" width="78" height="14" viewBox="0 0 78 14" fill="${color}">
      <rect x="0" y="9" width="3" height="4" rx="1"/><rect x="5" y="6" width="3" height="7" rx="1"/>
      <rect x="10" y="3" width="3" height="10" rx="1"/><rect x="15" y="0" width="3" height="13" rx="1" opacity="0.35"/>
      <path d="M31 11.5 l2.6-2.6 a3.7 3.7 0 0 0 -5.2 0z M26 6.5 a7.2 7.2 0 0 1 10 0 l-1.5 1.5 a5 5 0 0 0 -7 0z M23.6 4.1 a10.6 10.6 0 0 1 14.8 0 l-1.4 1.4 a8.6 8.6 0 0 0 -12 0z"/>
      <rect x="46" y="1" width="27" height="12" rx="3.5" fill="none" stroke="${color}" stroke-opacity="0.4"/>
      <rect x="48" y="3" width="23" height="8" rx="2"/><rect x="74.5" y="5" width="1.6" height="4" rx="0.8" opacity="0.4"/>
    </svg>
  </div>`;

const ICON = {
  back: (c) => `<svg width="13" height="22" viewBox="0 0 13 22"><path d="M11 2 L2 11 L11 20" stroke="${c}" stroke-width="2.4" fill="none" stroke-linecap="round" stroke-linejoin="round"/></svg>`,
  search: (c) => `<svg width="22" height="22" viewBox="0 0 22 22"><circle cx="9.5" cy="9.5" r="7" stroke="${c}" stroke-width="2" fill="none"/><path d="M15 15 L20 20" stroke="${c}" stroke-width="2.2" stroke-linecap="round"/></svg>`,
  phone: (c) => `<svg width="22" height="22" viewBox="0 0 22 22"><path d="M5 2.5 l3 0.5 1.3 4 -2 1.7 a11 11 0 0 0 6 6 l1.7 -2 4 1.3 0.5 3 a2 2 0 0 1 -2 2 A16.5 16.5 0 0 1 3 4.5 a2 2 0 0 1 2 -2z" stroke="${c}" stroke-width="1.8" fill="none" stroke-linejoin="round"/></svg>`,
  menu: (c) => `<svg width="22" height="22" viewBox="0 0 22 22"><path d="M3 5h16M3 11h16M3 17h16" stroke="${c}" stroke-width="2" stroke-linecap="round"/></svg>`,
  video: (c) => `<svg width="26" height="22" viewBox="0 0 26 22"><rect x="2" y="4" width="15" height="14" rx="3.5" stroke="${c}" stroke-width="2" fill="none"/><path d="M17 9 l6-3.5 v11 l-6-3.5z" stroke="${c}" stroke-width="2" fill="none" stroke-linejoin="round"/></svg>`,
  plus: (c) => `<svg width="20" height="20" viewBox="0 0 20 20"><path d="M10 3v14M3 10h14" stroke="${c}" stroke-width="2.2" stroke-linecap="round"/></svg>`,
  smile: (c) => `<svg width="22" height="22" viewBox="0 0 22 22"><circle cx="11" cy="11" r="8.5" stroke="${c}" stroke-width="1.8" fill="none"/><circle cx="8" cy="9" r="1.2" fill="${c}"/><circle cx="14" cy="9" r="1.2" fill="${c}"/><path d="M7.5 13 q3.5 3.5 7 0" stroke="${c}" stroke-width="1.8" fill="none" stroke-linecap="round"/></svg>`,
  hash: (c) => `<svg width="20" height="20" viewBox="0 0 20 20"><path d="M7 3 L5.5 17 M14 3 L12.5 17 M3 7.5 H17 M2.5 12.5 H16.5" stroke="${c}" stroke-width="2" stroke-linecap="round"/></svg>`,
  camera: (c) => `<svg width="20" height="20" viewBox="0 0 20 20"><path d="M3 6.5 h3 l1.5 -2 h5 l1.5 2 h3 v10 h-14z" stroke="${c}" stroke-width="1.8" fill="none" stroke-linejoin="round"/><circle cx="10" cy="11" r="3" stroke="${c}" stroke-width="1.8" fill="none"/></svg>`,
  mic: (c) => `<svg width="22" height="22" viewBox="0 0 22 22"><rect x="7.5" y="2.5" width="7" height="11" rx="3.5" stroke="${c}" stroke-width="1.8" fill="none"/><path d="M4.5 10.5 a6.5 6.5 0 0 0 13 0 M11 17 v3" stroke="${c}" stroke-width="1.8" fill="none" stroke-linecap="round"/></svg>`,
  image: (c) => `<svg width="22" height="22" viewBox="0 0 22 22"><rect x="2.5" y="3.5" width="17" height="15" rx="4" stroke="${c}" stroke-width="1.8" fill="none"/><circle cx="8" cy="9" r="1.6" fill="${c}"/><path d="M3 16 l5-4.5 4 3.5 3-2.5 4.5 4" stroke="${c}" stroke-width="1.8" fill="none" stroke-linejoin="round"/></svg>`,
};

// 사람 얼굴 대신 색 원(이니셜 없음 — 글자로 읽히지 않게).
const AVATAR_COLORS = { 민지: '#E8A598', 지훈: '#8FB3D9', 수아: '#C9A6E0', 도윤: '#9CCB9A', 서연: '#F2C185', 하은: '#E79AB5', 준호: '#7FC4C4', 도현: '#B7A28F', 유나: '#E3A0A0' };
const avatar = (name, size, radius) =>
  `<div class="avatar" style="width:${size}px;height:${size}px;border-radius:${radius}px;background:linear-gradient(135deg, ${AVATAR_COLORS[name] || '#AAA'}, #ffffff55)"></div>`;

function kakaoPage(s) {
  const p = PALETTE.kakao[s.theme];
  const classic = s.theme === 'classic';
  const icon = p.glassText;
  const header = classic
    ? `<div class="kheader classic" style="background:${p.bg}">
         <span class="kback">${ICON.back(icon)}</span>
         <span class="ktitle-left">${esc(s.title)}</span>
         <span class="kright-plain">${ICON.search(icon)}${ICON.menu(icon)}</span>
       </div>`
    : `<div class="kheader">
         <div class="glass left" style="background:${p.glass}">${ICON.back(icon)}<span class="unread" style="color:${icon}">999+</span></div>
         <div class="ktitle" style="color:${icon}">${esc(s.title)}${s.count ? `<span class="kcount">${s.count}</span>` : ''}</div>
         <div class="glass right" style="background:${p.glass}">${ICON.search(icon)}${ICON.phone(icon)}${ICON.menu(icon)}</div>
       </div>`;
  let body = '';
  for (const it of s.items) {
    if (it.sep) {
      body += `<div class="ksep"><span class="pill" style="background:${p.pill};color:${p.pillText}">${esc(it.sep)}${it.chevron ? ' &gt;' : ''}</span></div>`;
      continue;
    }
    const mine = it.who === 'me';
    const bubbles = it.texts
      .map((t, i) => {
        const last = i === it.texts.length - 1;
        const time = last && it.time ? `<span class="ktime" style="color:${p.time}">${esc(it.time)}</span>` : '';
        const bubble = `<div class="kb ${mine ? 'me' : 'other'} ${i === 0 ? 'first' : ''}" style="background:${mine ? p.me : p.other};color:${mine ? p.meText : p.otherText}">${esc(t)}</div>`;
        return `<div class="krow ${mine ? 'me' : 'other'}">${mine ? time + bubble : bubble + time}</div>`;
      })
      .join('');
    body += mine
      ? `<div class="kgroup me">${bubbles}</div>`
      : `<div class="kgroup other">${avatar(it.name, 38, 15)}<div class="kcol"><div class="kname" style="color:${p.name}">${esc(it.name)}</div>${bubbles}</div></div>`;
  }
  const inputBg = classic ? '#FFFFFF' : p.glass;
  const input = classic
    ? `<div class="kinput classic"><span class="kplus-plain">${ICON.plus('#888')}</span><span class="kplace">메시지 입력</span>${ICON.smile('#888')}${ICON.hash('#888')}</div>`
    : `<div class="kinput"><div class="kfield" style="background:${inputBg}"><span class="kplus" style="background:${s.theme === 'dark' ? '#3A3A3C' : '#FFFFFF'}">${ICON.plus(icon)}</span><span class="kplace" style="color:${s.theme === 'dark' ? '#8E8E93' : '#8A8F94'}">메시지 입력</span>${ICON.smile(s.theme === 'dark' ? '#C7C7CC' : '#555')}</div><div class="khash" style="background:${p.glass}">${ICON.hash(icon)}</div></div>`;
  return { css: kakaoCss(p, classic), html: statusBar(s.clock, p.status) + header + `<div class="kbody">${body}</div>` + input, bg: p.bg };
}

const kakaoCss = (p, classic) => `
  .kheader { position:absolute; top:62px; left:0; right:0; height:38px; }
  .kheader.classic { top:44px; height:48px; border-bottom: 1px solid rgba(0,0,0,0.06); }
  .glass { position:absolute; top:0; height:38px; border-radius:19px; display:flex; align-items:center; gap:14px; padding:0 14px; box-shadow:0 1px 6px rgba(0,0,0,0.12); }
  .glass.left { left:12px; gap:8px; padding:0 14px 0 12px; }
  .glass.right { right:12px; }
  .unread { font-size:17px; font-weight:500; }
  .ktitle { position:absolute; left:0; right:0; top:8px; text-align:center; font-size:17px; font-weight:700; }
  .kcount { margin-left:6px; font-weight:500; opacity:0.55; }
  .kback { position:absolute; left:14px; top:13px; }
  .ktitle-left { position:absolute; left:40px; top:12px; font-size:18px; font-weight:600; color:#191919; }
  .kright-plain { position:absolute; right:14px; top:12px; display:flex; gap:18px; }
  .kbody { position:absolute; top:${classic ? 104 : 114}px; left:0; right:0; padding:0 0 0 0; }
  .ksep { text-align:center; margin:18px 0 14px; }
  .pill { display:inline-block; font-size:14px; padding:5px 13px; border-radius:15px; letter-spacing:-0.2px; }
  .kgroup { display:flex; margin:0 0 10px; }
  .kgroup.me { flex-direction:column; align-items:flex-end; padding-right:13px; }
  .kgroup.other { padding-left:9px; }
  .avatar { flex:none; margin-right:5px; }
  .kcol { display:flex; flex-direction:column; align-items:flex-start; }
  .kname { font-size:13px; margin:1px 0 5px 1px; letter-spacing:-0.2px; }
  .krow { display:flex; align-items:flex-end; gap:5px; margin-bottom:5px; }
  .kb { font-size:16px; line-height:21px; padding:7px 10px; border-radius:15px; max-width:232px; word-break:keep-all; letter-spacing:-0.3px; }
  .kb.first { position:relative; }
  .kb.other.first { border-top-left-radius:4px; }
  .kb.me.first { border-top-right-radius:4px; }
  /* 묶음 첫 말풍선의 꼬리 */
  .kb.other.first::before { content:''; position:absolute; left:-5px; top:0; width:11px; height:9px; background:inherit; clip-path:polygon(0 0, 100% 0, 100% 100%); }
  .kb.me.first::before { content:''; position:absolute; right:-5px; top:0; width:11px; height:9px; background:inherit; clip-path:polygon(0 0, 100% 0, 0 100%); }
  .ktime { font-size:11px; white-space:nowrap; padding-bottom:1px; letter-spacing:-0.2px; }
  .kinput { position:absolute; left:16px; right:16px; top:780px; height:42px; display:flex; gap:8px; }
  .kfield { flex:1; border-radius:21px; display:flex; align-items:center; gap:10px; padding:0 12px 0 4px; box-shadow:0 1px 6px rgba(0,0,0,0.12); }
  .kplus { width:34px; height:34px; border-radius:17px; display:flex; align-items:center; justify-content:center; }
  .kplace { flex:1; font-size:16px; }
  .khash { width:42px; height:42px; border-radius:21px; display:flex; align-items:center; justify-content:center; box-shadow:0 1px 6px rgba(0,0,0,0.12); }
  .kinput.classic { left:0; right:0; top:800px; height:52px; background:#FFFFFF; align-items:center; padding:0 12px; gap:12px; }
  .kinput.classic .kplace { color:#9A9A9A; }
`;

function instaPage(s) {
  const p = PALETTE.insta[s.theme];
  const header = `<div class="iheader" style="border-bottom:0.5px solid ${p.line}">
      <span class="iback">${ICON.back(p.text)}</span>
      ${avatar(s.title, 32, 16)}
      <div class="ititle"><div class="iname" style="color:${p.text}">${esc(s.title)}</div><div class="isub" style="color:${p.sub}">${esc(s.sub)}</div></div>
      <span class="iright">${ICON.phone(p.text)}${ICON.video(p.text)}</span>
    </div>`;
  let body = '';
  for (const it of s.items) {
    if (it.ts) {
      body += `<div class="its" style="color:${p.ts}">${esc(it.ts)}</div>`;
      continue;
    }
    const mine = it.who === 'me';
    let quote = '';
    if (it.reply) {
      quote = `<div class="ilabel ${mine ? 'me' : 'other'}" style="color:${p.sub}">${esc(it.reply.label)}</div>
        <div class="iquote ${mine ? 'me' : 'other'}" style="border-color:${p.line};color:${p.sub}">${esc(it.reply.quote)}</div>`;
    }
    const n = it.texts.length;
    const bubbles = it.texts
      .map((t, i) => {
        const cls = [mine ? 'me' : 'other', i === 0 ? 'first' : '', i === n - 1 ? 'last' : ''].join(' ');
        const style = mine ? `color:${p.meText}` : `background:${p.other};color:${p.otherText}`;
        return `<div class="ib ${cls}" style="${style}">${esc(t)}</div>`;
      })
      .join('');
    const seen = it.seen ? `<div class="iseen" style="color:${p.sub}">${esc(it.seen)}</div>` : '';
    body += mine
      ? `<div class="igroup me">${quote}${bubbles}${seen}</div>`
      : `<div class="igroup other"><div class="iav">${avatar(s.title, 28, 14)}</div><div class="icol">${quote}${bubbles}</div></div>`;
  }
  const input = `<div class="iinput" style="background:${s.theme === 'dark' ? '#262626' : '#EFEFEF'}">
      <span class="icam">${ICON.camera('#FFF')}</span>
      <span class="iplace" style="color:${p.sub}">메시지 보내기...</span>
      <span class="iicons">${ICON.mic(p.text)}${ICON.image(p.text)}${ICON.smile(p.text)}${ICON.plus(p.text)}</span>
    </div>`;
  return { css: instaCss(p), html: statusBar(s.clock, p.status) + header + `<div class="ibody">${body}</div>` + input, bg: p.bg };
}

const instaCss = (p) => `
  .iheader { position:absolute; top:47px; left:0; right:0; height:52px; display:flex; align-items:center; gap:10px; padding:0 14px; }
  .iback { margin-right:4px; display:flex; }
  .ititle { flex:1; }
  .iname { font-size:16px; font-weight:700; line-height:20px; }
  .isub { font-size:12px; line-height:15px; }
  .iright { display:flex; gap:22px; }
  .ibody { position:absolute; top:112px; left:0; right:0; }
  .its { text-align:center; font-size:12px; margin:16px 0 12px; font-weight:500; }
  .igroup { display:flex; margin-bottom:10px; }
  .igroup.me { flex-direction:column; align-items:flex-end; padding-right:12px; }
  .igroup.other { padding-left:12px; align-items:flex-end; }
  .iav { width:28px; margin-right:8px; flex:none; }
  .icol { display:flex; flex-direction:column; align-items:flex-start; }
  .ib { font-size:16px; line-height:21px; padding:9px 14px; border-radius:22px; max-width:250px; margin-bottom:2px; word-break:keep-all; letter-spacing:-0.2px; }
  .ib.me { background:linear-gradient(180deg, #A033FF 0px, #5B51D8 380px, #3797F0 760px); background-attachment:fixed; }
  .ib.other:not(.last) { border-bottom-left-radius:5px; }
  .ib.other:not(.first) { border-top-left-radius:5px; }
  .ib.me:not(.last) { border-bottom-right-radius:5px; }
  .ib.me:not(.first) { border-top-right-radius:5px; }
  .ilabel { font-size:12px; margin:4px 4px 4px; }
  .iquote { font-size:14px; line-height:19px; padding:8px 13px; border-radius:18px; border:1.5px solid; margin-bottom:-6px; max-width:230px; opacity:0.9; word-break:keep-all; }
  .iseen { font-size:12px; margin:2px 4px 0; }
  .iinput { position:absolute; left:12px; right:12px; top:786px; height:46px; border-radius:23px; display:flex; align-items:center; padding:0 12px 0 5px; gap:10px; }
  .icam { width:36px; height:36px; border-radius:18px; background:#3797F0; display:flex; align-items:center; justify-content:center; }
  .iplace { flex:1; font-size:16px; }
  .iicons { display:flex; gap:12px; }
`;

function page(s) {
  const pg = s.app === 'kakao' ? kakaoPage(s) : instaPage(s);
  return `<!doctype html><html><head><meta charset="utf-8"><style>
    @font-face { font-family: P; src: url('${FONT('Regular')}'); font-weight: 400; }
    @font-face { font-family: P; src: url('${FONT('Medium')}'); font-weight: 500; }
    @font-face { font-family: P; src: url('${FONT('SemiBold')}'); font-weight: 600; }
    @font-face { font-family: P; src: url('${FONT('Bold')}'); font-weight: 700; }
    html, body { margin:0; width:${W}px; height:${H}px; overflow:hidden; background:${pg.bg}; font-family:P; -webkit-font-smoothing:antialiased; }
    .status { position:absolute; top:0; left:0; right:0; height:46px; }
    .clock { position:absolute; left:40px; top:20px; font-size:17px; font-weight:600; }
    .sicons { position:absolute; right:28px; top:24px; }
    ${pg.css}
  </style></head><body>${pg.html}</body></html>`;
}

// 화면의 글자 → 줄 상자(픽셀). 글자마다 위치를 재어 같은 줄끼리 묶는다.
const EXTRACT = () => {
  const out = [];
  const walker = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT);
  for (let n = walker.nextNode(); n; n = walker.nextNode()) {
    const text = n.nodeValue;
    if (!text.trim()) continue;
    let line = null;
    const r = document.createRange();
    for (let i = 0; i < text.length; i++) {
      r.setStart(n, i);
      r.setEnd(n, i + 1);
      const b = r.getBoundingClientRect();
      if (b.width === 0 && b.height === 0) continue;
      if (!line || Math.abs(b.top - line.top) > b.height / 2) {
        if (line) out.push(line);
        line = { text: '', top: b.top, left: b.left, right: b.right, bottom: b.bottom };
      }
      line.text += text[i];
      line.left = Math.min(line.left, b.left);
      line.right = Math.max(line.right, b.right);
      line.bottom = Math.max(line.bottom, b.bottom);
      line.top = Math.min(line.top, b.top);
    }
    if (line) out.push(line);
  }
  return out
    .map((l) => ({ ...l, text: l.text.trim() }))
    .filter((l) => l.text && l.bottom > 0 && l.top < window.innerHeight);
};

// 정답 메시지: 말풍선 하나 = 메시지 하나(답장 인용은 빼고).
function expected(s) {
  const out = [];
  let day = null;
  for (const it of s.items) {
    if (it.sep) {
      const m = it.sep.match(/(\d{4})년 (\d{1,2})월 (\d{1,2})일/);
      day = `${m[1]}-${m[2].padStart(2, '0')}-${m[3].padStart(2, '0')}`;
      continue;
    }
    if (it.ts) {
      if (it.ts.startsWith('오늘')) day = '2026-11-25';
      const m = it.ts.match(/(\d{1,2})월 (\d{1,2})일/);
      if (m) day = `2026-${m[1].padStart(2, '0')}-${m[2].padStart(2, '0')}`;
      continue;
    }
    it.texts.forEach((t, i) => {
      let time = null;
      if (i === it.texts.length - 1 && it.time) {
        const m = it.time.match(/(오전|오후) (\d{1,2}):(\d{2})/);
        let h = +m[2];
        if (m[1] === '오후' && h < 12) h += 12;
        if (m[1] === '오전' && h === 12) h = 0;
        time = `${String(h).padStart(2, '0')}:${m[3]}`;
      }
      out.push({ who: it.who, name: s.app === 'kakao' && it.who === 'other' ? it.name : null, day, time, text: t });
    });
  }
  return out;
}

(async () => {
  fs.mkdirSync(OUT, { recursive: true });
  const browser = await chromium.launch();
  const ctx = await browser.newContext({ viewport: { width: W, height: H }, deviceScaleFactor: DPR });
  const tab = await ctx.newPage();
  const result = [];
  for (const s of SCENES) {
    const file = path.join(OUT, `${s.id}.html`);
    fs.writeFileSync(file, page(s));
    await tab.goto('file://' + file);
    await tab.evaluate(() => document.fonts.ready);
    await tab.screenshot({ path: path.join(OUT, `${s.id}.png`) });
    const lines = (await tab.evaluate(EXTRACT)).map((l) => ({
      text: l.text,
      left: Math.round(l.left * DPR),
      top: Math.round(l.top * DPR),
      width: Math.round((l.right - l.left) * DPR),
      height: Math.round((l.bottom - l.top) * DPR),
    }));
    fs.unlinkSync(file);
    result.push({ id: s.id, desc: s.desc, app: s.app, theme: s.theme, width: W * DPR, height: H * DPR, messages: expected(s), records: s.records, lines });
    console.log(s.id, lines.length, 'lines');
  }
  fs.writeFileSync(
    path.join(OUT, 'synthetic.json'),
    JSON.stringify({
      about: '합성 대화 스크린샷(make_chat_shots.js). 기기의 오늘은 2026-11-25. messages 는 말풍선 하나를 메시지 하나로 본 정답(카카오톡은 이름이 묶음 첫 말풍선에, 보낸 시각이 묶음 마지막 말풍선에 붙는다), records 는 저장돼야 할 기록, lines 는 화면 글자의 줄 상자(픽셀).',
      now: '2026-11-25T10:00:00',
      scenes: result,
    }, null, 1),
  );
  await browser.close();
})();
