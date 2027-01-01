const SITES = [
      { name: "1. 매헌시민의숲 (네이버예약)", url: "https://booking.naver.com/booking/10/bizes/210031" },
      { name: "2. 용산어린이정원", url: "https://yongsanparkstory.kr/sports_field_reserve?pg_gubun=main&no=6" },
      { name: "3. 서울시 공공서비스예약", url: "https://yeyak.seoul.go.kr/web/search/selectPageListDetailSearchImg.do?code=T100&dCode=T108" },
      { name: "4. 손기정체육공원 테니스장", url: "https://www.e-junggu.or.kr/fmcs/314" },
      { name: "5. 올림픽공원 실내 테니스장", url: "https://www.ksponco.or.kr/online/tennis/resrvtn_aplictn.do" },
      { name: "6. 서울시립대 실내", url: "https://wise.uos.ac.kr/wellness" },
      { name: "7. 신반포스포츠센터", url: "https://sinbanposc.co.kr/ko" }
    ];

    // 코트 목록·직통 링크는 courts-data.js, 링크 선택·상태 계산은 court-logic.js에 있음
    const COURTS = window.COURTS;
    const Logic = window.CourtLogic;

    const KEYS = {
      events: "yeonnam_tennis_events_v1",
      notices: "yeonnam_tennis_notices_v1",
      matches: "yeonnam_tennis_matches_v1",
      drive: "yeonnam_tennis_drive_v1",
      manualStatus: "yeonnam_tennis_manual_status_v1",
      alerts: "yeonnam_tennis_alerts_v1"
    };

    const state = {
      tier: "all",
      env: "all",
      surface: "all",
      date: Logic.ymdOf(new Date()),
      time: "all",
      live: null // 서울시 공식 API 결과 { fetchedAt, items }
    };

    function isSafeUrl(url) {
      if (!url) return false;
      try {
        const parsed = new URL(url);
        return parsed.protocol === "https:" || parsed.protocol === "http:";
      } catch (e) {
        return false;
      }
    }

    function readJson(key, fallback) {
      try {
        const raw = localStorage.getItem(key);
        return raw ? JSON.parse(raw) : fallback;
      } catch (e) {
        return fallback;
      }
    }

    function writeJson(key, value) {
      try {
        localStorage.setItem(key, JSON.stringify(value));
      } catch (e) {}
    }

    const clubState = {
      events: [],
      notices: [],
      driveUrl: "",
      loaded: false,
      failed: false,
      busy: false
    };

    const seoulState = {
      items: [],
      statusFilter: "all",
      keyword: "",
      loadedOnce: false
    };

    function setSyncStatus(text, isError) {
      const el = document.getElementById("clubSyncStatus");
      if (!el) return;
      el.textContent = text;
      el.style.color = isError ? "#b42318" : "var(--court)";
    }

    async function loadClubData() {
      setSyncStatus("불러오는 중...", false);
      clubState.failed = false;
      renderHomeEvents();
      try {
        const res = await fetch("/api/club", { cache: "no-store" });
        const json = await res.json();
        if (!res.ok || !json.ok) throw new Error(json.error || "불러오기 실패");
        clubState.events = json.data.events || [];
        clubState.notices = json.data.notices || [];
        clubState.driveUrl = json.data.driveUrl || "";
        clubState.loaded = true;
        renderHomeEvents();
        renderEvents();
        renderNotices();
        syncDriveUi();
        const t = json.data.updatedAt ? new Date(json.data.updatedAt).toLocaleTimeString("ko-KR") : "방금";
        setSyncStatus("공용 저장소 연결됨 (" + t + ")", false);
      } catch (err) {
        setSyncStatus("연결 오류: 새로고침해 줘", true);
        clubState.failed = true;
        renderHomeEvents();
      }
    }

    async function postClubAction(payload) {
      setSyncStatus("저장 중...", false);
      try {
        const res = await fetch("/api/club", {
          method: "POST",
          headers: { "Content-Type": "application/json" },
          body: JSON.stringify(payload)
        });
        const json = await res.json();
        if (!res.ok || !json.ok) {
          throw new Error(json.error || "저장에 실패했어.");
        }
        clubState.events = json.data.events || [];
        clubState.notices = json.data.notices || [];
        clubState.driveUrl = json.data.driveUrl || "";
        clubState.loaded = true;
        renderHomeEvents();
        renderEvents();
        renderNotices();
        syncDriveUi();
        setSyncStatus("저장 완료! (" + new Date().toLocaleTimeString("ko-KR") + ")", false);
        return true;
      } catch (err) {
        setSyncStatus("저장 실패", true);
        alert(err.message || "공용 저장소에 저장하지 못했어.");
        return false;
      }
    }

    // ---- Tabs ----
    function openTab(name) {
      document.querySelectorAll(".tab-btn").forEach((b) => b.classList.toggle("active", b.dataset.tab === name));
      document.querySelectorAll(".tab-panel").forEach((p) => p.classList.toggle("active", p.id === "tab-" + name));
      if (name === "map") renderMapList(document.getElementById("mapSearchInput").value);
      if (name === "api" && !seoulState.loadedOnce) loadSeoulStatus(false);
      if (name === "courts" && !finder.opened) {
        finder.opened = true;
        loadSlots();
      }
    }

    function setupTabs() {
      document.querySelectorAll(".tab-btn").forEach((btn) => btn.addEventListener("click", () => openTab(btn.dataset.tab)));
    }

    // ---- Weather (Open-Meteo, free & no API key) ----
    function weatherText(code) {
      if (code === 0) return "맑음";
      if (code <= 3) return "구름 조금/흐림";
      if (code === 45 || code === 48) return "안개";
      if (code >= 51 && code <= 67) return "비/이슬비";
      if (code >= 71 && code <= 77) return "눈";
      if (code >= 80 && code <= 82) return "소나기";
      if (code === 85 || code === 86) return "눈 소나기";
      if (code >= 95) return "뇌우";
      return "날씨 정보";
    }

    async function loadWeather() {
      const tempEl = document.getElementById("weatherTemp");
      const descEl = document.getElementById("weatherDesc");
      const hoursEl = document.getElementById("weatherHours");
      tempEl.textContent = "불러오는 중...";
      descEl.textContent = "서울 날씨 확인 중";
      hoursEl.textContent = "";

      const url = "https://api.open-meteo.com/v1/forecast?latitude=37.5665&longitude=126.9780&current=temperature_2m,precipitation,weather_code,wind_speed_10m&hourly=temperature_2m,precipitation_probability&timezone=Asia%2FSeoul&forecast_days=2";

      try {
        const res = await fetch(url);
        if (!res.ok) throw new Error("weather error");
        const data = await res.json();
        const cur = data.current;
        tempEl.textContent = Math.round(cur.temperature_2m) + "°C";
        descEl.textContent = weatherText(cur.weather_code) + " · 강수 " + cur.precipitation + "mm · 바람 " + cur.wind_speed_10m + "km/h";

        const nowKey = new Date(Date.now() + 9 * 3600000).toISOString().slice(0, 13); // 한국 시간 "2027-01-01T23"
        const times = data.hourly.time || [];
        const temps = data.hourly.temperature_2m || [];
        const probs = data.hourly.precipitation_probability || [];
        let shown = 0;
        for (let i = 0; i < times.length && shown < 4; i++) {
          const h = parseInt(times[i].slice(11, 13), 10);
          if (times[i].slice(0, 13) >= nowKey) {
            const chip = document.createElement("div");
            chip.className = "hour-chip";
            const strong = document.createElement("strong");
            strong.textContent = h + "시";
            const info = document.createElement("span");
            info.textContent = Math.round(temps[i]) + "° / 비" + probs[i] + "%";
            chip.appendChild(strong);
            chip.appendChild(info);
            hoursEl.appendChild(chip);
            shown++;
          }
        }
      } catch (e) {
        tempEl.textContent = "연결 확인 필요";
        descEl.textContent = "인터넷이 꺼져 있으면 오른쪽 기상청 링크를 눌러 줘!";
      }
    }

    // ---- Quick Sites & Courts ----
    function renderQuickSites() {
      const container = document.getElementById("quickSites");
      SITES.forEach((site) => {
        const a = document.createElement("a");
        a.className = "site-link";
        a.href = site.url;
        a.target = "_blank";
        a.rel = "noopener noreferrer";
        const span = document.createElement("span");
        span.textContent = site.name;
        const arrow = document.createElement("span");
        arrow.textContent = "↗";
        a.appendChild(span);
        a.appendChild(arrow);
        container.appendChild(a);
      });
    }

    function surfClass(surface) {
      if (surface === "하드") return "surf-hard";
      if (surface === "인조잔디") return "surf-turf";
      if (surface === "클레이") return "surf-clay";
      if (surface === "카펫잔디") return "surf-carpet";
      return "surf-mix";
    }

    const STATUS_STYLE = { "접수중": "open", "예약마감": "closed", "오픈예정": "soon", "일시중지": "closed", "확인필요": "unknown" };
    const STATUS_TEXT = { "확인필요": "확인 필요" };

    function el(tag, className, text) {
      const node = document.createElement(tag);
      if (className) node.className = className;
      if (text !== undefined) node.textContent = text;
      return node;
    }

    function newTabLink(className, href, text) {
      const a = el("a", className, text);
      a.href = href;
      a.target = "_blank";
      a.rel = "noopener noreferrer";
      return a;
    }

    function dateLabel(ymd) {
      const parts = ymd.split("-").map(Number);
      return parts[1] + "/" + parts[2] + "(" + "일월화수목금토"[Logic.dowOf(ymd)] + ")";
    }

    // 직접 갱신한 상태는 코트 + 월 + 평일/주말 단위로 저장
    function manualKey(court) {
      return court.id + "|" + state.date.slice(0, 7) + "|" + Logic.dayTypeOf(state.date);
    }

    function setManualStatus(court, status) {
      const all = readJson(KEYS.manualStatus, {});
      if (status) all[manualKey(court)] = { status, at: new Date().toISOString() };
      else delete all[manualKey(court)];
      writeJson(KEYS.manualStatus, all);
      renderCourts();
    }

    function linkCaption(link, court) {
      const dayText = Logic.dayTypeOf(state.date) === "weekend" ? "주말·공휴일" : "평일";
      if (link.kind === "manual") return dateLabel(state.date) + " " + dayText + " 예약 (직접 입력한 링크) ↗";
      if (link.kind === "exact") {
        const first = link.services[0].label;
        return dateLabel(state.date) + " " + dayText + (first === "예약" ? "" : " " + first) + " 예약하기 ↗";
      }
      if (link.kind === "other") return "다른 기간 공고 페이지 열기 ↗";
      return court.siteLabel || "예약 사이트 열기 ↗";
    }

    function linkNotice(link) {
      const day = dateLabel(state.date);
      if (link.kind === "other") return day + " 공고 주소는 아직 몰라. 버튼은 " + link.other.period.map((d) => d.slice(2).replace(/-/g, ".")).join("~") + " 공고로 연결돼.";
      if (link.kind === "site") return day + " 직통 링크가 아직 없어. courts-data.js 맨 위에 붙여넣으면 바로 연결돼.";
      return "";
    }

    function renderCourts() {
      const list = document.getElementById("courtList");
      const expanded = new Set([...list.querySelectorAll("details[open]")].map((d) => d.dataset.key));
      list.textContent = "";

      const filtered = COURTS.filter((c) => {
        if (state.tier !== "all" && String(c.tier) !== state.tier) return false;
        if (state.env !== "all" && c.env !== state.env) return false;
        if (state.surface !== "all" && !c.surfaces.includes(state.surface)) return false;
        return true;
      }).sort((a, b) => a.tier - b.tier || Logic.distanceKm(a) - Logic.distanceKm(b));

      if (filtered.length === 0) {
        list.appendChild(el("p", "empty-msg", "선택한 조건에 맞는 코트가 없어. 필터를 '전체'로 눌러 봐!"));
        return;
      }

      const manualAll = readJson(KEYS.manualStatus, {});
      const now = new Date();

      filtered.forEach((court) => {
        const link = Logic.resolveLink(court, state.date, state.time, state.live);
        const status = Logic.getStatus(court, state.date, link, state.live, manualAll[manualKey(court)], now);

        const card = el("div", "court-item court-clickable");
        card.addEventListener("click", (e) => {
          if (e.target.closest("a, button, select, summary, details, label")) return;
          window.open(link.url, "_blank", "noopener");
        });

        const top = el("div");
        const head = el("div", "court-top");
        head.appendChild(el("p", "court-name", court.name));
        const badge = el("span", "status-badge status-" + STATUS_STYLE[status.status] + (status.guess ? " status-guess" : ""),
          (STATUS_TEXT[status.status] || status.status) + (status.guess ? " (추정)" : ""));
        head.appendChild(badge);

        const tags = el("div", "tag-row");
        tags.appendChild(el("span", "pill tier-" + court.tier, court.tier + "순위"));
        tags.appendChild(el("span", "pill " + (court.env === "실내" ? "env-in" : "env-out"), court.env));
        court.surfaces.forEach((sf) => tags.appendChild(el("span", "pill " + surfClass(sf), sf)));

        top.appendChild(head);
        top.appendChild(tags);
        top.appendChild(el("p", "status-detail", status.detail));
        top.appendChild(el("p", "court-note", court.district + " · 직선 약 " + Logic.distanceKm(court) + "km · " + court.note));
        const notice = linkNotice(link);
        if (notice) top.appendChild(el("p", "link-notice", notice));

        const bottom = el("div", "court-actions");
        const btnRow = el("div", "court-btn-row");
        const go = newTabLink("court-go", link.url, linkCaption(link, court));
        if (link.kind === "exact") go.title = link.services[0].name;
        btnRow.appendChild(go);
        btnRow.appendChild(newTabLink("btn-secondary court-map", getNaverMapUrl(court), "지도 ↗"));
        bottom.appendChild(btnRow);

        if (link.services.length > 1) {
          const box = el("details", "court-options");
          box.dataset.key = court.id;
          box.open = expanded.has(court.id);
          box.appendChild(el("summary", "", "코트·시간별 바로가기 " + link.services.length + "개"));
          const chips = el("div", "option-row");
          link.services.forEach((s) => {
            const chip = newTabLink("option-chip option-" + STATUS_STYLE[s.status], s.url, s.label);
            chip.title = s.name + " · " + s.status;
            if (s.status !== "접수중") chip.appendChild(el("small", "", " " + (STATUS_TEXT[s.status] || s.status)));
            chips.appendChild(chip);
          });
          box.appendChild(chips);
          bottom.appendChild(box);
        }

        if (status.source !== "live") {
          const label = el("label", "manual-status", "상태 직접 갱신 ");
          const select = el("select");
          const saved = manualAll[manualKey(court)];
          [["", saved ? "자동으로 되돌리기" : "선택"], ["접수중", "접수중"], ["예약마감", "예약마감"], ["오픈예정", "오픈예정"]].forEach(([value, text]) => {
            const opt = el("option", "", text);
            opt.value = value;
            select.appendChild(opt);
          });
          select.value = saved ? saved.status : "";
          select.addEventListener("change", () => setManualStatus(court, select.value));
          label.appendChild(select);
          bottom.appendChild(label);
        }

        card.appendChild(top);
        card.appendChild(bottom);
        list.appendChild(card);
      });
    }

    // ---- 홈 ----
    const home = { next: null, day: "", stamp: "" };

    function setText(id, text) {
      const node = document.getElementById(id);
      if (node.textContent !== text) node.textContent = text;
    }

    function actionButton(className, text, onClick) {
      const b = el("button", className, text);
      b.type = "button";
      b.addEventListener("click", onClick);
      return b;
    }

    function waitText(ms) {
      const min = Math.floor(ms / 60000), hour = Math.floor(min / 60), day = Math.floor(hour / 24);
      if (day) return day + "일" + (hour % 24 ? " " + (hour % 24) + "시간" : "");
      if (hour) return hour + "시간" + (min % 60 ? " " + (min % 60) + "분" : "");
      return min + "분";
    }

    // 시계가 부를 때마다 실행됨. 초가 바뀔 때만 화면을 고침
    function updateHomeBar(now) {
      const stamp = new Date(now.getTime() + 9 * 3600000).toISOString().slice(0, 19); // 한국 시간
      if (stamp === home.stamp) return;
      home.stamp = stamp;
      const ymd = stamp.slice(0, 10);
      const [, m, d] = ymd.split("-").map(Number);
      setText("homeClock", stamp.slice(11));
      setText("homeDate", m + "월 " + d + "일 " + "일월화수목금토"[Logic.dowOf(ymd)] + "요일");

      const first = home.next && home.next.upcoming[0];
      if (!home.next || ymd !== home.day || (first && first.at <= now)) {
        const newDay = home.day && ymd !== home.day;
        home.day = ymd;
        home.next = Logic.nextOpenings(COURTS, now);
        renderHomeOpenings();
        if (newDay) renderHomeEvents();
      }
      const next = home.next.upcoming[0];
      if (!next) {
        setText("homeNextLeft", "예정된 접수가 없어");
        setText("homeNextInfo", "");
        return;
      }
      const left = next.at - now;
      setText("homeNextLeft", left < 60000 ? "다음 접수 곧 시작" : "다음 접수까지 " + waitText(left));
      const names = next.items.length > 2
        ? Logic.shortName(next.items[0].court) + " 외 " + (next.items.length - 1) + "곳"
        : next.items.map((i) => Logic.shortName(i.court)).join(", ");
      setText("homeNextInfo", names + " · " + Logic.formatKst(next.at) + (next.items.some((i) => i.guess) ? " 추정" : ""));
    }

    function openingRow(when, items, text) {
      const row = el("div", "opening-row");
      row.appendChild(el("strong", "opening-when", when));
      const links = el("div", "opening-links");
      items.forEach((item) => {
        if (!isSafeUrl(item.court.bookingUrl)) return;
        const a = newTabLink("option-chip", item.court.bookingUrl, text(item.court));
        if (item.guess) a.appendChild(el("small", "", "추정"));
        links.appendChild(a);
      });
      row.appendChild(links);
      return row;
    }

    function renderHomeOpenings() {
      const box = document.getElementById("homeOpenings");
      box.textContent = "";
      home.next.upcoming.slice(0, 3).forEach((g) => {
        box.appendChild(openingRow(Logic.formatKst(g.at), g.items, (c) => Logic.shortName(c) + " ↗"));
      });
      if (home.next.daily.length) {
        const row = openingRow("매일", home.next.daily, (c) => Logic.shortName(c) + " " + c.schedule.time + " · " + c.schedule.days + "일 뒤 ↗");
        row.classList.add("opening-daily");
        box.appendChild(row);
      }
    }

    // 시간은 직접 적은 글자라 "9:00", "오후 7시"도 순서를 맞춤
    function eventMinutes(text) {
      const m = String(text || "").match(/(\d{1,2})(?:\s*[:시]\s*(\d{1,2}))?/);
      if (!m) return 24 * 60;
      const pm = /오후|저녁|밤/.test(text) && Number(m[1]) < 12;
      return (Number(m[1]) + (pm ? 12 : 0)) * 60 + Number(m[2] || 0);
    }

    function renderHomeEvents() {
      const box = document.getElementById("homeEvents");
      box.textContent = "";
      if (!clubState.loaded) {
        box.appendChild(el("p", "empty-msg", clubState.failed ? "일정을 못 불러왔어." : "일정을 불러오는 중..."));
        if (clubState.failed) box.appendChild(actionButton("btn-secondary tall-btn", "다시 시도", loadClubData));
        return;
      }
      const today = Logic.ymdOf(new Date());
      const events = clubState.events
        .filter((ev) => /^\d{4}-\d{2}-\d{2}$/.test(ev.date) && ev.date >= today)
        .sort((a, b) => a.date.localeCompare(b.date) || eventMinutes(a.time) - eventMinutes(b.time))
        .slice(0, 3);
      if (!events.length) {
        box.appendChild(el("p", "empty-msg", "다가오는 일정이 없어."));
        box.appendChild(actionButton("btn-secondary tall-btn", "일정 만들기", () => {
          openTab("schedule");
          const title = document.getElementById("evTitle");
          title.scrollIntoView({ block: "center" });
          title.focus();
        }));
        return;
      }
      events.forEach((ev) => {
        const row = actionButton("home-event", "", () => showEvent(ev.id));
        row.appendChild(el("strong", "home-event-date", dateLabel(ev.date)));
        const body = el("span", "home-event-body");
        body.appendChild(el("span", "home-event-title", ev.title));
        const meta = el("span", "item-meta home-event-meta");
        meta.appendChild(el("span", "", ev.time));
        meta.appendChild(el("span", "", ev.place));
        body.appendChild(meta);
        row.appendChild(body);
        const going = (ev.rsvps || []).filter((r) => r.status === "참석").length;
        const cap = (String(ev.cap || "").match(/\d+/) || [])[0];
        row.appendChild(el("span", "name-chip", "참석 " + going + (cap ? "/" + cap : "") + "명"));
        box.appendChild(row);
      });
    }

    function showEvent(id) {
      openTab("schedule");
      const card = [...document.querySelectorAll("#eventList .item-card")].find((c) => c.dataset.id === id);
      if (!card) return;
      card.scrollIntoView({ block: "center" });
      card.classList.add("item-focus");
      setTimeout(() => card.classList.remove("item-focus"), 2000);
    }

    // ---- 빈자리 찾기 ----
    const STALE_MS = 15 * 60000;
    const POLL_MS = 20000;
    const POLL_MAX = 6;
    const CARDS_FIRST = 6; // 처음에 보이는 코트 카드 수 (아래 기존 내용이 너무 밀리지 않게)
    const DAYS_FIRST = 7; // 처음에 보이는 날짜 줄 수
    const MAX_DAYS_AHEAD = 90;
    const DOW_ORDER = [1, 2, 3, 4, 5, 6, 0];
    const DISTRICTS = [...new Set(COURTS.map((c) => c.district))].sort(); // 가나다순

    // 앱과 같은 형식. 나중에 서버에 그대로 저장함
    const defaultQuery = () => ({ dateMode: "weekend", dows: [6], date: null, timeMode: "all", hour: 19, env: "all", districts: [], courts: [] });

    const finder = {
      query: defaultQuery(),
      filter: null, // 위쪽 조건 고르기
      data: null, // /api/slots 응답
      opened: false,
      loading: false,
      failed: false,
      notReady: false, // 서버에 인증키가 없음
      polls: 0,
      timer: null,
      openSlots: new Set(), // 펼쳐 둔 시간 버튼
      openDays: new Map(), // 직접 펼치거나 접은 날짜
      allCards: new Set(), // 코트를 모두 펼친 날짜
      allDays: new Set() // 날짜를 모두 펼친 묶음
    };

    const isStale = () => !!finder.data && Date.now() - new Date(finder.data.fetchedAt) > STALE_MS;
    const courtById = (id) => COURTS.find((c) => c.id === id);
    const matchedCourts = (query) => COURTS.filter((c) => Logic.courtFits(query, c));

    async function loadSlots() {
      if (finder.loading) return;
      clearTimeout(finder.timer);
      finder.loading = true;
      renderFinderStatus();
      try {
        // 브라우저에 남은 응답을 그냥 쓰지 않게 함
        const res = await fetch("/api/slots", { cache: "no-cache" });
        const data = await res.json();
        if (!res.ok || !data.ok) throw new Error(data.error || "API 오류");
        finder.failed = false;
        finder.notReady = data.mode !== "live";
        finder.data = finder.notReady ? null : data;
      } catch (err) {
        finder.failed = true;
      }
      finder.loading = false;
      if (finder.data && !isStale()) finder.polls = 0;
      planPoll();
      renderFinder(); // 같은 데이터여도 그사이 시작한 자리를 빼야 함
    }

    // 데이터가 오래되면 20초마다 최대 6번 다시 받음
    function planPoll() {
      clearTimeout(finder.timer);
      if (!finder.data || (isStale() && finder.polls >= POLL_MAX)) return;
      const fresh = STALE_MS - (Date.now() - new Date(finder.data.fetchedAt)) + 1000;
      finder.timer = setTimeout(pollSlots, Math.max(POLL_MS, fresh));
    }

    function pollSlots() {
      const visible = !document.hidden && document.getElementById("tab-courts").classList.contains("active");
      if (!visible || !isStale()) { planPoll(); return; }
      finder.polls++;
      loadSlots();
    }

    function refreshSlots() {
      finder.polls = 0;
      loadSlots();
    }

    function renderFinderStatus() {
      const { data } = finder;
      const box = document.getElementById("finderNotice");
      let text = "", retry = false;
      if (finder.loading && !data) text = "서울시 빈자리를 모으는 중... 처음에는 1분쯤 걸릴 수 있어.";
      else if (finder.loading) text = "새 데이터를 받는 중이야.";
      else if (finder.failed) {
        text = "빈자리를 못 불러왔어." + (data ? " 전에 받은 결과를 보여 주고 있어." : "");
        retry = true;
      } else if (finder.notReady) text = "빈자리 데이터를 아직 받을 수 없어. 서버에 서울시 인증키를 넣으면 보여.";
      else if (isStale()) {
        text = finder.polls < POLL_MAX ? "새 데이터를 받는 중이야."
          : "지금은 " + Logic.formatKst(new Date(data.fetchedAt)) + " 데이터까지만 있어. 예약 페이지에서 다시 확인해 줘.";
      }
      if (box.textContent !== text + (retry ? "다시 시도" : "")) {
        box.textContent = text;
        if (retry) box.appendChild(actionButton("btn-secondary tall-btn", "다시 시도", refreshSlots));
      }
      document.getElementById("finderRefresh").disabled = finder.loading;
      setText("finderAsOf", data ? Logic.formatKst(new Date(data.fetchedAt)) + " 기준" : "");
    }

    // ---- 빈자리 조건 (검색과 알림 조건 만들기가 같이 씀) ----
    const countText = (entries) => entries.length.toLocaleString("ko-KR") + "자리 · " + new Set(entries.map((e) => e.service.court)).size + "곳";
    const hasNoSlots = (court) => !!finder.data && !finder.data.covered.includes(court.id);

    // getQuery는 지금 조건을 주고, change는 바뀐 값만 받음. 한 번 만든 단추를 계속 써서 초점과 펼친 줄이 유지됨
    function makeFilter(getQuery, change) {
      const node = el("div", "finder-filter");
      const marks = []; // [단추, 켜졌는지 확인하는 함수]
      const mark = (b, test) => marks.push([b, test]);

      const addRow = (label, className) => {
        const row = el("div", "filter-row" + (className ? " " + className : ""));
        row.setAttribute("role", "group");
        row.setAttribute("aria-label", label);
        if (!className) row.appendChild(el("span", "filter-label", label));
        node.appendChild(row);
        return row;
      };
      const addChoices = (row, key, list, next) => list.forEach(([value, text]) => {
        const b = actionButton("filter-btn", text, () => next(value));
        mark(b, (q) => q[key] === value);
        row.appendChild(b);
      });
      const addFold = (className) => {
        const fold = el("details", "finder-fold");
        const title = el("summary");
        const list = el("div", className);
        fold.appendChild(title);
        fold.appendChild(list);
        node.appendChild(fold);
        return { fold, title, list };
      };
      // 실내외나 지역이 바뀌면 맞지 않는 코트는 선택에서 뺌
      const changePlace = (patch) => {
        const q = { ...getQuery(), ...patch, courts: [] };
        change({ ...patch, courts: getQuery().courts.filter((id) => COURTS.some((c) => c.id === id && Logic.courtFits(q, c))) });
      };

      // 날짜
      const dates = addRow("날짜");
      addChoices(dates, "dateMode", [["weekend", "주말·공휴일"], ["weekday", "주중"], ["dow", "요일"], ["date", "날짜 선택"]], (dateMode) => {
        const today = Logic.ymdOf(new Date());
        const old = getQuery().date;
        change(dateMode === "date" ? { dateMode, date: old && old >= today ? old : today } : { dateMode });
      });
      const day = el("input");
      day.type = "date";
      day.setAttribute("aria-label", "빈자리를 찾을 날짜");
      day.addEventListener("change", () => {
        if (!day.value) return; // 아직 다 적지 않음
        day.value = day.value < day.min ? day.min : day.value > day.max ? day.max : day.value;
        change({ date: day.value });
      });
      day.addEventListener("blur", () => { day.value = getQuery().date || ""; });
      dates.appendChild(day);

      const dows = addRow("요일", "finder-dows");
      DOW_ORDER.forEach((d) => {
        const b = actionButton("filter-btn", "일월화수목금토"[d], () => {
          const old = getQuery().dows;
          const next = old.includes(d) ? old.filter((x) => x !== d) : [...old, d].sort();
          if (next.length) change({ dows: next }); // 하나는 남김
        });
        mark(b, (q) => q.dows.includes(d));
        dows.appendChild(b);
      });

      // 시간
      const times = addRow("시간");
      addChoices(times, "timeMode", [["all", "전체"], ["day", "주간"], ["night", "야간"], ["hour", "시간 선택"]], (timeMode) => change({ timeMode }));
      const hour = el("select");
      hour.setAttribute("aria-label", "빈자리를 찾을 시각");
      for (let h = 6; h <= 21; h++) {
        const opt = el("option", "", h + "시");
        opt.value = h;
        hour.appendChild(opt);
      }
      hour.addEventListener("change", () => change({ hour: Number(hour.value) }));
      times.appendChild(hour);

      // 공간
      addChoices(addRow("공간"), "env", [["all", "전체"], ["실내", "실내"], ["실외", "실외"]], (env) => changePlace({ env }));

      // 지역
      const area = addFold("finder-districts");
      const allAreas = actionButton("filter-btn district-btn district-all", "지역 전체", () => changePlace({ districts: [] }));
      mark(allAreas, (q) => !q.districts.length);
      area.list.appendChild(allAreas);
      const areas = DISTRICTS.map((name) => {
        const b = actionButton("filter-btn district-btn", "", () => {
          const old = getQuery().districts;
          changePlace({ districts: old.includes(name) ? old.filter((x) => x !== name) : [...old, name].sort() });
        });
        b.appendChild(el("span", "", name));
        const note = b.appendChild(el("small"));
        mark(b, (q) => q.districts.includes(name));
        area.list.appendChild(b);
        return { name, b, note };
      });

      // 코트
      const place = addFold("finder-courts");
      const courts = COURTS.map((court) => {
        const label = el("label", "finder-court");
        const check = el("input");
        check.type = "checkbox";
        check.addEventListener("change", () => {
          const on = new Set(getQuery().courts);
          if (check.checked) on.add(court.id);
          else on.delete(court.id);
          change({ courts: COURTS.map((c) => c.id).filter((id) => on.has(id)) });
        });
        const name = el("span", "", Logic.shortName(court));
        const none = name.appendChild(el("small", "", " 빈자리 정보 없음"));
        label.appendChild(check);
        label.appendChild(name);
        place.list.appendChild(label);
        return { court, label, check, none };
      });
      place.fold.appendChild(actionButton("btn-secondary", "전체로 되돌리기", () => change({ courts: [] })));

      const setNote = (small, text) => { if (small.textContent !== text) small.textContent = text; };

      function sync() {
        const q = getQuery();
        const focused = document.activeElement;
        marks.forEach(([b, test]) => {
          b.classList.toggle("active", test(q));
          b.setAttribute("aria-pressed", test(q));
        });
        dows.hidden = q.dateMode !== "dow";
        day.hidden = q.dateMode !== "date";
        day.min = Logic.ymdOf(new Date());
        day.max = Logic.ymdOf(new Date(Date.now() + MAX_DAYS_AHEAD * 86400000));
        if (focused !== day) day.value = q.date || "";
        hour.hidden = q.timeMode !== "hour";
        hour.value = String(q.hour);

        const anyPlace = { ...q, districts: [], courts: [] };
        const inEnv = COURTS.filter((c) => Logic.courtFits(anyPlace, c));
        const slots = finder.data ? groupBy(Logic.findSlots(finder.data, anyPlace, new Date()), (e) => courtById(e.service.court).district) : null;
        areas.forEach(({ name, b, note }) => {
          const mine = inEnv.filter((c) => c.district === name);
          b.hidden = !mine.length && !q.districts.includes(name);
          const found = slots && slots.get(name);
          setNote(note, !slots ? "" : found ? countText(found) : mine.length && mine.every(hasNoSlots) ? "빈자리 정보 없음" : "빈자리 없음");
        });
        setNote(area.title, !q.districts.length ? "지역 전체" : q.districts.length === 1 ? q.districts[0] : "지역 " + q.districts.length + "개");

        courts.forEach(({ court, label, check, none }) => {
          label.hidden = !Logic.courtFits({ ...q, courts: [] }, court);
          check.checked = q.courts.includes(court.id);
          none.hidden = !hasNoSlots(court);
        });
        const picked = COURTS.filter((c) => q.courts.includes(c.id));
        setNote(place.title, !picked.length ? "코트 전체" : picked.length === 1 ? Logic.shortName(picked[0]) : "코트 " + picked.length + "곳");

        // 누른 지역이 목록에서 사라지면 초점을 그 줄 제목으로 옮김
        if (area.list.contains(focused) && focused.hidden) area.title.focus({ preventScroll: true });
      }
      return { node, sync };
    }

    function changeQuery(change) {
      finder.query = { ...finder.query, ...change };
      finder.openSlots.clear();
      finder.openDays.clear();
      finder.allCards.clear();
      finder.allDays.clear();
      setText("finderSaveMsg", "");
      renderFinder();
    }

    // ---- 빈자리 결과 ----
    const serviceLink = (entry) => window.SEOUL_LINK_BASE + encodeURIComponent(entry.service.id);

    function groupBy(list, keyOf) {
      const map = new Map();
      list.forEach((x) => {
        const key = keyOf(x);
        if (!map.has(key)) map.set(key, []);
        map.get(key).push(x);
      });
      return map;
    }

    function slotCard(court, entries, scope) {
      const card = el("div", "court-item slot-card");
      const head = el("div");
      head.appendChild(el("p", "court-name", court.name));
      head.appendChild(el("p", "court-note", [court.district, court.env, court.surfaces.join("·")].join(" · ")));
      card.appendChild(head);
      const row = el("div", "option-row");
      card.appendChild(row);
      groupBy(entries, (e) => e.from + "|" + e.to).forEach((same, time) => {
        const left = same.reduce((sum, e) => sum + e.left, 0);
        const text = Logic.slotLabel(same[0].from, same[0].to) + (left > 1 ? " · " + left + "면" : "");
        if (same.length === 1) {
          const a = newTabLink("option-chip", serviceLink(same[0]), text + " ↗");
          a.title = same[0].service.name;
          row.appendChild(a);
          return;
        }
        // 공고가 여러 개면 누를 때 목록을 펼침
        const key = [scope, same[0].date, court.id, time].join("|");
        const list = el("div", "slot-links");
        same.forEach((e) => {
          const parts = [e.service.unit || e.service.name];
          if (e.left > 1) parts.push(e.left + "면");
          if (e.service.fee) parts.push(e.service.fee.toLocaleString("ko-KR") + "원");
          const a = newTabLink("option-chip", serviceLink(e), parts.join(" · ") + " ↗");
          a.title = e.service.name;
          list.appendChild(a);
        });
        const show = () => {
          const open = finder.openSlots.has(key);
          list.hidden = !open;
          btn.classList.toggle("active", open);
          btn.setAttribute("aria-expanded", open);
        };
        const btn = actionButton("option-chip slot-more", text, () => {
          if (!finder.openSlots.delete(key)) finder.openSlots.add(key);
          show();
        });
        show();
        row.appendChild(btn);
        row.appendChild(list);
      });
      return card;
    }

    // 처음에 펼칠 날짜: 첫 날짜는 항상, 다음부터는 카드 수를 더해 6개 이하인 동안만
    function firstOpenDays(days) {
      const open = new Set();
      let cards = 0;
      for (const { date, courts } of days) {
        cards += courts.size;
        if (open.size && cards > CARDS_FIRST) break;
        open.add(date);
      }
      return open;
    }

    // 날짜 줄 → (펼치면) 코트 카드 → 시간 버튼. 펼치고 접은 것은 finder에 기억해서 다시 그려도 유지됨
    function renderSlotDays(parent, entries, scope) {
      const box = parent.appendChild(el("div"));
      const days = [...groupBy(entries, (e) => e.date)].map(([date, list]) => ({ date, list, courts: groupBy(list, (e) => e.service.court) }));
      const firstOpen = firstOpenDays(days);

      function dayBlock({ date, list, courts }) {
        const key = scope + "|" + date;
        const block = el("div", "slot-day");
        const title = block.appendChild(el("h3"));
        const body = block.appendChild(el("div"));
        const isOpen = () => (finder.openDays.has(key) ? finder.openDays.get(key) : firstOpen.has(date));

        const drawBody = () => {
          body.textContent = "";
          body.hidden = !isOpen();
          btn.setAttribute("aria-expanded", isOpen());
          if (!isOpen()) return;
          const grid = body.appendChild(el("div", "court-list"));
          const cards = [...courts];
          const limit = finder.allCards.has(key) ? cards.length : CARDS_FIRST;
          cards.slice(0, limit).forEach(([id, same]) => grid.appendChild(slotCard(courtById(id), same, scope)));
          if (cards.length <= limit) return;
          body.appendChild(actionButton("btn-secondary slot-next", "코트 " + (cards.length - limit) + "곳 더 보기", () => {
            finder.allCards.add(key);
            drawBody();
            body.querySelectorAll(".slot-card")[limit].querySelector("a, button").focus({ preventScroll: true });
          }));
        };
        const btn = actionButton("slot-day-btn", "", () => {
          finder.openDays.set(key, !isOpen());
          drawBody();
        });
        btn.appendChild(el("span", "", dateLabel(date) + (Logic.isHoliday(date) ? " 공휴일" : "")));
        btn.appendChild(el("small", "", countText(list)));
        title.appendChild(btn);
        drawBody();
        return block;
      }

      const limit = finder.allDays.has(scope) ? days.length : DAYS_FIRST;
      days.slice(0, limit).forEach((d) => box.appendChild(dayBlock(d)));
      if (days.length <= limit) return;
      const more = actionButton("btn-secondary slot-next", "날짜 " + (days.length - limit) + "일 더 보기", () => {
        finder.allDays.add(scope);
        const blocks = days.slice(limit).map(dayBlock);
        more.replaceWith(...blocks);
        blocks[0].querySelector("button").focus({ preventScroll: true });
      });
      box.appendChild(more);
    }

    function courtLinks(courts) {
      const row = el("div", "option-row");
      courts.forEach((c) => {
        if (isSafeUrl(c.bookingUrl)) row.appendChild(newTabLink("option-chip", c.bookingUrl, Logic.shortName(c) + " ↗"));
      });
      return row;
    }

    // 접힌 묶음: 펼칠 때만 안을 그림
    function renderFold(id, title, count, draw) {
      const fold = document.getElementById(id);
      const body = fold.querySelector("div");
      fold.hidden = !count;
      fold.querySelector("summary").textContent = title;
      body.textContent = "";
      fold.ontoggle = () => {
        if (fold.open && !body.childNodes.length) draw(body);
      };
      fold.ontoggle();
    }

    function renderFinder() {
      renderFinderStatus();
      finder.filter.sync();
      refreshAlerts();
      const { data, query } = finder;
      const box = document.getElementById("finderResults");
      box.textContent = "";
      if (!data) {
        setText("finderCount", "");
        ["finderPaused", "finderCheck", "finderNoData"].forEach((id) => { document.getElementById(id).hidden = true; });
        return;
      }

      const now = new Date();
      const open = Logic.findSlots(data, query, now);
      const courts = matchedCourts(query);
      setText("finderCount", "예약 가능 " + countText(open));
      if (!open.length) {
        box.appendChild(el("p", "empty-msg", !courts.length ? "조건에 맞는 코트가 없어. 지역이나 실내·실외를 바꿔 봐."
          : courts.every(hasNoSlots) ? "이 코트는 빈자리 정보가 없어. 아래에서 예약 사이트를 열어 봐."
          : "조건에 맞는 빈자리가 없어. 날짜나 시간을 바꿔 봐!"));
      }
      renderSlotDays(box, open, "open");

      const paused = Logic.findSlots(data, query, now, "paused");
      renderFold("finderPaused", "예약이 잠시 멈춘 자리 " + paused.length, paused.length, (body) => renderSlotDays(body, paused, "paused"));

      const check = Logic.findSlots(data, query, now, "check");
      const checkCourts = courts.filter((c) => data.checkCourts.includes(c.id));
      const checkCount = check.length + checkCourts.length;
      renderFold("finderCheck", "확인이 필요한 자리 " + checkCount, checkCount, (body) => {
        if (checkCourts.length) {
          body.appendChild(el("p", "home-help", "공고는 마감인데 빈자리 데이터에는 남아 있어. 예약 사이트에서 확인해 줘."));
          body.appendChild(courtLinks(checkCourts));
        }
        if (check.length) {
          body.appendChild(el("p", "home-help", "공고를 찾지 못한 자리야. 예약 페이지에서 확인해 줘."));
          renderSlotDays(body, check, "check");
        }
      });

      const noData = courts.filter(hasNoSlots);
      renderFold("finderNoData", "빈자리 정보가 없는 코트 " + noData.length + "곳", noData.length, (body) => body.appendChild(courtLinks(noData)));
    }

    // ---- 내 알림 조건 (이 브라우저에만 저장) ----
    const alertView = {
      rows: [], // 그려 둔 줄 { query, count }
      edit: null // 펼쳐 둔 조건 만들기. 한 번에 하나만 { id(새로 만들면 null), query, node, refresh }
    };

    function isQuery(q) {
      return !!q && ["weekend", "weekday", "dow", "date"].includes(q.dateMode) && ["all", "day", "night", "hour"].includes(q.timeMode) &&
        Array.isArray(q.dows) && Array.isArray(q.courts) && Number.isInteger(q.hour) &&
        (q.dateMode !== "date" || /^\d{4}-\d{2}-\d{2}$/.test(q.date)) && (q.dateMode !== "dow" || q.dows.length > 0);
    }

    // 예전에 저장한 조건에는 env와 districts가 없음
    function fillQuery(q) {
      return { ...q, env: ["실내", "실외"].includes(q.env) ? q.env : "all", districts: Array.isArray(q.districts) ? q.districts : [] };
    }

    function readAlerts() {
      const list = readJson(KEYS.alerts, []);
      return Array.isArray(list) ? list.filter((a) => a && isQuery(a.query)).map((a) => ({ ...a, query: fillQuery(a.query) })) : [];
    }

    // 결과에 영향을 주는 값만 비교
    function queryKey(q) {
      const date = q.dateMode === "dow" ? q.dows.slice().sort() : q.dateMode === "date" ? q.date : "";
      return JSON.stringify([q.dateMode, date, q.timeMode, q.timeMode === "hour" ? q.hour : "", q.env, q.districts.slice().sort(), q.courts.slice().sort()]);
    }

    // 저장할 수 없으면 이유를, 저장할 수 있으면 ""를 돌려줌
    function alertProblem(query, id) {
      const courts = matchedCourts(query);
      if (!courts.length) return "조건에 맞는 코트가 없어서 저장하지 않았어.";
      if (courts.every(hasNoSlots)) return "빈자리 정보가 없는 코트라 알림을 보낼 수 없어.";
      const key = queryKey(query);
      return readAlerts().some((a) => a.id !== id && queryKey(a.query) === key) ? "이미 저장한 조건이야." : "";
    }

    // id가 있으면 고치고, 없으면 새로 더함
    function saveAlert(query, id) {
      const problem = alertProblem(query, id);
      if (problem) return { ok: false, text: problem };
      const list = readAlerts();
      if (list.some((a) => a.id === id)) {
        writeJson(KEYS.alerts, list.map((a) => (a.id === id ? { ...a, query } : a)));
      } else {
        id = Date.now().toString(36) + Math.random().toString(36).slice(2, 8);
        writeJson(KEYS.alerts, [...list, { id, query, enabled: true }]);
      }
      const saved = readAlerts();
      const ok = saved.some((a) => a.id === id && queryKey(a.query) === queryKey(query));
      return { ok, text: ok ? "알림 조건을 저장했어. 모두 " + saved.length + "개야." : "이 브라우저에는 저장할 수 없어." };
    }

    function openAlertEditor(id, query) {
      const edit = { id, query, node: el("div", "alert-editor") };
      const filter = makeFilter(() => edit.query, (change) => {
        edit.query = { ...edit.query, ...change };
        msg.textContent = "";
        edit.refresh();
      });
      const count = el("p", "alert-count");
      const note = el("p", "home-help");
      const msg = el("span", "alert-msg");
      msg.setAttribute("role", "status");
      edit.refresh = () => {
        filter.sync();
        count.textContent = finder.data ? "지금 맞는 자리 " + countText(Logic.findSlots(finder.data, edit.query, new Date())) : "";
        const courts = matchedCourts(edit.query);
        const missing = courts.filter(hasNoSlots).length;
        note.textContent = missing && missing < courts.length ? "빈자리 정보가 없는 " + missing + "곳은 알림에서 빠져." : "";
        note.hidden = !note.textContent;
      };
      const buttons = el("div", "alert-actions");
      buttons.appendChild(actionButton("btn-primary tall-btn", "저장", () => {
        const result = saveAlert(edit.query, id);
        if (result.ok) closeAlertEditor(result.text);
        else msg.textContent = result.text;
      }));
      buttons.appendChild(actionButton("btn-secondary", "취소", () => closeAlertEditor("")));
      buttons.appendChild(msg);
      edit.node.appendChild(el("h4", "", id ? "알림 조건 수정" : "알림 조건 만들기"));
      [filter.node, count, note, buttons].forEach((n) => edit.node.appendChild(n));
      alertView.edit = edit;
      setText("finderAlertMsg", "");
      renderAlerts();
      edit.node.scrollIntoView({ block: "nearest" });
      edit.node.querySelector("button").focus({ preventScroll: true });
    }

    function closeAlertEditor(text) {
      const { id } = alertView.edit;
      alertView.edit = null;
      setText("finderAlertMsg", text);
      renderAlerts();
      const row = id && [...document.querySelectorAll("#finderAlertList .alert-row")].find((r) => r.dataset.id === id);
      const back = row ? row.querySelector(".alert-edit") : document.getElementById("finderAlertAdd");
      back.focus({ preventScroll: true });
      back.scrollIntoView({ block: "nearest" });
    }

    // 자리 수만 고침. 줄을 다시 만들지 않아서 만들고 있는 조건의 초점이 유지됨
    function refreshAlerts() {
      const now = new Date();
      alertView.rows.forEach(({ query, count }) => {
        count.textContent = finder.data ? "지금 " + Logic.findSlots(finder.data, query, now).length.toLocaleString("ko-KR") + "자리" : "";
      });
      if (alertView.edit) alertView.edit.refresh();
    }

    function renderAlerts() {
      const { edit } = alertView;
      const box = document.getElementById("finderAlertList");
      box.textContent = "";
      alertView.rows = readAlerts().map((a) => {
        const row = el("div", "alert-row");
        row.dataset.id = a.id;
        const label = el("label", "alert-main");
        const check = el("input");
        check.type = "checkbox";
        check.checked = a.enabled !== false;
        check.addEventListener("change", () => {
          writeJson(KEYS.alerts, readAlerts().map((x) => (x.id === a.id ? { ...x, enabled: check.checked } : x)));
        });
        const text = el("span", "alert-text");
        text.appendChild(el("strong", "", Logic.queryText(a.query)));
        const count = text.appendChild(el("span"));
        label.appendChild(check);
        label.appendChild(text);
        row.appendChild(label);

        const buttons = el("div", "alert-actions");
        buttons.appendChild(actionButton("btn-secondary", "보기", () => {
          changeQuery(a.query);
          document.getElementById("finder").scrollIntoView({ block: "start" });
        }));
        buttons.appendChild(actionButton("btn-secondary alert-edit", "수정", () => openAlertEditor(a.id, a.query)));
        buttons.appendChild(actionButton("btn-danger tall-btn", "삭제", () => {
          writeJson(KEYS.alerts, readAlerts().filter((x) => x.id !== a.id));
          if (alertView.edit && alertView.edit.id === a.id) alertView.edit = null;
          setText("finderSaveMsg", "");
          setText("finderAlertMsg", "");
          renderAlerts();
        }));
        row.appendChild(buttons);
        box.appendChild(row);
        if (edit && edit.id === a.id) box.appendChild(edit.node);
        return { query: a.query, count };
      });
      if (edit && !edit.node.isConnected) box.appendChild(edit.node);
      document.getElementById("finderAlertAdd").hidden = !!edit && !edit.id;
      refreshAlerts();
    }

    function setupFinder() {
      finder.filter = makeFilter(() => finder.query, changeQuery);
      document.getElementById("finderFilter").appendChild(finder.filter.node);
      document.getElementById("finderRefresh").addEventListener("click", refreshSlots);
      document.getElementById("finderSave").addEventListener("click", () => {
        const result = saveAlert(finder.query, null);
        setText("finderSaveMsg", result.text);
        if (result.ok) renderAlerts();
      });
      document.getElementById("finderAlertAdd").addEventListener("click", () => openAlertEditor(null, defaultQuery()));
      finder.filter.sync();
      renderAlerts();
    }

    // ---- 예약 날짜 선택 & 공식 상태 불러오기 ----
    async function refreshCourtStatus() {
      const msg = document.getElementById("courtSyncStatus");
      const btn = document.getElementById("refreshCourtBtn");
      btn.disabled = true;
      msg.textContent = "서울시 공식 상태 확인 중...";
      try {
        const res = await fetch("/api/seoul-tennis");
        const data = await res.json();
        if (!res.ok || !data.ok) throw new Error(data.error || "API 오류");
        if (data.mode === "live" && data.items.length) {
          state.live = { fetchedAt: data.fetchedAt, items: data.items };
          msg.textContent = "서울시 공식 상태 연동 중 · " + new Date(data.fetchedAt).toLocaleTimeString("ko-KR") + " 확인";
        } else if (data.mode === "not_configured") {
          msg.textContent = "공식 API 인증키 등록 전 · 저장된 확인 기록과 오픈 일정으로 표시 중";
        } else {
          msg.textContent = "공식 API 응답에 코트가 없어 저장된 기록으로 표시 중";
        }
      } catch (err) {
        msg.textContent = state.live ? "새로고침 실패 · 마지막으로 받은 상태를 표시 중" : "공식 상태 연결 실패 · 저장된 확인 기록과 오픈 일정으로 표시 중";
      }
      btn.disabled = false;
      renderCourts();
    }

    function setupCourtDate() {
      const input = document.getElementById("courtDate");
      const typeEl = document.getElementById("courtDayType");
      const today = Logic.ymdOf(new Date());
      input.min = today;
      input.value = state.date;
      const syncType = () => {
        const weekend = Logic.dayTypeOf(state.date) === "weekend";
        typeEl.textContent = (Logic.isHoliday(state.date) ? "공휴일" : weekend ? "주말" : "평일") + " 링크로 연결";
      };
      input.addEventListener("change", () => {
        if (!input.value || input.value < today) input.value = today;
        state.date = input.value;
        syncType();
        renderCourts();
      });
      syncType();
      document.getElementById("refreshCourtBtn").addEventListener("click", refreshCourtStatus);
      setInterval(() => { if (!document.hidden && state.live) refreshCourtStatus(); }, 5 * 60 * 1000);
    }

    function bindFilterGroup(containerId, key, attr) {
      const container = document.getElementById(containerId);
      const btns = container.querySelectorAll(".filter-btn");
      btns.forEach((btn) => {
        btn.addEventListener("click", () => {
          btns.forEach((b) => b.classList.remove("active"));
          btn.classList.add("active");
          state[key] = btn.dataset[attr];
          renderCourts();
        });
      });
    }

    // ---- Events & RSVP (Shared DB) ----
    function renderEvents() {
      const events = clubState.events;
      const container = document.getElementById("eventList");
      container.textContent = "";

      if (events.length === 0) {
        const empty = document.createElement("p");
        empty.className = "empty-msg";
        empty.textContent = "아직 등록된 일정이 없어. 위에서 첫 모임 일정을 만들어 봐!";
        container.appendChild(empty);
        return;
      }

      events.forEach((ev) => {
        const card = document.createElement("div");
        card.className = "item-card";
        card.dataset.id = ev.id;

        const head = document.createElement("div");
        head.className = "item-head";

        const left = document.createElement("div");
        const title = document.createElement("p");
        title.className = "item-title";
        title.textContent = ev.title;

        const meta = document.createElement("div");
        meta.className = "item-meta";
        const capText = ev.cap ? " · 정원 " + ev.cap + "명" : "";
        meta.textContent = ev.date + " · " + ev.time + " · " + ev.place + capText;
        left.appendChild(title);
        left.appendChild(meta);

        const delBtn = document.createElement("button");
        delBtn.className = "btn-danger";
        delBtn.type = "button";
        delBtn.textContent = "삭제";
        delBtn.addEventListener("click", async () => {
          delBtn.disabled = true;
          await postClubAction({ action: "delete_event", id: ev.id });
        });

        head.appendChild(left);
        head.appendChild(delBtn);

        const rsvps = ev.rsvps || [];
        const goList = rsvps.filter((r) => r.status === "참석");
        const maybeList = rsvps.filter((r) => r.status === "미정");
        const noList = rsvps.filter((r) => r.status === "불참");

        const countLine = document.createElement("div");
        countLine.style.fontSize = "13px";
        countLine.style.fontWeight = "700";
        countLine.style.marginTop = "8px";
        countLine.textContent = "참석 " + goList.length + "명 · 미정 " + maybeList.length + "명 · 불참 " + noList.length + "명";

        const chips = document.createElement("div");
        chips.className = "chip-list";
        rsvps.forEach((r) => {
          const c = document.createElement("span");
          c.className = "name-chip" + (r.status === "미정" ? " maybe" : r.status === "불참" ? " no" : "");
          c.textContent = r.name + " (" + r.status + ")";
          chips.appendChild(c);
        });

        const row = document.createElement("div");
        row.className = "rsvp-row";
        const nameInput = document.createElement("input");
        nameInput.type = "text";
        nameInput.placeholder = "이름 입력";
        row.appendChild(nameInput);

        ["참석", "미정", "불참"].forEach((status) => {
          const b = document.createElement("button");
          b.type = "button";
          b.className = status === "참석" ? "btn-primary" : "btn-secondary";
          b.style.padding = "7px 12px";
          b.textContent = status;
          b.addEventListener("click", async () => {
            const name = nameInput.value.trim();
            if (!name) {
              nameInput.focus();
              return;
            }
            b.disabled = true;
            await postClubAction({ action: "rsvp", eventId: ev.id, name, status });
          });
          row.appendChild(b);
        });

        card.appendChild(head);
        card.appendChild(countLine);
        card.appendChild(chips);
        card.appendChild(row);
        container.appendChild(card);
      });
    }

    function setupEventForm() {
      document.getElementById("eventForm").addEventListener("submit", async (e) => {
        e.preventDefault();
        const ok = await postClubAction({
          action: "create_event",
          title: document.getElementById("evTitle").value.trim(),
          date: document.getElementById("evDate").value,
          time: document.getElementById("evTime").value.trim(),
          place: document.getElementById("evPlace").value.trim(),
          cap: document.getElementById("evCap").value.trim()
        });
        if (ok) e.target.reset();
      });
    }

    // ---- Notices (ticketing/transfer, Shared DB) ----
    function renderNotices() {
      const notices = clubState.notices;
      const container = document.getElementById("noticeList");
      container.textContent = "";

      if (notices.length === 0) {
        const empty = document.createElement("p");
        empty.className = "empty-msg";
        empty.textContent = "아직 올라온 티켓팅·양도표 메모가 없어.";
        container.appendChild(empty);
        return;
      }

      notices.forEach((n) => {
        const card = document.createElement("div");
        card.className = "item-card";

        const head = document.createElement("div");
        head.className = "item-head";

        const left = document.createElement("div");
        const pill = document.createElement("span");
        pill.className = "pill " + (n.type === "양도표" ? "surf-clay" : n.type === "취소표 제보" ? "env-in" : "tier-1");
        pill.textContent = n.type;

        const text = document.createElement("p");
        text.style.margin = "6px 0 2px";
        text.style.fontWeight = "700";
        text.textContent = n.content;

        const meta = document.createElement("div");
        meta.className = "item-meta";
        meta.textContent = (n.date ? n.date + " · " : "") + (n.author || "익명");

        left.appendChild(pill);
        left.appendChild(text);
        left.appendChild(meta);

        const delBtn = document.createElement("button");
        delBtn.className = "btn-danger";
        delBtn.type = "button";
        delBtn.textContent = "삭제";
        delBtn.addEventListener("click", async () => {
          delBtn.disabled = true;
          await postClubAction({ action: "delete_notice", id: n.id });
        });

        head.appendChild(left);
        head.appendChild(delBtn);
        card.appendChild(head);
        container.appendChild(card);
      });
    }

    function setupNoticeForm() {
      document.getElementById("noticeForm").addEventListener("submit", async (e) => {
        e.preventDefault();
        const ok = await postClubAction({
          action: "create_notice",
          type: document.getElementById("ntType").value,
          date: document.getElementById("ntDate").value,
          author: document.getElementById("ntAuthor").value.trim(),
          content: document.getElementById("ntContent").value.trim()
        });
        if (ok) e.target.reset();
      });
    }

    // ---- Match Log ----
    function renderMatches() {
      const list = readJson(KEYS.matches, []);
      const statsEl = document.getElementById("matchStats");
      const container = document.getElementById("matchList");
      statsEl.textContent = "";
      container.textContent = "";

      const wins = list.filter((m) => m.result === "승").length;
      const losses = list.filter((m) => m.result === "패").length;
      const others = list.length - wins - losses;

      ["전체 " + list.length + "경기", "승 " + wins, "패 " + losses, "연습·무 " + others].forEach((txt) => {
        const box = document.createElement("div");
        box.className = "stat-box";
        box.textContent = txt;
        statsEl.appendChild(box);
      });

      if (list.length === 0) {
        const empty = document.createElement("p");
        empty.className = "empty-msg";
        empty.textContent = "아직 기록한 전적이 없어. 첫 경기 스코어와 복기를 남겨 보자!";
        container.appendChild(empty);
        return;
      }

      list.forEach((m, idx) => {
        const card = document.createElement("div");
        card.className = "item-card";

        const head = document.createElement("div");
        head.className = "item-head";

        const left = document.createElement("div");
        const title = document.createElement("p");
        title.className = "item-title";
        title.textContent = "[" + m.result + "] " + m.score + " · " + m.court;

        const meta = document.createElement("div");
        meta.className = "item-meta";
        meta.textContent = m.date + (m.opponent ? " · " + m.opponent : "");

        left.appendChild(title);
        left.appendChild(meta);

        const delBtn = document.createElement("button");
        delBtn.className = "btn-danger";
        delBtn.type = "button";
        delBtn.textContent = "삭제";
        delBtn.addEventListener("click", () => {
          const all = readJson(KEYS.matches, []);
          all.splice(idx, 1);
          writeJson(KEYS.matches, all);
          renderMatches();
        });

        head.appendChild(left);
        head.appendChild(delBtn);
        card.appendChild(head);

        if (m.note) {
          const noteP = document.createElement("p");
          noteP.style.margin = "8px 0 0";
          noteP.style.fontSize = "13px";
          noteP.textContent = m.note;
          card.appendChild(noteP);
        }

        if (isSafeUrl(m.video)) {
          const a = document.createElement("a");
          a.className = "text-link";
          a.style.display = "inline-block";
          a.style.marginTop = "8px";
          a.style.fontSize = "13px";
          a.href = m.video;
          a.target = "_blank";
          a.rel = "noopener noreferrer";
          a.textContent = "경기 영상 보러가기 ↗";
          card.appendChild(a);
        }

        container.appendChild(card);
      });
    }

    function setupMatchForm() {
      document.getElementById("matchForm").addEventListener("submit", (e) => {
        e.preventDefault();
        const videoUrl = document.getElementById("mVideo").value.trim();
        if (videoUrl && !isSafeUrl(videoUrl)) {
          alert("영상 링크는 https:// 로 시작하는 주소만 넣어 줘!");
          return;
        }
        const list = readJson(KEYS.matches, []);
        list.unshift({
          date: document.getElementById("mDate").value,
          court: document.getElementById("mCourt").value.trim(),
          opponent: document.getElementById("mOpponent").value.trim(),
          score: document.getElementById("mScore").value.trim(),
          result: document.getElementById("mResult").value,
          video: videoUrl,
          note: document.getElementById("mNote").value.trim()
        });
        writeJson(KEYS.matches, list);
        e.target.reset();
        renderMatches();
      });
    }

    // ---- Video Drive (Shared DB) ----
    function syncDriveUi() {
      const input = document.getElementById("driveUrlInput");
      const openLink = document.getElementById("openDriveLink");
      if (!input || !openLink) return;
      const url = clubState.driveUrl || "";
      if (document.activeElement !== input) {
        input.value = url;
      }
      if (isSafeUrl(url)) {
        openLink.href = url;
        openLink.style.display = "inline-block";
      } else {
        openLink.style.display = "none";
      }
    }

    function setupDrive() {
      const input = document.getElementById("driveUrlInput");
      const saveBtn = document.getElementById("saveDriveBtn");
      const status = document.getElementById("driveStatus");

      syncDriveUi();

      saveBtn.addEventListener("click", async () => {
        const url = input.value.trim();
        if (url && !isSafeUrl(url)) {
          status.textContent = "https:// 로 시작하는 주소를 넣어 줘!";
          return;
        }
        saveBtn.disabled = true;
        const ok = await postClubAction({ action: "set_drive", driveUrl: url });
        saveBtn.disabled = false;
        if (ok) {
          status.textContent = url ? "공용 저장소에 저장했어! 모든 클럽원에게 바로 보여." : "주소를 비웠어.";
        }
      });
    }

    // ---- Seoul Open API Status Board ----
    function seoulBadgeClass(status) {
      if (status.includes("접수중") || status.includes("예약")) return "tier-1";
      if (status.includes("마감") || status.includes("종료")) return "surf-clay";
      return "tier-2";
    }

    function renderSeoulCourts() {
      const list = document.getElementById("seoulCourtList");
      list.textContent = "";
      const q = seoulState.keyword.trim().toLowerCase();

      const filtered = seoulState.items.filter((item) => {
        if (seoulState.statusFilter !== "all" && !item.status.includes(seoulState.statusFilter)) {
          return false;
        }
        if (q) {
          const hay = (item.name + " " + item.area + " " + item.place).toLowerCase();
          if (!hay.includes(q)) return false;
        }
        return true;
      });

      if (seoulState.items.length === 0) {
        return;
      }

      if (filtered.length === 0) {
        const p = document.createElement("p");
        p.className = "empty-msg";
        p.textContent = "조건에 맞는 테니스장이 없어. 필터나 검색어를 지워 봐!";
        list.appendChild(p);
        return;
      }

      filtered.forEach((item) => {
        const card = document.createElement("div");
        card.className = "court-item";

        const top = document.createElement("div");
        const head = document.createElement("div");
        head.className = "court-top";

        const title = document.createElement("p");
        title.className = "court-name";
        title.textContent = item.name || item.place;

        const badge = document.createElement("span");
        badge.className = "pill " + seoulBadgeClass(item.status || "");
        badge.textContent = item.status || "상태 확인";

        head.appendChild(title);
        head.appendChild(badge);

        const tags = document.createElement("div");
        tags.className = "tag-row";
        if (item.area) {
          const areaPill = document.createElement("span");
          areaPill.className = "pill env-out";
          areaPill.textContent = item.area;
          tags.appendChild(areaPill);
        }
        if (item.payType) {
          const payPill = document.createElement("span");
          payPill.className = "pill surf-mix";
          payPill.textContent = item.payType;
          tags.appendChild(payPill);
        }

        const note = document.createElement("p");
        note.className = "court-note";
        note.textContent = item.place ? "장소: " + item.place : "";

        top.appendChild(head);
        top.appendChild(tags);
        if (item.place) top.appendChild(note);

        const link = document.createElement("a");
        link.className = "court-go";
        link.href = item.url;
        link.target = "_blank";
        link.rel = "noopener noreferrer";
        link.textContent = "서울시 예약 페이지 열기 ↗";

        card.appendChild(top);
        card.appendChild(link);
        list.appendChild(card);
      });
    }

    async function loadSeoulStatus(useSample) {
      seoulState.loadedOnce = true;
      const msgEl = document.getElementById("seoulStatusMsg");
      const setupBox = document.getElementById("seoulSetupBox");
      const filterBar = document.getElementById("seoulStatusFilters");
      msgEl.textContent = "서울시 공식 API에서 불러오는 중...";
      setupBox.style.display = "none";

      try {
        const endpoint = useSample ? "/api/seoul-tennis?mode=sample" : "/api/seoul-tennis";
        const res = await fetch(endpoint);
        const data = await res.json();
        if (!res.ok || !data.ok) {
          msgEl.textContent = "불러오기 실패: " + (data.error || "API 오류");
          return;
        }

        if (data.mode === "not_configured") {
          msgEl.textContent = "인증키 등록 전 (아래 샘플 버튼으로 미리보기 가능!)";
          setupBox.style.display = "block";
          filterBar.style.display = "none";
          seoulState.items = [];
          renderSeoulCourts();
          return;
        }

        seoulState.items = data.items || [];
        if (data.mode === "sample") {
          setupBox.style.display = "block";
          msgEl.textContent = "샘플 미리보기 " + seoulState.items.length + "건 표시 중 (전체 " + (data.totalCount || 0) + "건 중)";
        } else {
          msgEl.textContent = "실시간 연동 완료! 총 " + seoulState.items.length + "건";
        }
        filterBar.style.display = seoulState.items.length > 0 ? "flex" : "none";
        renderSeoulCourts();
      } catch (err) {
        msgEl.textContent = "서울시 공식 API 연결 실패 (잠시 후 다시 눌러 줘)";
      }
    }

    function setupSeoulTab() {
      document.getElementById("seoulLoadBtn").addEventListener("click", () => loadSeoulStatus(false));
      document.getElementById("seoulSampleBtn").addEventListener("click", () => loadSeoulStatus(true));

      const filterBtns = document.querySelectorAll("#seoulStatusFilters .filter-btn");
      filterBtns.forEach((btn) => {
        btn.addEventListener("click", () => {
          filterBtns.forEach((b) => b.classList.remove("active"));
          btn.classList.add("active");
          seoulState.statusFilter = btn.dataset.sstatus;
          renderSeoulCourts();
        });
      });

      document.getElementById("seoulSearchInput").addEventListener("input", (e) => {
        seoulState.keyword = e.target.value;
        renderSeoulCourts();
      });
    }

    function getNaverMapUrl(court) {
      const cleaned = court.name.replace(/\(.*?\)/g, "").trim();
      const query = court.mapQuery ? court.mapQuery : cleaned.includes("테니스") ? "서울 " + cleaned : "서울 " + cleaned + " 테니스장";
      return "https://map.naver.com/p/search/" + encodeURIComponent(query);
    }

    function renderMapList(keyword) {
      const container = document.getElementById("mapCourtList");
      container.textContent = "";
      const q = (keyword || "").trim().toLowerCase();

      const items = COURTS.filter((c) => {
        if (!q) return true;
        return c.name.toLowerCase().includes(q) || (c.district + " " + c.note).toLowerCase().includes(q);
      });

      if (items.length === 0) {
        const p = document.createElement("p");
        p.className = "empty-msg";
        p.textContent = "찾는 코트가 없어. 다른 이름으로 검색해 봐!";
        container.appendChild(p);
        return;
      }

      items.forEach((court) => {
        const card = document.createElement("div");
        card.className = "court-item";

        const top = document.createElement("div");
        const head = document.createElement("div");
        head.className = "court-top";

        const title = document.createElement("p");
        title.className = "court-name";
        title.textContent = court.name;

        const tierPill = document.createElement("span");
        tierPill.className = "pill tier-" + court.tier;
        tierPill.textContent = court.tier + "순위";

        head.appendChild(title);
        head.appendChild(tierPill);

        const tags = document.createElement("div");
        tags.className = "tag-row";
        const envPill = document.createElement("span");
        envPill.className = "pill " + (court.env === "실내" ? "env-in" : "env-out");
        envPill.textContent = court.env;
        tags.appendChild(envPill);
        court.surfaces.forEach((sf) => {
          const sfPill = document.createElement("span");
          sfPill.className = "pill " + surfClass(sf);
          sfPill.textContent = sf;
          tags.appendChild(sfPill);
        });

        const note = document.createElement("p");
        note.className = "court-note";
        note.textContent = court.district + " · " + court.note;

        top.appendChild(head);
        top.appendChild(tags);
        top.appendChild(note);

        const btnRow = document.createElement("div");
        btnRow.style.display = "flex";
        btnRow.style.gap = "8px";

        const mapGo = document.createElement("a");
        mapGo.className = "court-go";
        mapGo.style.flex = "1";
        mapGo.style.background = "#03c75a";
        mapGo.href = getNaverMapUrl(court);
        mapGo.target = "_blank";
        mapGo.rel = "noopener noreferrer";
        mapGo.textContent = "네이버 지도에서 보기 ↗";

        const rsvGo = document.createElement("a");
        rsvGo.className = "btn-secondary";
        rsvGo.style.textDecoration = "none";
        rsvGo.style.display = "inline-flex";
        rsvGo.style.alignItems = "center";
        rsvGo.href = Logic.resolveLink(court, state.date, state.time, state.live).url;
        rsvGo.target = "_blank";
        rsvGo.rel = "noopener noreferrer";
        rsvGo.textContent = "예약 ↗";

        btnRow.appendChild(mapGo);
        btnRow.appendChild(rsvGo);

        card.appendChild(top);
        card.appendChild(btnRow);
        container.appendChild(card);
      });
    }

    function setupMapTab() {
      const input = document.getElementById("mapSearchInput");
      input.addEventListener("input", () => renderMapList(input.value));
      renderMapList("");
    }

    function getHostFromUrl(url) {
      try {
        return new URL(url).hostname;
      } catch (e) {
        return "";
      }
    }

    function renderServerTimes() {
      const container = document.getElementById("serverTimeList");
      container.textContent = "";
      SITES.forEach((site) => {
        const host = getHostFromUrl(site.url);
        const card = document.createElement("div");
        card.className = "court-item";

        const top = document.createElement("div");
        const title = document.createElement("p");
        title.className = "court-name";
        title.textContent = site.name;

        const note = document.createElement("p");
        note.className = "court-note";
        note.textContent = "도메인: " + host;

        top.appendChild(title);
        top.appendChild(note);

        const btnRow = document.createElement("div");
        btnRow.style.display = "flex";
        btnRow.style.gap = "8px";

        const navGo = document.createElement("a");
        navGo.className = "court-go";
        navGo.style.flex = "1";
        navGo.style.background = "#1d4ed8";
        navGo.href = "https://time.navyism.com/?host=" + encodeURIComponent(host);
        navGo.target = "_blank";
        navGo.rel = "noopener noreferrer";
        navGo.textContent = "네이비즘 서버시간 ↗";

        const siteGo = document.createElement("a");
        siteGo.className = "btn-secondary";
        siteGo.style.textDecoration = "none";
        siteGo.style.display = "inline-flex";
        siteGo.style.alignItems = "center";
        siteGo.href = site.url;
        siteGo.target = "_blank";
        siteGo.rel = "noopener noreferrer";
        siteGo.textContent = "예약 ↗";

        btnRow.appendChild(navGo);
        btnRow.appendChild(siteGo);

        card.appendChild(top);
        card.appendChild(btnRow);
        container.appendChild(card);
      });
    }

    function playBeep() {
      try {
        const AudioCtx = window.AudioContext || window.webkitAudioContext;
        const ctx = new AudioCtx();
        const osc = ctx.createOscillator();
        const gain = ctx.createGain();
        osc.type = "sine";
        osc.frequency.value = 880;
        gain.gain.value = 0.15;
        osc.connect(gain);
        gain.connect(ctx.destination);
        osc.start();
        osc.stop(ctx.currentTime + 0.35);
      } catch (e) {}
    }

    function setupClockTab() {
      renderServerTimes();
      const clockEl = document.getElementById("liveClock");
      const dateEl = document.getElementById("liveDate");
      const targetInput = document.getElementById("targetTimeInput");
      const startBtn = document.getElementById("startCountdownBtn");
      const stopBtn = document.getElementById("stopCountdownBtn");
      const cdEl = document.getElementById("countdownDisplay");

      let targetMs = null;
      let alerted = false;

      function pad(n, len) {
        return String(n).padStart(len || 2, "0");
      }

      function tick() {
        const now = new Date();
        const hh = pad(now.getHours());
        const mm = pad(now.getMinutes());
        const ss = pad(now.getSeconds());
        const ms = pad(now.getMilliseconds(), 3);
        clockEl.textContent = hh + ":" + mm + ":" + ss + "." + ms;
        updateHomeBar(now);
        dateEl.textContent = now.toLocaleDateString("ko-KR", { weekday: "long", year: "numeric", month: "long", day: "numeric" });

        if (targetMs !== null) {
          const diff = targetMs - now.getTime();
          if (diff <= 0) {
            cdEl.textContent = "🚨 오픈 시각이야!!";
            cdEl.style.color = "#b42318";
            if (!alerted) {
              alerted = true;
              playBeep();
            }
          } else {
            const totalSec = Math.floor(diff / 1000);
            const rh = pad(Math.floor(totalSec / 3600));
            const rm = pad(Math.floor((totalSec % 3600) / 60));
            const rs = pad(totalSec % 60);
            const rms = pad(Math.floor((diff % 1000) / 100), 1);
            cdEl.textContent = "남은 시간 " + rh + ":" + rm + ":" + rs + "." + rms;
            cdEl.style.color = "var(--court)";
          }
        }
      }

      startBtn.addEventListener("click", () => {
        const val = targetInput.value || "09:00:00";
        const parts = val.split(":").map((x) => parseInt(x, 10) || 0);
        const now = new Date();
        const target = new Date(now.getFullYear(), now.getMonth(), now.getDate(), parts[0], parts[1], parts[2] || 0, 0);
        if (target.getTime() <= now.getTime()) {
          target.setDate(target.getDate() + 1);
        }
        targetMs = target.getTime();
        alerted = false;
        tick();
      });

      stopBtn.addEventListener("click", () => {
        targetMs = null;
        alerted = false;
        cdEl.textContent = "대기 중";
        cdEl.style.color = "var(--court)";
      });

      tick();
      setInterval(tick, 50);
    }

    setupTabs();
    setupFinder();
    renderQuickSites();
    setupCourtDate();
    renderCourts();
    refreshCourtStatus();
    setupMapTab();
    setupClockTab();
    bindFilterGroup("tierFilters", "tier", "tier");
    bindFilterGroup("envFilters", "env", "env");
    bindFilterGroup("surfaceFilters", "surface", "surface");
    bindFilterGroup("timeFilters", "time", "time");
    setupEventForm();
    renderEvents();
    setupNoticeForm();
    renderNotices();
    setupMatchForm();
    renderMatches();
    setupDrive();
    setupSeoulTab();
    loadClubData();
    document.getElementById("refreshClubBtn").addEventListener("click", loadClubData);
    loadWeather();
    document.getElementById("refreshWeatherBtn").addEventListener("click", loadWeather);
