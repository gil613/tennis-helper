/* 날짜에 맞는 예약 링크를 고르고 접수 상태를 계산하는 로직 (화면 코드 없음) */
(function (root) {
  const DAY_MS = 86400000;
  const FRESH_MS = DAY_MS; // 수동 입력·스냅샷 상태는 24시간만 현재 상태로 인정
  const pad = (n) => String(n).padStart(2, "0");

  // ---- 한국 시간 도우미 ----
  function kst(y, m, d, time) { // m은 1~12, 범위를 넘으면 자동으로 넘김
    const [hh, mm] = (time || "00:00").split(":").map(Number);
    return new Date(Date.UTC(y, m - 1, d, hh - 9, mm));
  }
  function ymdOf(date) {
    const t = new Date(date.getTime() + 9 * 3600000);
    return t.getUTCFullYear() + "-" + pad(t.getUTCMonth() + 1) + "-" + pad(t.getUTCDate());
  }
  const split = (ymd) => ymd.split("-").map(Number);
  function dowOf(ymd) { const [y, m, d] = split(ymd); return new Date(Date.UTC(y, m - 1, d)).getUTCDay(); }
  function formatKst(date) {
    const ymd = ymdOf(date);
    const [, m, d] = split(ymd);
    const t = new Date(date.getTime() + 9 * 3600000);
    return m + "/" + d + "(" + "일월화수목금토"[dowOf(ymd)] + ") " + pad(t.getUTCHours()) + ":" + pad(t.getUTCMinutes());
  }
  const isHoliday = (ymd) => (root.KR_HOLIDAYS || []).includes(ymd);
  function dayTypeOf(ymd) { return isHoliday(ymd) || [0, 6].includes(dowOf(ymd)) ? "weekend" : "weekday"; }

  function safeUrl(url) {
    try { return /^https?:$/.test(new URL(url).protocol) ? url : ""; } catch (e) { return ""; }
  }

  // ---- 공고 이름 해석 ----
  function parsePeriod(name, svcStart, svcEnd, refDate) {
    const n = name.replace(/-\s*예약\s.*$/, ""); // "예약 12월15일 13시"는 이용기간이 아님
    const ref = refDate || new Date();
    const nearestYear = (m, d) => {
      const y = split(ymdOf(ref))[0];
      return [y - 1, y, y + 1].sort((a, b) => Math.abs(kst(a, m, d) - ref) - Math.abs(kst(b, m, d) - ref))[0];
    };
    const range = (m1, d1, m2, d2) => {
      const y1 = nearestYear(m1, d1);
      return [y1 + "-" + pad(m1) + "-" + pad(d1), (m2 < m1 ? y1 + 1 : y1) + "-" + pad(m2) + "-" + pad(d2)];
    };
    let x = n.match(/(\d{1,2})월\s*(\d{1,2})일\s*~\s*(?:(\d{1,2})월\s*)?(\d{1,2})일/);
    if (x) return range(+x[1], +x[2], +(x[3] || x[1]), +x[4]);
    x = n.match(/(\d{1,2})\/(\d{1,2})\s*~\s*(\d{1,2})\/(\d{1,2})/);
    if (x) return range(+x[1], +x[2], +x[3], +x[4]);
    x = n.match(/(?:20)?(\d{2})년(?:\s*(\d{1,2})월)?/);
    if (x) {
      const y = 2000 + Number(x[1]);
      if (!x[2]) return [y + "-01-01", y + "-12-31"];
      return [y + "-" + pad(x[2]) + "-01", ymdOf(kst(y, +x[2] + 1, 0))];
    }
    x = n.match(/(\d{1,2})월/);
    if (x) {
      const m = Number(x[1]);
      const y = nearestYear(m, 15);
      return [y + "-" + pad(m) + "-01", ymdOf(kst(y, m + 1, 0))];
    }
    if (svcStart && svcEnd) return [String(svcStart).slice(0, 10), String(svcEnd).slice(0, 10)];
    return null;
  }

  function parseSlots(name) {
    const text = name
      .replace(/-\s*예약\s.*$/, "")
      .replace(/토\s*\/\s*일\s*\/\s*공휴일/g, "주말")
      .replace(/토\s*\/\s*공휴일/g, "토요일휴일")
      .replace(/주말\s*(?:및|,|\.|-|·|\/)\s*공휴일/g, "주말");
    const parts = text.split(/(?:및|,|\/)(?=\s*(?:평일|주중|주말|[월화수목금토일]요일))/);
    const slots = [];
    parts.forEach((p) => {
      const dows = new Set();
      let holiday = false;
      if (/평일|주중/.test(p)) [1, 2, 3, 4, 5].forEach((d) => dows.add(d));
      if (/주말/.test(p)) { dows.add(0); dows.add(6); holiday = true; }
      if (/휴일/.test(p)) holiday = true;
      (p.match(/[월화수목금토일](?=요일)/g) || []).forEach((c) => dows.add("일월화수목금토".indexOf(c)));
      if (!dows.size) return;
      slots.push({ dows, holiday, time: timeOf(p) });
    });
    if (!slots.length) slots.push({ dows: new Set([0, 1, 2, 3, 4, 5, 6]), holiday: true, time: timeOf(text) });
    return slots;
  }
  function timeOf(text) {
    const night = /야간|저녁/.test(text);
    const day = /주간|낮|새벽/.test(text);
    return night === day ? "any" : night ? "night" : "day";
  }
  function slotFits(slot, ymd, time) {
    const holiday = isHoliday(ymd);
    const dow = dowOf(ymd);
    const dayOk = holiday ? slot.holiday : slot.dows.has(dow);
    return dayOk && (time === "all" || slot.time === "any" || slot.time === time);
  }

  function normalizeStatus(raw) {
    const s = String(raw || "");
    if (/중지/.test(s)) return "일시중지";
    if (/마감|종료/.test(s)) return "예약마감";
    if (/접수중/.test(s)) return "접수중";
    if (/안내중|예정|대기/.test(s)) return "오픈예정";
    return "확인필요";
  }

  function shortLabel(name) {
    const no = (name.match(/(\d{1,2})번\s*코트/) || [])[1];
    const letter = (name.match(/([A-Z])\s*(?:코트|면)/) || [])[1];
    const alt = (name.match(/테니스장(\d)\(/) || [])[1];
    const court = no ? no + "번" : letter ? letter + "코트" : alt ? alt + "번" : "";
    const hours = (name.match(/\d{1,2}시\s*~\s*\d{1,2}시|\d{1,2}:\d{2}~\d{1,2}:\d{2}/) || [""])[0].replace(/\s/g, "");
    const time = hours || { day: "주간", night: "야간" }[timeOf(name.replace(/-\s*예약\s.*$/, ""))] || "";
    // "평일야간/주말"처럼 섞인 공고는 시간 표기가 오해를 줄 수 있어 생략
    const mixed = parseSlots(name).length > 1 && !hours;
    return [court, mixed ? "" : time].filter(Boolean).join(" ") || "예약";
  }

  function toService(id, name, status, url, svcStart, svcEnd, refDate, from) {
    return { id, name, url, status: normalizeStatus(status), slots: parseSlots(name),
      period: parsePeriod(name, svcStart, svcEnd, refDate), label: shortLabel(name), from };
  }

  function snapshotServices(court) {
    const snap = root.SEOUL_LINKS;
    if (!snap) return [];
    const ref = new Date(snap.checkedAt);
    return snap.groups.filter((g) => g.court === court.id).flatMap((g) => g.rows.map((row) => {
      const [id, name, status] = row.split("|");
      const p = g.period || [];
      return toService(id, name, status, root.SEOUL_LINK_BASE + id, p[0], p[1], ref, "snapshot");
    }));
  }
  function liveServices(court, live) {
    if (!live || !court.seoulMatch) return [];
    const found = live.items.filter((it) => court.seoulMatch.test(it.name) || court.seoulMatch.test(it.place));
    const active = found.filter((it) => !/종료/.test(it.status)); // 끝난 예전 공고는 숨김
    return (active.length ? active : found)
      .map((it) => {
        const s = toService(it.svcId, it.name, it.status, safeUrl(it.url), it.svcStart, it.svcEnd, new Date(live.fetchedAt), "live");
        s.rcptStart = it.rcptStart;
        return s;
      }).filter((s) => s.url);
  }

  const inPeriod = (s, ymd) => !!s.period && s.period[0] <= ymd && ymd <= s.period[1];
  const RANK = { "접수중": 0, "오픈예정": 1, "확인필요": 2, "예약마감": 3, "일시중지": 4 };
  // 시간을 안 고르면 평일은 저녁, 주말은 주간 공고를 먼저 보여 줌 (클럽 예약 시간 1순위 기준)
  function sortServices(list, ymd, time) {
    const want = time !== "all" ? time : dayTypeOf(ymd) === "weekend" ? "day" : "night";
    const miss = (s) => (slotTime(s, ymd) === want ? 0 : 1);
    return list.slice().sort((a, b) => RANK[a.status] - RANK[b.status] || miss(a) - miss(b) ||
      a.label.localeCompare(b.label, "ko", { numeric: true }));
  }

  const slotTime = (s, ymd) => (s.slots.find((slot) => slotFits(slot, ymd, "all")) || {}).time;
  // '저녁'을 골랐는데 저녁 전용 공고가 있으면 시간 구분 없는 공고는 뺌
  function preferTime(list, ymd, time) {
    const only = time === "all" ? [] : list.filter((s) => slotTime(s, ymd) === time);
    return only.length ? only : list;
  }

  // ---- 링크 고르기 ----
  function manualLink(court, ymd) {
    const mine = (root.MY_LINKS || {})[court.id];
    if (!mine) return "";
    const key = dayTypeOf(ymd) === "weekend" ? "weekendUrl" : "weekdayUrl";
    const monthly = mine.monthly || {};
    for (const src of [monthly[ymd.slice(0, 7)], monthly[ymd.slice(0, 4)], mine]) {
      const url = src && safeUrl(String(src[key] || "").trim());
      if (url) return url;
    }
    return "";
  }

  // kind: manual(직접 입력) | exact(날짜에 맞는 공고) | other(다른 기간 공고) | site(구장 예약 사이트)
  function resolveLink(court, ymd, time, live) {
    const liveList = liveServices(court, live);
    const all = liveList.length ? liveList : snapshotServices(court);
    const fits = all.filter((s) => s.slots.some((slot) => slotFits(slot, ymd, time)));
    const services = sortServices(preferTime(fits.filter((s) => inPeriod(s, ymd)), ymd, time), ymd, time);
    const manual = manualLink(court, ymd);
    if (manual) return { kind: "manual", url: manual, services };
    if (services.length) return { kind: "exact", url: services[0].url, services };
    // 날짜에 맞는 공고 주소를 모를 때: 기간이 다른 공고 중 가장 최근 것
    const others = fits.filter((s) => s.period && s.status !== "일시중지");
    const latest = others.map((s) => s.period[1]).sort().pop();
    const near = sortServices(preferTime(others.filter((s) => s.period[1] === latest), ymd, time), ymd, time)[0];
    if (near) return { kind: "other", url: near.url, services: [], other: near };
    return { kind: "site", url: court.bookingUrl, services: [] };
  }

  // ---- 정기 오픈 일정 ----
  function openWindow(sc, ymd) {
    if (!sc || (sc.onlyWeekend && dayTypeOf(ymd) !== "weekend")) return null;
    const [y, m, d] = split(ymd);
    let open, close = null;
    const at = (month, day, time) => (day === "last" ? kst(y, month + 1, 0, time) : kst(y, month, day, time));
    if (sc.type === "monthly") {
      open = at(m + sc.monthOffset, sc.day, sc.time);
      if (sc.shiftSunday && dowOf(ymdOf(open)) === 0) open = new Date(open.getTime() + DAY_MS);
      if (sc.closeMonthEnd) close = new Date(kst(y, m + sc.monthOffset + 1, 1).getTime() - 60000);
    } else if (sc.type === "halfMonthly") {
      const h = d <= 15 ? sc.first : sc.second;
      open = at(m + h.monthOffset, h.day, sc.time);
    } else if (sc.type === "daysBefore") {
      open = kst(y, m, d - sc.days, sc.time);
    } else if (sc.type === "weekly") {
      const sinceMonday = (dowOf(ymd) + 6) % 7;
      const weeks = dayTypeOf(ymd) === "weekend" ? sc.weekendWeeks : sc.weekdayWeeks;
      open = kst(y, m, d - sinceMonday - (weeks - 1) * 7 + ((sc.openDow + 6) % 7), sc.time);
    } else return null;
    return { open, close };
  }
  function scheduleStatus(court, ymd, now) {
    const w = openWindow(court.schedule, ymd);
    if (!w) return null;
    const guess = !court.schedule.confirmed;
    const src = court.schedule.source;
    const base = { source: "schedule", guess };
    if (now < w.open) return { ...base, status: "오픈예정", detail: formatKst(w.open) + " 오픈" + (guess ? " 추정" : "") + " · " + src };
    if (w.close && now > w.close) return { ...base, status: "예약마감", detail: "정기 접수 종료 · " + src };
    return { ...base, status: "접수중", detail: formatKst(w.open) + "부터 접수" + (guess ? " 추정" : "") + " · 잔여석 미확인" };
  }

  // ---- 접수 상태 ----
  function aggregate(services) {
    for (const s of ["접수중", "오픈예정", "예약마감", "일시중지"]) if (services.some((x) => x.status === s)) return s;
    return "확인필요";
  }
  // 서울시 목록에 이 코트의 공고는 있는데 이 날짜에 맞는 것이 없음. 이름의 기간이 실제와 다른 공고가 있어 시간대는 보지 않음
  function missesDay(court, ymd, live) {
    const all = liveServices(court, live);
    return all.length > 0 && !all.some((s) => inPeriod(s, ymd) && s.slots.some((slot) => slotFits(slot, ymd, "all")));
  }
  function getStatus(court, ymd, link, live, manual, now) {
    const sched = scheduleStatus(court, ymd, now);
    const list = link.services;
    // 1년치 공고를 매일 조금씩 여는 곳: 공고가 '접수중'이어도 고른 날짜는 아직 안 열렸을 수 있음
    const rolling = court.schedule && /daysBefore|weekly/.test(court.schedule.type);
    if (rolling && sched && sched.status === "오픈예정") return sched;
    const count = list.length > 1 ? " · " + list.filter((s) => s.status === "접수중").length + "/" + list.length + "개 접수중" : "";
    if (list.length && list[0].from === "live") {
      const status = aggregate(list);
      const start = status === "오픈예정" && list.find((s) => s.status === "오픈예정" && s.rcptStart);
      const passed = start && sched && sched.status === "접수중"; // 접수 시각이 지났는데 API가 아직 '안내중'
      if (passed) return { status: "접수중", source: "live", guess: true, detail: sched.detail + " (서울시 API는 아직 '안내중')" };
      const when = start ? new Date(start.rcptStart.slice(0, 16).replace(" ", "T") + ":00+09:00") : null;
      return { status, source: "live", detail: (when && !isNaN(when) ? formatKst(when) + " 오픈 · " : "") + "서울시 공식 " + formatKst(new Date(live.fetchedAt)) + " 확인" + count };
    }
    if (manual && now - new Date(manual.at) < FRESH_MS) {
      return { status: manual.status, source: "manual", detail: "직접 갱신 · " + formatKst(new Date(manual.at)) + " 확인" };
    }
    const last = manual ? " · 마지막 확인 " + manual.status + " " + formatKst(new Date(manual.at)) : "";
    if (list.length) {
      const at = new Date(root.SEOUL_LINKS.checkedAt);
      const status = aggregate(list);
      const opened = status === "오픈예정" && sched && sched.status === "접수중"; // 확인 뒤에 접수가 시작됨
      if (now - at < FRESH_MS && !opened) return { status, source: "snapshot", detail: formatKst(at) + " 확인" + count };
      if (sched) return { ...sched, detail: sched.detail + last };
      return { status: "확인필요", source: "none", detail: "마지막 확인 " + status + " " + formatKst(at) };
    }
    // 공고가 없는 날짜는 정기 일정이 지났어도 접수중이라고 할 수 없음 (예: 일요일 공고가 없는 코트)
    const unsure = sched && sched.status === "접수중" && missesDay(court, ymd, live);
    if (sched && !unsure) return { ...sched, detail: sched.detail + last };
    return { status: "확인필요", source: "none", detail: manual ? last.slice(3) : "예약 페이지에서 확인 후 직접 갱신해 줘" };
  }

  function distanceKm(court) {
    const h = root.HOME_BASE;
    if (!h || !court.lat) return null;
    const dy = (court.lat - h.lat) * 111, dx = (court.lng - h.lng) * 88;
    return Math.max(1, Math.round(Math.hypot(dx, dy)));
  }

  // ---- 짧은 표기 ----
  const shortName = (court) => court.name.replace(/\(.*?\)/g, "").replace(/테니스장/g, "").replace(/\s+/g, " ").trim();
  function slotLabel(from, to) {
    if (!/:00$/.test(from) || !/:00$/.test(to)) return from + "~" + to;
    return Number(from.slice(0, 2)) + "~" + Number(to.slice(0, 2)) + "시";
  }

  // ---- 다가오는 접수 ----
  function nextOpenings(courts, now) {
    const [y, m, d] = split(ymdOf(now));
    const days = Array.from({ length: 71 }, (_, i) => kst(y, m, d + i)); // 오늘부터 70일 뒤까지의 이용일
    const groups = new Map();
    const daily = [];
    courts.forEach((court) => {
      if (!court.schedule) return;
      const item = { court, guess: !court.schedule.confirmed };
      if (court.schedule.type === "daysBefore") { daily.push(item); return; }
      let first = null;
      days.forEach((day) => {
        const w = openWindow(court.schedule, ymdOf(day));
        if (!w || w.open <= now || w.open > day) return; // 이용일 0시보다 늦은 접수 시작은 잘못 계산된 값
        if (!first || w.open < first) first = w.open;
      });
      if (!first) return;
      const key = first.getTime();
      if (!groups.has(key)) groups.set(key, { at: first, items: [] });
      groups.get(key).items.push(item);
    });
    return { upcoming: [...groups.values()].sort((a, b) => a.at - b.at), daily };
  }

  // ---- 빈자리 찾기 (data는 /api/slots 응답) ----
  function dateFits(query, ymd) {
    if (query.dateMode === "date") return ymd === query.date;
    if (query.dateMode === "dow") return query.dows.includes(dowOf(ymd));
    return dayTypeOf(ymd) === query.dateMode;
  }
  function timeFits(query, from, to) {
    if (query.timeMode === "day") return from < "18:00";
    if (query.timeMode === "night") return from >= "18:00";
    if (query.timeMode === "hour") { const t = pad(query.hour) + ":00"; return from <= t && t < to; }
    return true;
  }
  // 실내외·지역·코트를 모두 만족해야 함. 예전에 저장한 조건에는 env와 districts가 없음
  function courtFits(query, court) {
    const { env = "all", districts = [], courts } = query;
    return (env === "all" || court.env === env) && (!districts.length || districts.includes(court.district)) &&
      (!courts.length || courts.includes(court.id));
  }
  function findSlots(data, query, now, state = "open") {
    const order = new Map(root.COURTS.map((c, i) => [c.id, i]));
    const fits = new Set(root.COURTS.filter((c) => courtFits(query, c)).map((c) => c.id));
    const t = new Date(now.getTime() + 9 * 3600000);
    const nowKey = ymdOf(now) + " " + pad(t.getUTCHours()) + ":" + pad(t.getUTCMinutes());
    const found = [];
    data.services.forEach((service) => {
      if (service.state !== state || !fits.has(service.court)) return;
      Object.keys(service.free).forEach((date) => {
        if (!dateFits(query, date)) return;
        service.free[date].forEach(([from, to, left]) => {
          if (date + " " + from > nowKey && timeFits(query, from, to)) found.push({ service, date, from, to, left });
        });
      });
    });
    return found.sort((a, b) => a.date.localeCompare(b.date) || order.get(a.service.court) - order.get(b.service.court) ||
      a.from.localeCompare(b.from) || a.service.unit.localeCompare(b.service.unit, "ko", { numeric: true }));
  }
  function queryText(query) {
    let date = query.dateMode === "weekend" ? "주말·공휴일" : "주중";
    if (query.dateMode === "dow") date = [1, 2, 3, 4, 5, 6, 0].filter((d) => query.dows.includes(d)).map((d) => "일월화수목금토"[d]).join("·");
    if (query.dateMode === "date") date = formatKst(kst(...split(query.date))).split(" ")[0];
    const time = { all: "시간 전체", day: "주간", night: "야간", hour: query.hour + "시" }[query.timeMode];
    const picked = root.COURTS.filter((c) => query.courts.includes(c.id));
    const areas = (query.districts || []).slice().sort();
    let place = "코트 전체";
    if (picked.length) place = shortName(picked[0]) + (picked.length > 1 ? " 외 " + (picked.length - 1) + "곳" : "");
    else if (areas.length) place = areas.length < 3 ? areas.join("·") : areas[0] + " 외 " + (areas.length - 1) + "개 지역";
    const env = query.env && query.env !== "all" ? query.env : "";
    return [date, time, env, place].filter(Boolean).join(" · ");
  }

  root.CourtLogic = { parsePeriod, parseSlots, resolveLink, getStatus, openWindow, dayTypeOf, isHoliday, dowOf, ymdOf, formatKst, distanceKm, snapshotServices,
    shortName, slotLabel, nextOpenings, courtFits, findSlots, queryText };
})(typeof window !== "undefined" ? window : globalThis);
