// 코트 목록·공휴일을 서버에서 읽는 파일. 원본은 courts-data.js 하나뿐 (밑줄로 시작해서 주소로 열리지 않음)
// courts-data.js는 브라우저 파일이라 window에 값을 올림 → 읽는 동안만 window를 만들어 둠
const hadWindow = "window" in globalThis;
if (!hadWindow) globalThis.window = globalThis;
try {
  await import("../courts-data.js"); // 배포할 때 같이 묶이도록 주소를 그대로 적음
} finally {
  if (!hadWindow) delete globalThis.window;
}

export const COURTS = globalThis.COURTS;
export const KR_HOLIDAYS = globalThis.KR_HOLIDAYS;
