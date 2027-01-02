/* ============================================================
 * 1) 직접 입력 칸 — 예약 링크는 여기에 붙여넣으면 끝!
 * ============================================================
 * 여기에 넣은 주소가 자동으로 찾은 링크보다 항상 먼저 열립니다.
 *
 *   weekdayUrl : 평일 예약 페이지
 *   weekendUrl : 주말·공휴일 예약 페이지
 *   monthly    : 달마다 주소가 바뀌는 곳. "연-월" 또는 "연도"로 적습니다.
 *
 * 예시)
 *   "seoul-forest": {
 *     weekdayUrl: "", weekendUrl: "",
 *     monthly: {
 *       "2027-01": { weekdayUrl: "https://...평일", weekendUrl: "https://...주말" },
 *       "2027":    { weekdayUrl: "https://...",     weekendUrl: "https://..." }
 *     }
 *   },
 *
 * 적용 순서: 해당 월 > 해당 연도 > 공통 주소 > 자동 링크 > 구장 예약 사이트
 * ============================================================ */
window.MY_LINKS = {
  // --- 평일/주말 개별 주소를 아직 모르는 곳 (지금은 구장 예약 사이트가 열림) ---
  "mokdong":        { weekdayUrl: "", weekendUrl: "", monthly: {} }, // 목동테니스장 실내 4~6번
  "olympic":        { weekdayUrl: "", weekendUrl: "", monthly: {} }, // 올림픽공원 실내 5~8번
  "maeheon":        { weekdayUrl: "", weekendUrl: "", monthly: {} }, // 매헌시민의숲 실내
  "sinbanpo":       { weekdayUrl: "", weekendUrl: "", monthly: {} }, // 신반포스포츠센터
  "uos":            { weekdayUrl: "", weekendUrl: "", monthly: {} }, // 서울시립대 실내
  "yongsan-garden": { weekdayUrl: "", weekendUrl: "", monthly: {} }, // 용산어린이정원
  "sonkijeong":     { weekdayUrl: "", weekendUrl: "", monthly: {} }, // 손기정체육공원
  "jungang-girls":  { weekdayUrl: "", weekendUrl: "", monthly: {} }, // 중앙여고 (지금은 네이버 지도가 열림)
  "kau-aircourt":   { weekdayUrl: "", weekendUrl: "", monthly: {} }, // 항공대 에어코트 (지금은 네이버 지도가 열림)

  // --- 2027년 1월 공고 주소가 아직 확인되지 않은 곳 ---
  "mangwon-hangang":   { weekdayUrl: "", weekendUrl: "", monthly: { "2027-01": { weekdayUrl: "", weekendUrl: "" } } },
  "mangwon-nadeulmok": { weekdayUrl: "", weekendUrl: "", monthly: { "2027-01": { weekdayUrl: "", weekendUrl: "" } } },
  "jamwon":            { weekdayUrl: "", weekendUrl: "", monthly: { "2027-01": { weekdayUrl: "", weekendUrl: "" } } },
  "ichon":             { weekdayUrl: "", weekendUrl: "", monthly: { "2027-01": { weekdayUrl: "", weekendUrl: "" } } },
  "nanji":             { weekdayUrl: "", weekendUrl: "", monthly: { "2027-01": { weekdayUrl: "", weekendUrl: "" } } },
  "ttukseom":          { weekdayUrl: "", weekendUrl: "", monthly: { "2027-01": { weekdayUrl: "", weekendUrl: "" } } },
  "hannam":            { weekdayUrl: "", weekendUrl: "", monthly: { "2027-01": { weekdayUrl: "", weekendUrl: "" } } },
  "children-park":     { weekdayUrl: "", weekendUrl: "", monthly: { "2027-01": { weekdayUrl: "", weekendUrl: "" } } },

  // --- 일부 요일 공고가 확인되지 않은 곳 ---
  "dongjak":  { weekdayUrl: "", weekendUrl: "", monthly: {} }, // 2027년 주말 공고 미확인
  "hyeonjeo": { weekdayUrl: "", weekendUrl: "", monthly: {} }  // 평일 공고 미확인
};

