// 웹과 앱이 같이 쓰는 코트 목록·공휴일·접수 일정
import { COURTS, KR_HOLIDAYS } from "./_courts.js";

// 여기 적은 값만 내보냄
const FIELDS = ["id", "tier", "name", "district", "env", "surfaces", "lat", "lng", "note", "bookingUrl", "schedule"];

export async function GET() {
  const courts = COURTS.map((c) => Object.fromEntries(FIELDS.map((f) => [f, c[f] ?? null])));
  return new Response(JSON.stringify({ ok: true, courts, holidays: KR_HOLIDAYS }), {
    headers: {
      "Content-Type": "application/json; charset=utf-8",
      "Cache-Control": "public, s-maxage=300, stale-while-revalidate=86400, stale-if-error=86400"
    }
  });
}
