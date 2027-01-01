// 지금 예약할 수 있는 빈자리 모음. 서울시 공식 Open API 2개(시간별 빈자리 + 공고 상태)를 합침
import { COURTS } from "./_courts.js";

const SLOT_SERVICE = "tvYeyakTennis2026"; // 이름에 연도가 있음 → 서울시가 새 서비스를 열면 여기만 바꿈
const NOTICE_SERVICE = "ListPublicReservationSport";
const SUB_CATEGORY = encodeURIComponent("테니스장");
const PAGE = 1000; // 서울시 API가 한 번에 주는 최대 줄 수
const MAX_PARALLEL = 8;
const CALL_MS = 20000;
const TOTAL_MS = 150000;
const KEEP_MS = 120000; // 배포 캐시(10분)와 겹쳐도 화면 기준인 15분을 넘지 않게 짧게 둠
const CACHE = "public, s-maxage=600, stale-while-revalidate=86400, stale-if-error=86400";

let saved = null; // { at, body }
let running = null; // 진행 중인 모으기. 동시에 온 요청은 이 약속을 같이 씀

function respond(body, status = 200, cacheHeader = "no-store") {
  return new Response(typeof body === "string" ? body : JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json; charset=utf-8", "Cache-Control": cacheHeader }
  });
}

// ---- 서울시 API 호출 ----
// 주소에 인증키가 있으므로 오류 문구에는 서비스 이름과 구간만 적음
async function callOnce(key, service, from, to, suffix, stop) {
  const where = `${service} ${from}~${to}`;
  const url = `http://openAPI.seoul.go.kr:8088/${encodeURIComponent(key)}/json/${service}/${from}/${to}/${suffix}`;
  let status, raw;
  try {
    const res = await fetch(url, { signal: AbortSignal.any([stop, AbortSignal.timeout(CALL_MS)]) });
    status = res.status;
    raw = res.ok ? await res.json() : null;
  } catch {
    throw new Error(`${where} 연결 실패`);
  }
  if (!raw) throw new Error(`${where} HTTP ${status}`);
  const block = raw[service];
  const code = block?.RESULT?.CODE || raw.RESULT?.CODE;
  if (code !== "INFO-000" || !Array.isArray(block?.row)) throw new Error(`${where} 응답 코드 ${code || "없음"}`);
  return { total: Number(block.list_total_count), rows: block.row };
}

async function call(key, service, from, to, suffix, stop) {
  try {
    return await callOnce(key, service, from, to, suffix, stop);
  } catch (err) {
    if (stop.aborted) throw err;
    return callOnce(key, service, from, to, suffix, stop);
  }
}

// ---- 자리 만들기 ----
function courtOf(row) {
  return COURTS.find((c) => c.seoulMatch && (c.seoulMatch.test(row.SVC_NM || "") || c.seoulMatch.test(row.PLACE_NM || "")));
}

