// 앱에 든 코트 정보를 site/의 원본(courts-data.js)에서 다시 만든다.
// 사용법: node app/tool/update_data.mjs
import { writeFile } from "node:fs/promises";

const { GET } = await import(new URL("../../site/api/courts.js", import.meta.url));
const res = await GET(new Request("http://localhost/api/courts"));
const data = await res.json();
if (!res.ok || data.ok !== true || !data.courts?.length || !data.holidays?.length) {
  throw new Error("코트 정보를 만들지 못했어: 응답 " + res.status);
}

await writeFile(
  new URL("../assets/data/courts.json", import.meta.url),
  JSON.stringify(data, null, 1) + "\n"
);
console.log("코트 " + data.courts.length + "곳, 공휴일 " + data.holidays.length + "일을 저장했어.");
