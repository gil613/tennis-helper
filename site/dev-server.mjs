// 내 맥북에서 사이트 + API를 함께 실행하는 개발용 서버 (설치할 패키지 없음)
// 실행: node dev-server.mjs  →  http://127.0.0.1:3000
import http from "node:http";
import { readFile } from "node:fs/promises";
import { existsSync } from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const ROOT = path.dirname(fileURLToPath(import.meta.url));
const PORT = Number(process.env.PORT) || 3000;
const ENV_FILE = path.join(ROOT, ".env.local");
if (existsSync(ENV_FILE)) process.loadEnvFile(ENV_FILE);

// 이 목록에 있는 파일만 브라우저에 보냄 (.env.local 등은 노출하지 않음)
const FILES = {
  "/": ["index.html", "text/html"],
  "/index.html": ["index.html", "text/html"],
  "/style.css": ["style.css", "text/css"],
  "/app.js": ["app.js", "text/javascript"],
  "/courts-data.js": ["courts-data.js", "text/javascript"],
  "/seoul-links.js": ["seoul-links.js", "text/javascript"],
  "/court-logic.js": ["court-logic.js", "text/javascript"]
};
const APIS = { "/api/seoul-tennis": "./api/seoul-tennis.js", "/api/club": "./api/club.js", "/api/courts": "./api/courts.js", "/api/slots": "./api/slots.js" };

async function handleApi(req, url) {
  let mod;
  try {
    mod = await import(APIS[url.pathname]);
  } catch {
    return Response.json({ ok: false, error: "이 기능은 배포된 사이트에서만 쓸 수 있어요. (로컬에는 공용 저장소 패키지가 없음)" }, { status: 503 });
  }
  const handler = mod[req.method];
  if (!handler) return new Response("Method Not Allowed", { status: 405 });
  const chunks = [];
  for await (const c of req) chunks.push(c);
  const body = chunks.length ? Buffer.concat(chunks) : undefined;
  return handler(new Request(url, { method: req.method, headers: { "Content-Type": req.headers["content-type"] || "text/plain" }, body }));
}

http.createServer(async (req, res) => {
  try {
    const url = new URL(req.url, `http://127.0.0.1:${PORT}`);
    if (APIS[url.pathname]) {
      const r = await handleApi(req, url);
      res.writeHead(r.status, Object.fromEntries(r.headers));
      res.end(Buffer.from(await r.arrayBuffer()));
      return;
    }
    const file = FILES[url.pathname];
    if (!file) { res.writeHead(404); res.end("Not Found"); return; }
    res.writeHead(200, { "Content-Type": file[1] + "; charset=utf-8", "Cache-Control": "no-store" });
    res.end(await readFile(path.join(ROOT, file[0])));
  } catch (err) {
    console.error(err);
    if (!res.headersSent) res.writeHead(500);
    res.end("Server Error");
  }
}).listen(PORT, "127.0.0.1", () => {
  console.log(`🎾 http://127.0.0.1:${PORT} 에서 실행 중 (끄기: Ctrl + C)`);
  if (!process.env.SEOUL_OPENAPI_KEY) console.log("   SEOUL_OPENAPI_KEY 없음 → 저장된 기록과 오픈 일정으로 상태를 표시합니다.");
});
