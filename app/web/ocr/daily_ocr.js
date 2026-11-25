// D-AI-LY 웹 빌드의 사진 글자 인식 — Tesseract.js(WASM)로 브라우저 안에서 읽는다.
// 사진은 서버로 보내지 않는다(모바일의 ML Kit·macOS 의 Vision 과 같은 원칙).
//
// 앱(lib/core/services/web_ocr_web.dart)이 window.dailyOcr.recognize(bytes, mode) 를 부르면
// {text, words:[{text, conf, x, y, w, h, line}], width, height} 를 JSON 문자열로 돌려준다.
// 좌표는 원본 사진 픽셀 기준이다.
//
// mode — 저장소의 실제 사진(docs/experiments/fixtures)으로 고른 설정
//   text      영수증: 흑백(문턱 200) + 한 덩어리 글(psm 6)
//   schedule  시간표·포스터: 위와 같고, 요일 머리글 줄을 잘라 3배로 키워 요일만 다시 읽어 보탠다
//             (머리글의 가는 분홍 글자를 본 인식이 놓쳐 시간표로 알아보지 못하던 것)
//   chat      대화 스크린샷: 흑백(문턱 140 — 노란 말풍선·파란 바탕을 지우고 글자만) + psm 4
//             (실제 카카오톡 밝은·어두운 화면, 인스타그램 DM 캡처 3장에서 170·200 보다 말풍선을 많이 복원)
//   문턱 200 으로 거의 못 읽으면(믿을 만한 낱말 8개 미만) 170 으로 한 번 더 읽어 나은 쪽을 쓴다
//   — 옅은 세로 줄무늬 바탕의 학과 전시 포스터가 200 에서는 줄무늬가 글자를 덮었다.
// 엔진(약 9MB: 코어 4MB, 한국어 1.6MB, 영어 3MB)은 처음 사진을 읽을 때 한 번 받는다.
(function () {
  const BASE = new URL('ocr/', document.baseURI).href;
  let loading = null;
  let worker = null;

  function loadScript(src) {
    return new Promise((resolve, reject) => {
      const s = document.createElement('script');
      s.src = src;
      s.onload = resolve;
      s.onerror = () => reject(new Error('load failed: ' + src));
      document.head.appendChild(s);
    });
  }

  async function getWorker() {
    if (worker) return worker;
    if (!loading) {
      loading = (async () => {
        if (!window.Tesseract) await loadScript(BASE + 'tesseract.min.js');
        const w = await window.Tesseract.createWorker(['kor', 'eng'], 1 /* LSTM */, {
          workerPath: BASE + 'worker.min.js',
          corePath: BASE + 'core/',
          langPath: BASE + 'lang',
          gzip: true,
        });
        // 엔진의 디버그 출력(줄 통계 등)이 콘솔을 메우지 않게 한다.
        await w.setParameters({ debug_file: '/dev/null' });
        worker = w;
        return w;
      })().catch((e) => {
        loading = null;
        throw e;
      });
    }
    return loading;
  }

  function decode(bytes) {
    return new Promise((resolve, reject) => {
      const url = URL.createObjectURL(new Blob([bytes]));
      const img = new Image();
      img.onload = () => {
        URL.revokeObjectURL(url);
        resolve(img);
      };
      img.onerror = () => {
        URL.revokeObjectURL(url);
        reject(new Error('image decode failed'));
      };
      img.src = url;
    });
  }

  // 회색조 → (어두운 화면이면 뒤집기) → 문턱 아래는 검정, 위는 흰색.
  // 긴 변이 2400px 를 넘으면 줄여서 읽는다(휴대폰 원본 사진은 4000px 이상).
  function binarize(img, threshold, sx, sy, sw, sh, scale) {
    sx = sx || 0;
    sy = sy || 0;
    sw = sw || img.naturalWidth;
    sh = sh || img.naturalHeight;
    const s = scale || 1;
    const c = document.createElement('canvas');
    c.width = Math.max(1, Math.round(sw * s));
    c.height = Math.max(1, Math.round(sh * s));
    const g = c.getContext('2d', { willReadFrequently: true });
    g.imageSmoothingQuality = 'high';
    g.drawImage(img, sx, sy, sw, sh, 0, 0, c.width, c.height);
    const d = g.getImageData(0, 0, c.width, c.height);
    const p = d.data;
    let sum = 0;
    for (let i = 0; i < p.length; i += 4) {
      const v = 0.299 * p[i] + 0.587 * p[i + 1] + 0.114 * p[i + 2];
      p[i] = v;
      sum += v;
    }
    const dark = sum / (p.length / 4) < 110;
    for (let i = 0; i < p.length; i += 4) {
      let v = p[i];
      if (dark) v = 255 - v;
      const o = v < threshold ? 0 : 255;
      p[i] = p[i + 1] = p[i + 2] = o;
      p[i + 3] = 255;
    }
    g.putImageData(d, 0, 0);
    return c;
  }

  function wordsOf(data, scale, dx, dy, lineBase) {
    const out = [];
    (data.lines || []).forEach((ln, li) => {
      (ln.words || []).forEach((w) => {
        out.push({
          text: w.text,
          conf: w.confidence,
          x: w.bbox.x0 / scale + dx,
          y: w.bbox.y0 / scale + dy,
          w: (w.bbox.x1 - w.bbox.x0) / scale,
          h: (w.bbox.y1 - w.bbox.y0) / scale,
          line: lineBase + li,
        });
      });
    });
    return out;
  }


  // 대화 화면에서 가운데에 놓인 줄(카카오톡 날짜 띠, 인스타그램 시각 줄)의 세로 범위를 화소로 찾는다.
  // 줄마다 왼쪽 끝 색과 다른 화소의 좌우 끝을 보고, 양쪽 가장자리에서 떨어져 있고 가운데에 모인 줄만 고른다.
  // 말풍선 줄은 프로필 사진(왼쪽)이나 내 말풍선(오른쪽)이 가장자리에 붙어 있어 빠진다.
  function centeredBands(img) {
    const s = Math.min(1, 600 / img.naturalWidth);
    const c = document.createElement('canvas');
    c.width = Math.round(img.naturalWidth * s);
    c.height = Math.round(img.naturalHeight * s);
    const g = c.getContext('2d', { willReadFrequently: true });
    g.drawImage(img, 0, 0, c.width, c.height);
    const { data } = g.getImageData(0, 0, c.width, c.height);
    const w = c.width;
    const h = c.height;
    const rows = [];
    for (let y = Math.round(h * 0.06); y < h * 0.93; y++) {
      const o = y * w * 4;
      const br = data[o + 8], bg = data[o + 9], bb = data[o + 10];
      let l = -1, r = -1;
      for (let x = 3; x < w - 3; x++) {
        const i = o + x * 4;
        if (Math.abs(data[i] - br) + Math.abs(data[i + 1] - bg) + Math.abs(data[i + 2] - bb) > 30) {
          if (l < 0) l = x;
          r = x;
        }
      }
      const ok = l > w * 0.15 && r < w * 0.85 && Math.abs((l + r) / 2 - w / 2) < w * 0.06;
      rows.push(ok ? [l, r] : null);
    }
    const bands = [];
    let cur = null;
    rows.forEach((v, k) => {
      const y = k + Math.round(h * 0.06);
      if (v) {
        if (cur && y - cur.y1 <= 2) {
          cur.y1 = y;
          cur.l = Math.min(cur.l, v[0]);
          cur.r = Math.max(cur.r, v[1]);
        } else {
          if (cur) bands.push(cur);
          cur = { y0: y, y1: y, l: v[0], r: v[1] };
        }
      }
    });
    if (cur) bands.push(cur);
    return bands
      .filter((b) => b.y1 - b.y0 >= h * 0.006 && b.y1 - b.y0 <= h * 0.04)
      .slice(0, 6)
      .map((b) => ({ y0: b.y0 / s, y1: (b.y1 + 1) / s, x0: b.l / s, x1: (b.r + 1) / s }));
  }

  // 잘라 낸 띠를 3배로 키워 오츠 문턱으로 흑백을 나누고, 적은 쪽(글자)을 검정으로 둔다 —
  // 밝은 띠의 검은 글씨든 어두운 띠의 흰 글씨든 같은 모양이 된다.
  function bandCanvas(img, b) {
    const pad = (b.y1 - b.y0) * 0.5;
    const sx = Math.max(0, b.x0 - pad * 2), sy = Math.max(0, b.y0 - pad);
    const sw = Math.min(img.naturalWidth, b.x1 + pad * 2) - sx;
    const sh = Math.min(img.naturalHeight, b.y1 + pad) - sy;
    const c = document.createElement('canvas');
    c.width = Math.round(sw * 3);
    c.height = Math.round(sh * 3);
    const g = c.getContext('2d', { willReadFrequently: true });
    g.imageSmoothingQuality = 'high';
    g.drawImage(img, sx, sy, sw, sh, 0, 0, c.width, c.height);
    const d = g.getImageData(0, 0, c.width, c.height);
    const p = d.data;
    const hist = new Array(256).fill(0);
    for (let i = 0; i < p.length; i += 4) {
      const v = Math.round(0.299 * p[i] + 0.587 * p[i + 1] + 0.114 * p[i + 2]);
      p[i] = v;
      hist[v]++;
    }
    const n = p.length / 4;
    let sum = 0;
    for (let t = 0; t < 256; t++) sum += t * hist[t];
    let sumB = 0, wB = 0, best = 0, thr = 128;
    for (let t = 0; t < 256; t++) {
      wB += hist[t];
      if (!wB || wB === n) continue;
      sumB += t * hist[t];
      const mB = sumB / wB, mF = (sum - sumB) / (n - wB);
      const between = wB * (n - wB) * (mB - mF) * (mB - mF);
      if (between > best) {
        best = between;
        thr = t;
      }
    }
    let dark = 0;
    for (let i = 0; i < p.length; i += 4) if (p[i] <= thr) dark++;
    const textIsDark = dark < n / 2;
    for (let i = 0; i < p.length; i += 4) {
      const isText = textIsDark ? p[i] <= thr : p[i] > thr;
      const o = isText ? 0 : 255;
      p[i] = p[i + 1] = p[i + 2] = o;
      p[i + 3] = 255;
    }
    g.putImageData(d, 0, 0);
    return { canvas: c, sx, sy };
  }

  const DATE_LINE = /\d{1,2}\s*월\s*\d{1,2}\s*일|오늘|어제/;

  const DAYS = '월화수목금토일';

  async function recognize(bytes, mode) {
    const w = await getWorker();
    const img = await decode(bytes);
    const W = img.naturalWidth;
    const H = img.naturalHeight;
    const fit = Math.min(1, 2400 / Math.max(W, H));
    const threshold = mode === 'chat' ? 140 : 200;
    await w.setParameters({
      tessedit_pageseg_mode: mode === 'chat' ? '4' : '6',
      tessedit_char_whitelist: '',
    });
    let { data } = await w.recognize(binarize(img, threshold, 0, 0, W, H, fit));
    if (mode !== 'chat') {
      const good = (d) =>
        (d.words || []).filter((x) => x.confidence >= 70 && /[가-힣0-9A-Za-z]{2,}/.test(x.text)).length;
      if (good(data) < 8) {
        const again = (await w.recognize(binarize(img, 170, 0, 0, W, H, fit))).data;
        if (good(again) > good(data)) data = again;
      }
    }
    let words = wordsOf(data, fit, 0, 0, 0);
    if (mode === 'chat') {
      // 날짜 띠의 작은 글씨는 전체 읽기에서 '202649 11월 202'처럼 틀리거나(띠 색이 바탕과 비슷),
      // 어두운 띠의 흰 글씨는 흑백에서 아예 사라진다. 띠만 잘라 크게 다시 읽어 날짜가 나오면 바꿔 넣는다.
      const bands = centeredBands(img);
      if (bands.length) {
        await w.setParameters({ tessedit_pageseg_mode: '7' });
        let k = 0;
        for (const b of bands) {
          const { canvas: bc, sx, sy } = bandCanvas(img, b);
          const r = (await w.recognize(bc)).data;
          if (!DATE_LINE.test((r.text || '').replace(/\s+/g, ' '))) continue;
          words = words.filter((x) => x.y + x.h / 2 < b.y0 - 2 || x.y + x.h / 2 > b.y1 + 2);
          words = words.concat(wordsOf(r, 3, sx, sy, 20000 + k++));
        }
      }
    }
    if (mode === 'schedule') {
      const have = new Set(words.filter((x) => DAYS.includes(x.text.trim()) && x.text.trim().length === 1).map((x) => x.text.trim()));
      if (have.size < 5) {
        // 머리글 줄 후보: 맨 위 띠, 그리고 위쪽 35% 안의 줄들(앞 4개).
        const bands = [[0, Math.round(H * 0.06)]];
        const seen = new Set();
        for (const x of words) {
          if (x.y > H * 0.35 || seen.has(x.line) || bands.length >= 5) continue;
          seen.add(x.line);
          const pad = x.h * 0.6;
          bands.push([Math.max(0, Math.round(x.y - pad)), Math.min(H, Math.round(x.y + x.h + pad))]);
        }
        await w.setParameters({ tessedit_pageseg_mode: '7', tessedit_char_whitelist: DAYS });
        for (const [y0, y1] of bands) {
          if (y1 - y0 < 8) continue;
          const strip = binarize(img, 215, 0, y0, W, y1 - y0, 3);
          const r = await w.recognize(strip);
          const found = wordsOf(r.data, 3, 0, y0, 10000 + y0).filter(
            (x) => x.conf > 60 && x.text.trim().length === 1 && DAYS.includes(x.text.trim()),
          );
          const distinct = new Set(found.map((x) => x.text.trim()));
          if (distinct.size >= 3) {
            words = words.concat(found.filter((x) => !have.has(x.text.trim())));
            break;
          }
        }
        await w.setParameters({ tessedit_char_whitelist: '' });
      }
    }
    return JSON.stringify({ text: data.text || '', words, width: W, height: H });
  }

  // 사용자 테스트의 예시 사진 받기(다운로드 링크).
  function download(url, name) {
    const a = document.createElement('a');
    a.href = url;
    a.download = name;
    document.body.appendChild(a);
    a.click();
    a.remove();
  }

  window.dailyOcr = {
    recognize: (bytes, mode) => recognize(bytes, mode),
    warmUp: () => getWorker().then(() => true),
    download,
  };
})();
