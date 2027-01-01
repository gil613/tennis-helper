// 자동 배포: 이 창을 켜 두면 site 폴더의 파일이 바뀔 때마다 사이트에 자동 반영됩니다.
// 실행: "자동배포.command" 더블클릭 (또는 node auto-deploy.mjs) / 끄기: Ctrl + C
import { createHash } from "node:crypto";
import { spawn, spawnSync } from "node:child_process";
import { existsSync, readFileSync, writeFileSync } from "node:fs";
import path from "node:path";
import vm from "node:vm";
import { fileURLToPath } from "node:url";

const ROOT = path.dirname(fileURLToPath(import.meta.url));
const FILES = ["index.html", "style.css", "app.js", "courts-data.js", "seoul-links.js", "court-logic.js", "package.json", "api/club.js", "api/seoul-tennis.js", "api/_courts.js", "api/courts.js", "api/slots.js"];
const DONE_FILE = path.join(ROOT, ".vercel", "last-deploy-hash");
const now = () => new Date().toLocaleTimeString("ko-KR");
const read = (f) => readFileSync(path.join(ROOT, f), "utf8");

if (!existsSync(path.join(ROOT, ".vercel", "project.json"))) {
  console.log("아직 Vercel 프로젝트와 연결되지 않았어요. 먼저 npx --yes vercel --prod 를 한 번 실행해 주세요.");
  process.exit(1);
}

function hashFiles() {
  try {
    const h = createHash("sha256");
    FILES.forEach((f) => h.update(f).update(read(f)));
    return h.digest("hex");
  } catch {
    return null; // 저장 중이라 잠깐 못 읽는 경우
  }
}

// 오류가 있는 파일은 올리지 않음
function findProblem() {
  for (const f of FILES.filter((x) => x.endsWith(".js"))) {
    const r = spawnSync(process.execPath, ["--check", path.join(ROOT, f)], { encoding: "utf8" });
    if (r.status !== 0) return f + " 문법 오류\n" + r.stderr.split("\n").slice(0, 5).join("\n");
  }
  try {
    const box = { URL, console };
    box.window = box;
    vm.createContext(box);
    ["courts-data.js", "seoul-links.js", "court-logic.js"].forEach((f) => vm.runInContext(read(f), box, { filename: f }));
    if (!box.COURTS?.length) return "courts-data.js에 코트 목록이 없어요.";
    box.COURTS.forEach((c) => box.CourtLogic.resolveLink(c, "2027-01-09", "all", null));
  } catch (err) {
    return "코트 데이터 오류: " + err.message;
  }
  return null;
}

function deploy() {
  return new Promise((resolve) => {
    const p = spawn("npx", ["--yes", "vercel", "--prod", "--yes"], { cwd: ROOT, stdio: "inherit" });
    p.on("error", () => resolve(false));
    p.on("exit", (code) => resolve(code === 0));
  });
}

let done = existsSync(DONE_FILE) ? readFileSync(DONE_FILE, "utf8") : "";
let failed = "";
let previous = "";
console.log("🎾 자동 배포 켜짐 - 이 창을 켜 두세요. (끄기: Ctrl + C)");

while (true) {
  const hash = hashFiles();
  // 3초 동안 변화가 없을 때만 = 저장이 다 끝난 뒤에 배포
  if (hash && hash === previous && hash !== done && hash !== failed) {
    const problem = findProblem();
    if (problem) {
      console.log(`\n[${now()}] ❌ 배포 안 함: ${problem}\n기존 사이트는 그대로예요. 파일을 고치면 다시 시도해요.`);
      failed = hash;
    } else {
      console.log(`\n[${now()}] 변경 감지 → 배포 시작`);
      if (await deploy()) {
        done = hash;
        writeFileSync(DONE_FILE, hash);
        console.log(`[${now()}] ✅ 사이트에 반영됐어요.`);
      } else {
        failed = hash;
        console.log(`[${now()}] ❌ 배포 실패. 위 오류를 확인해 주세요. 파일이 바뀌면 다시 시도해요.`);
      }
    }
  }
  previous = hash;
  await new Promise((r) => setTimeout(r, 3000));
}