/* ============================================================
 * 2) 공휴일 — 평일이어도 '주말·공휴일' 예약 페이지로 연결할 날짜
 *    (임시공휴일이 생기면 한 줄 추가)
 * ============================================================ */
window.KR_HOLIDAYS = [
  "2026-12-25",
  "2027-01-01", "2027-02-06", "2027-02-07", "2027-02-08", "2027-02-09",
  "2027-03-01", "2027-05-01", "2027-05-03", "2027-05-05", "2027-05-13", "2027-06-06",
  "2027-07-17", "2027-07-19",
  "2027-08-15", "2027-08-16", "2027-09-14", "2027-09-15", "2027-09-16",
  "2027-10-03", "2027-10-04", "2027-10-09", "2027-10-11", "2027-12-25", "2027-12-27"
];

/* ============================================================
 * 3) 코트 목록
 *    기준 위치: 서울 마포구 임정로21길 45 (공덕동)
 *
 *    tier      1=실내 우선, 2=가까운 공공코트, 3=중간 거리
 *    env       "실내" | "실외"
 *    surfaces  "하드" | "인조잔디" | "클레이" | "카펫잔디"
 *    lat/lng   거리 표시용 대략적인 위치 (길찾기는 네이버지도 사용)
 *    bookingUrl  개별 링크가 없을 때 열리는 구장 예약 사이트
 *    siteLabel   (선택) bookingUrl 버튼 문구. 없으면 "예약 사이트 열기"
 *    mapQuery    (선택) 네이버지도 검색어. 없으면 "서울 + 코트 이름"
 *    seoulMatch  서울시 공식 API에서 이 코트의 공고를 찾는 검색식
 *    schedule  정기 오픈 규칙. confirmed:false는 '추정'으로 표시됩니다.
 *       monthly     이용월 기준 monthOffset개월 뒤(-1=전달) day일 time 오픈
 *                   day에 "last"를 쓰면 말일
 *       halfMonthly 1~15일분(first) / 16일~말일분(second)을 따로 오픈
 *       daysBefore  이용일 days일 전 time 오픈
 *       onlyWeekend true면 주말·공휴일에만 규칙 적용
 *       weekly      매주 openDow(0=일)요일 time, 평일/주말 각각 N주치 오픈
 * ============================================================ */
window.HOME_BASE = { label: "공덕동", lat: 37.5455, lng: 126.955 };
window.SEOUL_LIST_URL = "https://yeyak.seoul.go.kr/web/search/selectPageListDetailSearchImg.do?code=T100&dCode=T108";