function unitOf(name) {
  let m = name.match(/(\d{1,2})\s*번\s*(?:코트|면)?/);
  if (m) return m[1] + "번 코트";
  m = name.match(/([A-Z])\s*(?:코트|면)/);
  if (m) return m[1] + "코트";
  m = name.match(/(\d)\s*(?:코트|면)/) || name.match(/테니스장(\d)\(/);
  return m ? m[1] + "번 코트" : "";
}

// 우리 코트의 줄만, 쓰는 값만 남김 (전체가 약 125,000줄이라 메모리를 아낌)
function pickRows(rows) {
  const out = [];
  for (const r of rows) {
    const court = courtOf(r);
    if (!court) continue;
    out.push({
      court: court.id, id: r.SVC_ID, name: r.SVC_NM || "", date: r.USE_DE, from: r.USE_BEGIN_HM, to: r.USE_END_HM,
      left: Number(r.REMNDR_CO), can: r.RESVE_POSBL_YN === "Y", fee: Number(r.STD_CHRGE) || 0
    });
  }
  return out;
}

function build(rows, notices, fetchedAt) {
  const now = fetchedAt.slice(0, 10) + " " + fetchedAt.slice(11, 16);
  const timeKey = (r) => r.court + "|" + r.date + "|" + r.from;
  const covered = new Set(rows.map((r) => r.court));
  const announced = new Set(rows.filter((r) => notices.has(r.id)).map(timeKey));
  const closed = new Set();
  const services = new Map();

  for (const r of rows) {
    if (!r.can || !(r.left >= 1) || r.date + " " + r.from <= now) continue;
    const notice = notices.get(r.id);
    let state;
    if (notice === undefined) {
      if (announced.has(timeKey(r))) continue; // 새 공고로 바뀐 옛 공고
      state = "check";
    } else if (notice === "접수중") state = "open";
    else if (notice === "예약일시중지") state = "paused";
    else {
      if (/마감|종료/.test(notice)) closed.add(r.court);
      continue;
    }
    if (!services.has(r.id)) {
      services.set(r.id, { id: r.id, court: r.court, unit: unitOf(r.name), name: r.name.trim().replace(/\s+/g, " "), state, fee: r.fee, free: {} });
    }
    const free = services.get(r.id).free;
    (free[r.date] ||= []).push([r.from, r.to, r.left]);
  }

  for (const s of services.values()) {
    s.free = Object.fromEntries(Object.keys(s.free).sort().map((d) => [d, s.free[d].sort((a, b) => a[0].localeCompare(b[0]))]));
  }
  const order = new Map(COURTS.map((c, i) => [c.id, i]));
  const list = [...services.values()].sort((a, b) => order.get(a.court) - order.get(b.court) || a.id.localeCompare(b.id));
  const shown = new Set(list.map((s) => s.court));
  const ids = COURTS.map((c) => c.id);
  return {
    ok: true, mode: "live", fetchedAt,
    covered: ids.filter((id) => covered.has(id)),
    checkCourts: ids.filter((id) => closed.has(id) && !shown.has(id)),
    services: list
  };
}

// 하나라도 끝내 실패하면 전체를 실패로 처리 (일부만 주면 빈자리가 없는 것처럼 보임)
async function collect(key) {
  const fetchedAt = new Date(Date.now() + 9 * 3600000).toISOString().slice(0, 19) + "+09:00";
  const failed = new AbortController();
  const stop = AbortSignal.any([failed.signal, AbortSignal.timeout(TOTAL_MS)]);
  try {
    const [first, notice] = await Promise.all([
      call(key, SLOT_SERVICE, 1, PAGE, "", stop),
      call(key, NOTICE_SERVICE, 1, PAGE, SUB_CATEGORY, stop)
    ]);
    if (!(first.total >= first.rows.length)) throw new Error(`${SLOT_SERVICE} 전체 줄 수를 알 수 없음`);

    const pages = [pickRows(first.rows)];
    const count = Math.ceil(first.total / PAGE);
    let next = 1;
    const worker = async () => {
      while (next < count) {
        const i = next++;
        const page = await call(key, SLOT_SERVICE, i * PAGE + 1, Math.min((i + 1) * PAGE, first.total), "", stop);
        pages[i] = pickRows(page.rows);
      }
    };
    await Promise.all(Array.from({ length: MAX_PARALLEL }, worker));
    return build(pages.flat(), new Map(notice.rows.map((r) => [r.SVCID, r.SVCSTATNM || ""])), fetchedAt);
  } catch (err) {
    failed.abort(); // 남은 요청을 멈춤
    throw err;
  }
}

export async function GET(request) {
  // 주소에 값을 붙이면 캐시를 피해 반복 호출할 수 있으므로 막음
  if (request.url.includes("?")) return respond({ ok: false, error: "이 주소에는 값을 붙일 수 없어요." }, 400);

  const key = (process.env.SEOUL_OPENAPI_KEY || "").trim();
  if (!key) return respond({ ok: true, mode: "not_configured", services: [], covered: [], checkCourts: [] });

  if (saved && Date.now() - saved.at < KEEP_MS) return respond(saved.body, 200, CACHE);
  try {
    running ||= collect(key)
      .then((data) => {
        saved = { at: Date.now(), body: JSON.stringify(data) };
        return saved.body;
      })
      .finally(() => { running = null; });
    return respond(await running, 200, CACHE);
  } catch (err) {
    console.error("빈자리 모으기 실패:", err.message);
    return respond({ ok: false, error: "서울시 빈자리를 모으지 못했어요. 잠시 후 다시 시도해 주세요." }, 502);
  }
}