window.COURTS = [
  // ---------- 1티어: 실내 ----------
  { id: "gyenam", tier: 1, name: "계남 실내", district: "구로구", env: "실내", surfaces: ["하드"], lat: 37.5075, lng: 126.8545,
    note: "실내 A·B·C 3면 (실외 별도)", bookingUrl: SEOUL_LIST_URL, seoulMatch: /계남.*실내/,
    schedule: { type: "monthly", monthOffset: -1, day: 25, time: "08:00", confirmed: true, source: "공고 원문 · 타구민 기준 (구로구민 07:00)" } },
  { id: "mokdong", tier: 1, name: "목동테니스장 실내 (4~6번)", district: "양천구", env: "실내", surfaces: ["하드"], lat: 37.532, lng: 126.877,
    note: "실내 하드 3면 · 양천구민은 09:00부터 우선 예약 · 02-2643-0686", bookingUrl: "https://www.ycs.or.kr/fmcs/4", seoulMatch: null,
    schedule: { type: "daysBefore", days: 7, time: "09:30", confirmed: true, source: "양천구시설관리공단 · 타구민 기준" } },
  { id: "olympic", tier: 1, name: "올림픽공원 실내 (5~8번)", district: "송파구", env: "실내", surfaces: ["하드"], lat: 37.5163, lng: 127.1262,
    note: "실내 하드 4면 (5~8번 집중 확인)", bookingUrl: "https://www.ksponco.or.kr/online/tennis/resrvtn_aplictn.do", seoulMatch: null,
    schedule: { type: "daysBefore", days: 6, time: "09:00", confirmed: true, source: "공식 안내 · 이용일 6일 전" } },
  { id: "maeheon", tier: 1, name: "매헌시민의숲 실내", district: "서초구", env: "실내", surfaces: ["하드"], lat: 37.4713, lng: 127.0363,
    note: "실내 하드 3면 · 네이버예약 · 관리실 02-575-4777", bookingUrl: "https://booking.naver.com/booking/10/bizes/210031", seoulMatch: null, schedule: null },
  { id: "sinbanpo", tier: 1, name: "신반포스포츠센터 실내", district: "서초구", env: "실내", surfaces: ["인조잔디"], lat: 37.504, lng: 126.996,
    note: "실내 바닥은 방문 전 확인 권장", bookingUrl: "https://sinbanposc.co.kr/ko", seoulMatch: null, schedule: null },
  { id: "uos", tier: 1, name: "서울시립대 실내", district: "동대문구", env: "실내", surfaces: ["하드"], lat: 37.5838, lng: 127.059,
    note: "실내 하드 3면 · 일반인은 화요일부터 예약", bookingUrl: "https://wise.uos.ac.kr/wellness", seoulMatch: null,
    schedule: { type: "weekly", openDow: 2, time: "10:00", weekdayWeeks: 2, weekendWeeks: 1, confirmed: true, source: "시립대 운영방침 기준" } },
  { id: "seonam", tier: 1, name: "서남센터 실내 (8~10번)", district: "강서구", env: "실내", surfaces: ["하드"], lat: 37.57, lng: 126.829,
    note: "실내 하드 3면 · 코트별 상시 페이지", bookingUrl: SEOUL_LIST_URL, seoulMatch: /서남센터.*테니스장\s*(8|9|10)번/, schedule: { type: "daysBefore", days: 10, time: "06:00", confirmed: true, source: "공고 원문 · 이용 10일 전" } },

  // ---------- 2티어: 가까운 공공코트 ----------
  { id: "sonkijeong", tier: 2, name: "손기정체육공원 (손기정문화체육센터)", district: "중구", env: "실외", surfaces: ["인조잔디"], lat: 37.5553, lng: 126.9657,
    note: "2면 · 중구민은 매월 21일, 타구민은 27일부터 다음 달분 접수", bookingUrl: "https://www.e-junggu.or.kr/fmcs/314", seoulMatch: /손기정/,
    schedule: { type: "monthly", monthOffset: -1, day: 27, time: "09:00", closeMonthEnd: true, confirmed: true, source: "중구시설관리공단 · 타구민 기준" } },
  { id: "yongsan-garden", tier: 2, name: "용산어린이정원", district: "용산구", env: "실외", surfaces: ["하드", "인조잔디"], lat: 37.5285, lng: 126.973,
    note: "하드 4면 + 인조잔디 2면", bookingUrl: "https://yongsanparkstory.kr/sports_field_reserve?pg_gubun=main&no=6", seoulMatch: null, schedule: null },
  { id: "hyeonjeo", tier: 2, name: "현저테니스장", district: "서대문구", env: "실외", surfaces: ["인조잔디"], lat: 37.5755, lng: 126.9555,
    note: "2면 · 보름 단위로 공고", bookingUrl: SEOUL_LIST_URL, seoulMatch: /현저/,
    schedule: { type: "halfMonthly", first: { monthOffset: -1, day: 25 }, second: { monthOffset: 0, day: 10 }, time: "09:00", onlyWeekend: true, confirmed: true, source: "서울시민 기준 (서대문구민 00:00)" } },
  { id: "ichon", tier: 2, name: "이촌한강공원 테니스장", district: "용산구", env: "실외", surfaces: ["클레이"], lat: 37.5165, lng: 126.972,
    note: "8면 (온라인 4~8번 확인)", bookingUrl: SEOUL_LIST_URL, seoulMatch: /이촌/, schedule: { type: "monthly", monthOffset: 0, day: 1, time: "00:00", confirmed: false, source: "공식 공고 접수기간 기준" } },
  { id: "jangchung", tier: 2, name: "장충테니스장", district: "중구", env: "실외", surfaces: ["하드"], lat: 37.556, lng: 127.003,
    note: "9면 · 보름 단위로 공고", bookingUrl: SEOUL_LIST_URL, seoulMatch: /장충/,
    schedule: { type: "halfMonthly", first: { monthOffset: -1, day: 25 }, second: { monthOffset: 0, day: 10 }, time: "10:00", confirmed: true, source: "공고 원문 · 매달 10일·25일" } },
  { id: "hannam", tier: 2, name: "한남테니스장", district: "용산구", env: "실외", surfaces: ["인조잔디"], lat: 37.5385, lng: 127.008,
    note: "12면", bookingUrl: SEOUL_LIST_URL, seoulMatch: /한남/, schedule: { type: "halfMonthly", first: { monthOffset: -1, day: "last" }, second: { monthOffset: 0, day: 15 }, time: "09:00", confirmed: true, source: "공고 원문 · 매월 말일·15일" } },
  { id: "mangwon-nadeulmok", tier: 2, name: "망원나들목 테니스장", district: "마포구", env: "실외", surfaces: ["인조잔디"], lat: 37.5525, lng: 126.8995,
    note: "4면 (온라인 2번 확인) · 마포구민 조건은 공고에서 확인", bookingUrl: SEOUL_LIST_URL, seoulMatch: /망원\s*나들목/,
    schedule: { type: "monthly", monthOffset: 0, day: 1, time: "10:00", confirmed: false, source: "12월 공고 기준" } },
  { id: "seoul-forest", tier: 2, name: "서울숲 테니스장", district: "성동구", env: "실외", surfaces: ["인조잔디"], lat: 37.5445, lng: 127.0375,
    note: "5면 · 평일/주말 페이지 분리 · 같은 곳 코트 이동 2시간 조합 OK", bookingUrl: SEOUL_LIST_URL, seoulMatch: /서울숲/,
    schedule: { type: "daysBefore", days: 30, time: "09:00", confirmed: true, source: "매일 오픈 · 이용일 30일 전" } },
  { id: "jungang-girls", tier: 2, name: "중앙여고 테니스장", district: "서대문구", env: "실외", surfaces: ["하드"], lat: 37.5627, lng: 126.9534,
    note: "학교 코트 · 외부 대관 여부와 예약 방법은 학교에 확인 필요", bookingUrl: "https://map.naver.com/p/search/" + encodeURIComponent("중앙여고 테니스장"),
    siteLabel: "네이버 지도에서 예약 정보 확인 ↗", mapQuery: "중앙여고 테니스장", seoulMatch: null, schedule: null },

  // ---------- 3티어: 중간 거리 ----------
  { id: "kau-aircourt", tier: 3, name: "항공대 에어코트 (한국항공대 테니스장)", district: "고양시 덕양구", env: "실외", surfaces: ["하드"], lat: 37.6022, lng: 126.866,
    note: "항공대학로 76 · 예약 방법과 요금은 구장에 확인 필요", bookingUrl: "https://map.naver.com/p/search/" + encodeURIComponent("항공대 에어코트 테니스장"),
    siteLabel: "네이버 지도에서 예약 정보 확인 ↗", mapQuery: "항공대 에어코트 테니스장", seoulMatch: null, schedule: null },
  { id: "mangwon-hangang", tier: 3, name: "망원한강공원 테니스장", district: "마포구", env: "실외", surfaces: ["클레이"], lat: 37.5545, lng: 126.896,
    note: "6면 (온라인 1~4번 확인)", bookingUrl: SEOUL_LIST_URL, seoulMatch: /망원\s*한강/,
    schedule: { type: "monthly", monthOffset: 0, day: 1, time: "00:00", confirmed: false, source: "공식 공고 접수기간 기준" } },
  { id: "jamwon", tier: 3, name: "잠원한강공원 테니스장", district: "서초구", env: "실외", surfaces: ["클레이"], lat: 37.521, lng: 127.012,
    note: "6면 (온라인 1~3번 확인)", bookingUrl: SEOUL_LIST_URL, seoulMatch: /잠원/,
    schedule: { type: "monthly", monthOffset: 0, day: 1, time: "00:00", confirmed: false, source: "공식 공고 접수기간 기준" } },
  { id: "dongjak", tier: 3, name: "동작테니스장", district: "동작구", env: "실외", surfaces: ["클레이"], lat: 37.503, lng: 126.979,
    note: "동작주차공원 · 6면", bookingUrl: SEOUL_LIST_URL, seoulMatch: /동작테니스장(?!\s*공지)/, schedule: { type: "daysBefore", days: 7, time: "09:00", confirmed: true, source: "공고 기준 · 이용일 7일 전" } },
  { id: "gajwa", tier: 3, name: "가좌테니스장", district: "서대문구", env: "실외", surfaces: ["인조잔디"], lat: 37.576, lng: 126.915,
    note: "2면 · 보름 단위로 공고", bookingUrl: SEOUL_LIST_URL, seoulMatch: /가좌/,
    schedule: { type: "halfMonthly", first: { monthOffset: -1, day: 25 }, second: { monthOffset: 0, day: 10 }, time: "09:00", confirmed: true, source: "서울시민 기준 (서대문구민 00:00)" } },
  { id: "worldcup", tier: 3, name: "월드컵공원 테니스장", district: "마포구", env: "실외", surfaces: ["하드"], lat: 37.564, lng: 126.893,
    note: "일부 자료엔 클레이로 표기 · 바닥 확인 권장", bookingUrl: SEOUL_LIST_URL, seoulMatch: /월드컵공원/,
    schedule: { type: "monthly", monthOffset: -1, day: 15, time: "13:00", shiftSunday: true, confirmed: true, source: "공고 원문" } },
  { id: "nanji", tier: 3, name: "난지한강공원 테니스장", district: "마포구", env: "실외", surfaces: ["하드"], lat: 37.5665, lng: 126.876,
    note: "3면", bookingUrl: SEOUL_LIST_URL, seoulMatch: /난지\s*한강/,
    schedule: { type: "monthly", monthOffset: 0, day: 1, time: "00:00", confirmed: false, source: "공식 공고 접수기간 기준" } },
  { id: "sindorim", tier: 3, name: "신도림테니스장", district: "구로구", env: "실외", surfaces: ["하드"], lat: 37.5085, lng: 126.883,
    note: "4면 · 시간대별 페이지 분리", bookingUrl: SEOUL_LIST_URL, seoulMatch: /신도림/,
    schedule: { type: "monthly", monthOffset: -1, day: 25, time: "07:00", confirmed: true, source: "2027년 1월 공고 기준" } },
  { id: "samcheong", tier: 3, name: "삼청테니스장", district: "종로구", env: "실외", surfaces: ["클레이", "하드"], lat: 37.591, lng: 126.984,
    note: "클레이 4면 + 하드 2면", bookingUrl: SEOUL_LIST_URL, seoulMatch: /삼청/,
    schedule: { type: "monthly", monthOffset: -1, day: 20, time: "06:00", confirmed: true, source: "2027년 1월 공고 기준" } },
  { id: "eungbong", tier: 3, name: "응봉공원 테니스장", district: "성동구", env: "실외", surfaces: ["인조잔디"], lat: 37.557, lng: 127.0218,
    note: "2면 · 매일 오픈 · 평일/주말 페이지 분리", bookingUrl: SEOUL_LIST_URL, seoulMatch: /응봉공원/, schedule: { type: "daysBefore", days: 30, time: "09:00", confirmed: true, source: "매일 오픈 · 이용일 30일 전" } },
  { id: "ttukseom", tier: 3, name: "뚝섬한강공원 테니스장", district: "광진구", env: "실외", surfaces: ["클레이"], lat: 37.529, lng: 127.07,
    note: "4면", bookingUrl: SEOUL_LIST_URL, seoulMatch: /뚝섬/, schedule: { type: "monthly", monthOffset: -1, day: "last", time: "20:00", confirmed: true, source: "2027년 1월 공고 접수 시작 기준" } },
  { id: "children-park", tier: 3, name: "어린이대공원 테니스장", district: "광진구", env: "실외", surfaces: ["카펫잔디"], lat: 37.549, lng: 127.0815,
    note: "알려준 대로 실외·카펫잔디 표시 (시설 안내엔 실내 1·실외 2, 인조잔디)", bookingUrl: SEOUL_LIST_URL, seoulMatch: /어린이대공원/,
    schedule: { type: "monthly", monthOffset: -1, day: 26, time: "10:00", confirmed: true, source: "공고 원문 · 매월 26일" } }
];
