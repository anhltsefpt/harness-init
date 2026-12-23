#!/usr/bin/env node
// Phát hành app iOS theo docs/RELEASE.md. Exit 0 = được; 1 = chưa đạt; 2 = gọi sai.
//   release.mjs live                              bản đang trên store
//   release.mjs baseline <commit>                 build lại bản đang trên store để thử nâng cấp
//   release.mjs check                             chạy mọi cổng cho commit hiện tại
//   release.mjs upload <id> [--dry-run]           đưa lên TestFlight (cần task operation đã duyệt)
//   release.mjs purchase-ok "<nguyên văn>"        ghi lời người dùng: đã mua thử trên máy thật
//   release.mjs submit <id> [--dry-run]           gửi Apple duyệt (cần task operation khác, đã duyệt)
//   release.mjs pause|resume <id> [--dry-run]     tạm dừng hoặc chạy tiếp phát hành dần (operation)
//   release.mjs status                            trạng thái trên App Store Connect và việc phải kiểm
import { createPrivateKey, sign } from "node:crypto";
import { spawnSync } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";
import * as m from "./mobile.mjs";
const { say, die, sha, json, save, out, git, strip } = m;

const home = (p) => p.replace(/^~(?=\/)/, os.homedir());
let R, STORE, SRC;
function config() {
  m.config();
  R = json("release.config.json", null) ?? die("thiếu release.config.json", "chép từ templates/m9/ rồi điền", 2);
  const miss = ["teamId", "ascAppId", "ascKeyId", "ascIssuerId", "ascKeyPath", "envFile", "envRules", "simEnv", "buildSim", "upload", "smoke", "seed", "verify", "data", "crash.js", "crash.native", "notes"].filter((k) => !k.split(".").reduce((o, p) => o?.[p], R));
  if (miss.length) die(`release.config.json thiếu: ${miss.join(", ")}`, "xem docs/RELEASE.md", 2);
  STORE = path.join(process.env.HARNESS_RELEASES ?? path.join(os.homedir(), ".harness-releases"), m.C.bundleId);
  if (/\s/.test(STORE)) die(`đường dẫn '${STORE}' có khoảng trắng`, "đặt HARNESS_RELEASES tới chỗ khác; Xcode script hỏng khi đường dẫn có khoảng trắng", 2);
  SRC = path.join(STORE, "src"); fs.mkdirSync(STORE, { recursive: true });
}
const LEDGER = () => path.join(STORE, "releases.json");
const ledger = () => json(LEDGER(), []);
function mark(version, build, patch) { const all = ledger(), i = all.findIndex((r) => r.version === version && r.build === build); if (i < 0) all.push({ version, build, ...patch }); else Object.assign(all[i], patch); save(LEDGER(), all); }
const commitOf = (ref) => { try { return git("rev-parse", "--verify", "-q", `${ref}^{commit}`)[0]; } catch { die(`không có commit '${ref}'`, null, 2); } };

// ---- App Store Connect
let token;
async function asc(method, url, body) {
  if (!token) {
    const key = createPrivateKey(fs.readFileSync(home(R.ascKeyPath))), b = (o) => Buffer.from(JSON.stringify(o)).toString("base64url"), now = Math.floor(Date.now() / 1000);
    const head = `${b({ alg: "ES256", kid: R.ascKeyId, typ: "JWT" })}.${b({ iss: R.ascIssuerId, iat: now, exp: now + 1100, aud: "appstoreconnect-v1" })}`;
    token = `${head}.${sign("sha256", Buffer.from(head), { key, dsaEncoding: "ieee-p1363" }).toString("base64url")}`;
  }
  const r = await fetch((process.env.ASC_URL ?? "https://api.appstoreconnect.apple.com") + url, { method, headers: { Authorization: `Bearer ${token}`, "Content-Type": "application/json" }, body: body && JSON.stringify(body) });
  const text = await r.text(), data = text ? JSON.parse(text) : {};
  if (!r.ok) die(`App Store Connect từ chối ${method} ${url.split("?")[0]} (${r.status}): ${(data.errors ?? []).map((e) => e.detail ?? e.title).join("; ").slice(0, 400)}`);
  return data;
}
const stateOf = (v) => v.attributes.appVersionState ?? v.attributes.appStoreState;
const LIVE = ["READY_FOR_SALE", "READY_FOR_DISTRIBUTION"], EDITABLE = ["PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED", "INVALID_BINARY"];
const cmpVer = (a, b) => a.localeCompare(b, "en", { numeric: true });
async function storeInfo() {
  const app = (await asc("GET", `/v1/apps/${R.ascAppId}`)).data;
  if (app.attributes.bundleId !== m.C.bundleId) die(`nhầm app hoặc tài khoản: ascAppId ${R.ascAppId} là '${app.attributes.bundleId}', repo là '${m.C.bundleId}'`, "sửa release.config.json");
  const r = await asc("GET", `/v1/apps/${R.ascAppId}/appStoreVersions?filter[platform]=IOS&limit=50&include=build`);
  const builds = Object.fromEntries((r.included ?? []).filter((x) => x.type === "builds").map((b) => [b.id, b.attributes.version]));
  const versions = r.data.map((v) => ({ id: v.id, version: v.attributes.versionString, state: stateOf(v), build: builds[v.relationships?.build?.data?.id] }));
  return { name: app.attributes.name, versions, live: versions.filter((v) => LIVE.includes(v.state)).sort((a, b) => cmpVer(b.version, a.version))[0] ?? null };
}
async function findBuild(version, build) {
  const r = await asc("GET", `/v1/builds?filter[app]=${R.ascAppId}&filter[preReleaseVersion.version]=${version}&filter[version]=${build}&filter[preReleaseVersion.platform]=IOS&limit=1`);
  return r.data[0] ?? null;
}

// ---- build từ đúng một commit, trong bản sao sạch
function checkout(commit) {
  if (!fs.existsSync(SRC)) git("worktree", "add", "--detach", "-f", SRC, commit);
  else { out("git", ["-C", SRC, "checkout", "-q", "--detach", "-f", commit]); out("git", ["-C", SRC, "clean", "-fdq"]); }
  const lock = path.join(SRC, "package-lock.json"), want = fs.existsSync(lock) ? sha(fs.readFileSync(lock)) : "none", stampFile = path.join(STORE, "deps.txt");
  if (!fs.existsSync(path.join(SRC, "node_modules")) || !fs.existsSync(stampFile) || fs.readFileSync(stampFile, "utf8") !== want) {
    say("  cài package theo lockfile của commit");
    const r = spawnSync("bash", ["-c", R.install ?? "npm ci --no-audit --no-fund"], { cwd: SRC, encoding: "utf8", maxBuffer: 1 << 28 });
    if (r.status !== 0) die("cài package hỏng", strip(r.stderr).trim().split("\n").slice(-3).join(" | "));
    fs.writeFileSync(stampFile, want);
  }
}
function appConfig() {
  const c = JSON.parse(out("npx", ["expo", "config", "--json", "--type", "public"], { cwd: SRC, env: { ...process.env, CI: "1" } }));
  return { version: c.version, build: String(c.ios?.buildNumber ?? ""), bundleId: c.ios?.bundleIdentifier, tablet: !!c.ios?.supportsTablet };
}
/** Đổi các file này không làm app khác đi. Mọi file khác đổi thì phải build lại. */
const SAME = ["e2e", "docs", "*.md", ".claude", ".harness-version", "scripts/mobile.mjs", "scripts/release.mjs", "mobile.config.json", "release.config.json"];
/** Bản Release chạy được trên simulator, lưu theo commit để lần sau dùng lại. */
function simApp(commit, d, extra = {}) {
  const vars = { ...R.simEnv, ...extra }, env = sha(JSON.stringify([vars, R.buildSim])), dir = path.join(STORE, "apps", `${commit.slice(0, 12)}-${env.slice(0, 6)}`), old = json(`${dir}/meta.json`, {});
  if (old.env === env && fs.existsSync(old.app)) { say(`✅ Dùng lại bản Release đã build của ${commit.slice(0, 12)}`); return old; }
  // Commit khác nhưng mọi thứ đi vào app giống hệt (chỉ sửa flow, docs…) thì không build lại.
  for (const c of fs.existsSync(path.join(STORE, "apps")) ? fs.readdirSync(path.join(STORE, "apps")) : []) {
    const x = json(path.join(STORE, "apps", c, "meta.json"), {});
    if (x.env !== env || !fs.existsSync(x.app)) continue;
    try { out("git", ["diff", "--quiet", x.commit, commit, "--", ":/", ...SAME.map((f) => `:(exclude)${f}`), `:(exclude)${R.notes}`]); } catch { continue; }
    say(`✅ Dùng lại bản Release của ${c}: code app không đổi`); return x;
  }
  say(`Đang build bản Release của ${commit.slice(0, 12)} (vài phút). Log: ${dir}/build.log`);
  checkout(commit); const cfg = appConfig();
  fs.rmSync(dir, { recursive: true, force: true }); fs.mkdirSync(dir, { recursive: true });
  spawnSync("xcrun", ["simctl", "uninstall", d.udid, m.C.bundleId]);
  const log = fs.openSync(`${dir}/build.log`, "w");
  const r = spawnSync("bash", ["-c", `set -euo pipefail; ${R.buildSim}`], { cwd: SRC, env: { ...process.env, ...vars, UDID: d.udid }, stdio: ["ignore", log, log] });
  if (r.status !== 0) die("build bản Release hỏng", `đọc cuối file ${dir}/build.log`);
  const src = m.container(d) || die("build xong nhưng máy chính chưa có app", "lệnh 'buildSim' phải cài app lên $UDID");
  if (!fs.existsSync(path.join(src, "main.jsbundle"))) die("bản vừa build không phải bản Release (không có main.jsbundle)", "thêm '--configuration Release' vào 'buildSim'");
  const app = path.join(dir, path.basename(src)); out("cp", ["-cR", src, app]);
  const meta = { commit, env, app, ...cfg, jsBytes: fs.statSync(path.join(app, "main.jsbundle")).size, at: new Date().toISOString() };
  save(`${dir}/meta.json`, meta); return meta;
}

// ---- chạy trên simulator
const install = (d, app) => out("xcrun", ["simctl", "install", d.udid, app]);
const uninstall = (d) => spawnSync("xcrun", ["simctl", "uninstall", d.udid, m.C.bundleId]);
function flow(d, file, label) {
  if (!fs.existsSync(file)) die(`không thấy flow ${file}`, null, 2);
  const r = spawnSync("maestro", ["--device", d.udid, "test", "-e", `APP_ID=${m.C.bundleId}`, file], { encoding: "utf8", maxBuffer: 1 << 28 });
  const log = `.work/release/${path.basename(file, ".yaml")}.log`; fs.mkdirSync(".work/release", { recursive: true }); fs.writeFileSync(log, strip(`${r.stdout ?? ""}${r.stderr ?? ""}`)); m.cleanRecordings(d);
  if (r.status === 0) { say(`✅ ${label} (${d.name})`); return null; }
  const lines = strip(`${r.stdout ?? ""}\n${r.stderr ?? ""}`).split("\n").map((l) => l.trim()).filter(Boolean), hit = lines.filter((l) => /FAILED|Assertion is false|Exception|Failed to/.test(l)).slice(0, 2);
  return `${label} đỏ trên ${d.name}: ${(hit.length ? hit : lines.slice(-2)).join(" | ")}. Log: ${log}`;
}
/** Đếm dữ liệu trong container của app: số dòng từng bảng, số file từng thư mục. */
function count(d) {
  spawnSync("xcrun", ["simctl", "terminate", d.udid, m.C.bundleId]);
  const root = out("xcrun", ["simctl", "get_app_container", d.udid, m.C.bundleId, "data"]).trim(), n = {};
  for (const [db, tables] of Object.entries(R.data.tables ?? {})) for (const t of tables) {
    try { n[`bảng ${t}`] = Number(out("sqlite3", [path.join(root, db), `SELECT COUNT(*) FROM "${t.replace(/"/g, "")}"`])); } catch { n[`bảng ${t}`] = -1; }
  }
  for (const dir of R.data.dirs ?? []) { const p = path.join(root, dir); n[`file ${dir}`] = fs.existsSync(p) ? fs.readdirSync(p, { recursive: true, withFileTypes: true }).filter((f) => f.isFile()).length : -1; }
  return n;
}
function upgrade(d, oldApp, newApp) {
  uninstall(d); install(d, oldApp);
  let e = flow(d, R.seed, "tạo dữ liệu trên bản cũ"); if (e) return [e];
  const before = count(d), bad = [];
  for (const [k, v] of Object.entries(before)) if (v <= 0) bad.push(`bản cũ không có dữ liệu ở '${k}' (${v}), nên không chứng minh được gì; sửa flow ${R.seed} hoặc mục 'data'`);
  if (bad.length) return bad;
  install(d, newApp); // cài đè, không gỡ
  e = flow(d, R.verify, "mở bản mới, tìm lại dữ liệu"); if (e) bad.push(e);
  const after = count(d);
  for (const [k, v] of Object.entries(before)) {
    if (after[k] >= v) say(`✅ ${k}: ${v} → ${after[k]}`);
    else if (R.allowedLoss?.[k]) say(`ℹ️  ${k}: ${v} → ${after[k]}, người dùng đã duyệt: ${R.allowedLoss[k]}`);
    else bad.push(`mất dữ liệu ở '${k}': ${v} → ${after[k]}`);
  }
  return bad;
}

// ---- các cổng
function staticProblems(commit) {
  const bad = [], show = (f) => { try { return out("git", ["show", `${commit}:${f}`]); } catch { return null; } };
  const envText = show(R.envFile) ?? (fs.existsSync(R.envFile) ? fs.readFileSync(R.envFile, "utf8") : ""), env = {};
  for (const l of envText.split("\n")) { const x = l.match(/^\s*(?:export\s+)?([A-Za-z_]\w*)\s*=\s*(.*?)\s*$/); if (x) env[x[1]] = x[2].replace(/^(['"])(.*)\1$/, "$2"); }
  // Không in giá trị, vì có thể là khoá.
  for (const [k, re] of Object.entries(R.envRules)) if (!new RegExp(re).test(env[k] ?? "")) bad.push(`${R.envFile}: ${k} ${env[k] ? "có giá trị không hợp cho bản phát hành" : "đang trống"} (cần khớp /${re}/)`);
  for (const [kind, p] of Object.entries(R.crash).filter(([, p]) => p.file)) { const text = show(p.file); if (!text || !new RegExp(p.match).test(text)) bad.push(`chưa có báo crash loại '${kind}' (không thấy /${p.match}/ trong ${p.file})`); }
  // Nhiều công cụ báo crash bị tắt được từ xa: code đã bật mà vẫn không gửi gì.
  if (R.crash.remote && spawnSync("bash", ["-c", R.crash.remote], { env: { ...process.env, ...env }, stdio: "ignore" }).status !== 0) bad.push("công cụ báo crash đang tắt trên dashboard (lệnh crash.remote không đạt)");
  const files = git("ls-tree", "-r", "--name-only", commit).filter((f) => /(^|\/)package\.json$|\.(sh|ya?ml)$/.test(f) && !f.includes("node_modules/"));
  for (const f of files) if (/\beas(-cli(@\S+)?)?\s+update\b/.test(show(f) ?? "")) bad.push(`${f} gọi 'eas update'; harness cấm OTA`);
  const notes = show(R.notes); if (!notes) bad.push(`chưa có ${R.notes} trong commit`); else if (/\{\{/.test(notes)) bad.push(`${R.notes} còn chỗ chưa điền`);
  return bad;
}
async function storeProblems(cfg, info) {
  const bad = [];
  if (cfg.bundleId !== m.C.bundleId) bad.push(`bundle ID trong app là '${cfg.bundleId}', cấu hình là '${m.C.bundleId}'`);
  if (!/^\d+(\.\d+)*$/.test(cfg.build)) bad.push("app.json chưa có ios.buildNumber hợp lệ");
  if (info.live && cmpVer(cfg.version, info.live.version) <= 0) bad.push(`version ${cfg.version} không lớn hơn bản trên store (${info.live.version})`);
  if (await findBuild(cfg.version, cfg.build)) bad.push(`build ${cfg.version} (${cfg.build}) đã có trên App Store Connect; tăng ios.buildNumber`);
  return bad;
}
function pickIpad() { return m.device("ipad"); }
async function check() {
  const dirty = git("status", "--porcelain", "--untracked-files=no"); if (dirty.length) say(`⚠️  Có thay đổi chưa commit, sẽ KHÔNG nằm trong bản phát hành: ${dirty.map((l) => l.slice(3)).join(", ")}`);
  const commit = commitOf("HEAD"), info = await storeInfo(), bad = staticProblems(commit);
  say(`App: ${info.name} (${m.C.bundleId}), team ${R.teamId}. Trên store: ${info.live ? `${info.live.version} (${info.live.build})` : "chưa có"}`);
  m.lock(); const d = m.device("main"), app = simApp(commit, d);
  bad.push(...(await storeProblems(app, info)));
  uninstall(d); install(d, app.app); let e = flow(d, R.smoke, "smoke bản Release"); if (e) bad.push(e);
  if (app.tablet) { const p = pickIpad(); uninstall(p); install(p, app.app); e = flow(p, R.smoke, "smoke trên iPad"); if (e) bad.push(e); uninstall(p); }
  if (info.live) {
    const base = ledger().find((r) => r.version === info.live.version && r.build === info.live.build && r.commit);
    if (!base) bad.push(`chưa biết commit của bản trên store ${info.live.version} (${info.live.build}). Chạy: node scripts/release.mjs baseline <commit>`);
    else bad.push(...upgrade(d, simApp(base.commit, d, R.baselineEnv).app, app.app));
  } else say("ℹ️  App chưa lên store lần nào, bỏ qua thử nâng cấp");
  uninstall(d); // để mobile.mjs cài lại dev build
  save(path.join(STORE, "checks", `${commit.slice(0, 12)}.json`), { commit, version: app.version, build: app.build, live: info.live, ok: !bad.length, problems: bad, at: new Date().toISOString() });
  if (bad.length) { for (const b of bad) say(`❌ ${b}`); m.finish(1); }
  say(`✅ ${app.version} (${app.build}) tại ${commit.slice(0, 12)} qua mọi cổng`);
}
async function baseline(ref) {
  const commit = commitOf(ref), info = await storeInfo(); if (!info.live) die("app chưa có bản nào trên store");
  m.lock(); const app = simApp(commit, m.device("main"), R.baselineEnv);
  if (app.version !== info.live.version || app.build !== info.live.build) die(`commit này là ${app.version} (${app.build}), bản trên store là ${info.live.version} (${info.live.build})`, "tìm commit khác");
  mark(app.version, app.build, { commit }); uninstall(m.device("main"));
  say(`✅ Bản cũ để thử nâng cấp: ${app.version} (${app.build}) = ${commit.slice(0, 12)}, JS ${app.jsBytes} byte`);
}

// ---- lệnh có tác động ra ngoài
function permit(id, cmd, dry) {
  const t = m.task(id); if (dry) return;
  const text = (f) => (fs.existsSync(`${t.dir}/${f}`) ? fs.readFileSync(`${t.dir}/${f}`, "utf8") : "");
  if (t.kind !== "operation") die(`task '${id}' là '${t.kind}', cần 'operation'`, `bash scripts/task.sh new <id> operation`);
  if (!new RegExp(`^command:.*release\\.mjs ${cmd} ${id}\\s*$`, "m").test(text("ops.md"))) die(`ops.md không ghi đúng lệnh này`, `command: node scripts/release.mjs ${cmd} ${id}`);
  if (!text("ran.md")) die("task chưa được duyệt để chạy", `bash scripts/task.sh start ${id}`);
  const once = `${t.dir}/release-ran.md`; if (fs.existsSync(once)) die("lệnh này đã chạy một lần", "xem 'release.mjs status' trước; muốn chạy lại thì mở task mới");
  fs.writeFileSync(once, `${cmd} ${new Date().toISOString()}\n`);
}
async function upload(id, dry) {
  const commit = commitOf("HEAD"), c = json(path.join(STORE, "checks", `${commit.slice(0, 12)}.json`), null);
  if (!c?.ok) die(`commit ${commit.slice(0, 12)} chưa qua cổng`, "node scripts/release.mjs check");
  const info = await storeInfo(); checkout(commit); const cfg = appConfig(), bad = [...staticProblems(commit), ...(await storeProblems(cfg, info))];
  if ((info.live?.version ?? null) !== (c.live?.version ?? null)) bad.push("bản trên store đã đổi sau khi kiểm; chạy lại check");
  if (bad.length) { for (const b of bad) say(`❌ ${b}`); m.finish(1); }
  say(`Upload ${info.name} ${cfg.version} (${cfg.build}), commit ${commit.slice(0, 12)}, team ${R.teamId}, app ${R.ascAppId}\nLệnh: ${R.upload}`);
  if (dry) return say("Chạy thử: chưa upload gì");
  permit(id, "upload", dry);
  const r = spawnSync("bash", ["-c", `set -euo pipefail; ${R.upload}`], { cwd: SRC, env: { ...process.env, TEAM_ID: R.teamId, ASC_KEY_ID: R.ascKeyId, ASC_ISSUER_ID: R.ascIssuerId, ASC_KEY_PATH: home(R.ascKeyPath) }, stdio: "inherit" });
  if (r.status !== 0) die("lệnh upload báo lỗi", "KHÔNG chạy lại ngay: xem App Store Connect đã nhận build chưa");
  mark(cfg.version, cfg.build, { commit, uploadedAt: new Date().toISOString() });
  const tag = `ios-v${cfg.version}-b${cfg.build}`; spawnSync("git", ["tag", tag, commit]);
  say(`✅ Đã upload, gắn tag ${tag} (chưa push). Chờ Apple xử lý, rồi người dùng mua thử trên máy thật.`);
}
const last = () => ledger().filter((r) => r.uploadedAt).sort((a, b) => a.uploadedAt.localeCompare(b.uploadedAt)).at(-1) ?? die("chưa upload bản nào bằng release.mjs");
function purchaseOk(words) { if (!words.trim()) die("thiếu lời người dùng", null, 2); const r = last(); mark(r.version, r.build, { purchaseOk: words }); say(`✅ Đã ghi cho ${r.version} (${r.build})`); }
async function submit(id, dry) {
  const r = last(), info = await storeInfo();
  if (!r.purchaseOk) die(`chưa có xác nhận mua thử trên máy thật cho ${r.version} (${r.build})`, 'node scripts/release.mjs purchase-ok "<nguyên văn lời người dùng>"');
  const b = await findBuild(r.version, r.build); if (!b) die("App Store Connect chưa thấy build này", "chờ Apple xử lý xong");
  if (b.attributes.processingState !== "VALID") die(`build đang ở trạng thái ${b.attributes.processingState}`, "chờ tới VALID");
  const notes = JSON.parse(out("git", ["show", `${r.commit}:${R.notes}`]));
  let v = info.versions.find((x) => x.version === r.version); if (v && !EDITABLE.includes(v.state)) die(`version ${r.version} đang ở trạng thái ${v.state}, không gửi được`);
  const locs = v ? (await asc("GET", `/v1/appStoreVersions/${v.id}/appStoreVersionLocalizations?limit=50`)).data : [];
  const lack = locs.map((l) => l.attributes.locale).filter((l) => !notes[l]); if (lack.length) die(`${R.notes} thiếu ngôn ngữ: ${lack.join(", ")}`);
  say(`Gửi duyệt ${info.name} ${r.version} (${r.build}): người dùng tự bấm phát hành sau khi duyệt${info.live ? ", phát hành dần 7 ngày" : ""}`);
  permit(id, "submit", dry);
  const write = async (what, ...a) => { say(`${dry ? "  sẽ" : "  "} ${what}`); return dry ? { data: { id: "thử" } } : asc(...a); };
  const rel = (type, i) => ({ data: { type, id: i } });
  if (!v) v = (await write(`tạo version ${r.version}`, "POST", "/v1/appStoreVersions", { data: { type: "appStoreVersions", attributes: { platform: "IOS", versionString: r.version, releaseType: "MANUAL" }, relationships: { app: rel("apps", R.ascAppId) } } })).data;
  else await write("đặt chế độ tự bấm phát hành", "PATCH", `/v1/appStoreVersions/${v.id}`, { data: { type: "appStoreVersions", id: v.id, attributes: { releaseType: "MANUAL" } } });
  await write(`gắn build ${r.build}`, "PATCH", `/v1/appStoreVersions/${v.id}/relationships/build`, rel("builds", b.id));
  if (info.live) {
    const l = dry && !locs.length ? Object.keys(notes).map((k) => ({ id: "thử", attributes: { locale: k } })) : locs.length ? locs : (await asc("GET", `/v1/appStoreVersions/${v.id}/appStoreVersionLocalizations?limit=50`)).data;
    for (const x of l) { if (!notes[x.attributes.locale]) die(`${R.notes} thiếu ngôn ngữ ${x.attributes.locale}`); await write(`ghi "có gì mới" (${x.attributes.locale})`, "PATCH", `/v1/appStoreVersionLocalizations/${x.id}`, { data: { type: "appStoreVersionLocalizations", id: x.id, attributes: { whatsNew: notes[x.attributes.locale] } } }); }
    const ph = dry ? null : (await asc("GET", `/v1/appStoreVersions/${v.id}?include=appStoreVersionPhasedRelease`)).included?.[0];
    if (!ph) await write("bật phát hành dần", "POST", "/v1/appStoreVersionPhasedReleases", { data: { type: "appStoreVersionPhasedReleases", attributes: { phasedReleaseState: "INACTIVE" }, relationships: { appStoreVersion: rel("appStoreVersions", v.id) } } });
  }
  const s = (await write("mở lần gửi duyệt", "POST", "/v1/reviewSubmissions", { data: { type: "reviewSubmissions", attributes: { platform: "IOS" }, relationships: { app: rel("apps", R.ascAppId) } } })).data;
  await write("thêm version vào lần gửi", "POST", "/v1/reviewSubmissionItems", { data: { type: "reviewSubmissionItems", relationships: { reviewSubmission: rel("reviewSubmissions", s.id), appStoreVersion: rel("appStoreVersions", v.id) } } });
  await write("gửi Apple", "PATCH", `/v1/reviewSubmissions/${s.id}`, { data: { type: "reviewSubmissions", id: s.id, attributes: { submitted: true } } });
  if (dry) return say("Chạy thử: chưa ghi gì lên App Store Connect");
  mark(r.version, r.build, { submittedAt: new Date().toISOString() }); say("✅ Đã gửi duyệt. Khi Apple duyệt xong, người dùng tự bấm phát hành trong App Store Connect.");
}
async function phased() {
  const info = await storeInfo(), v = info.live; if (!v) return { info };
  const r = await asc("GET", `/v1/appStoreVersions/${v.id}?include=appStoreVersionPhasedRelease`);
  return { info, v, p: r.included?.find((x) => x.type === "appStoreVersionPhasedReleases") };
}
async function setPhase(id, cmd, dry) {
  const { v, p } = await phased(), from = cmd === "pause" ? "ACTIVE" : "PAUSED";
  if (p?.attributes.phasedReleaseState !== from) die(`không ${cmd} được: phát hành dần đang là ${p?.attributes.phasedReleaseState ?? "không có"}`);
  say(`${cmd} phát hành dần của ${v.version}, đang ở ngày ${p.attributes.currentDayNumber}`); if (dry) return say("Chạy thử: chưa đổi gì");
  permit(id, cmd, dry);
  await asc("PATCH", `/v1/appStoreVersionPhasedReleases/${p.id}`, { data: { type: "appStoreVersionPhasedReleases", id: p.id, attributes: { phasedReleaseState: cmd === "pause" ? "PAUSED" : "ACTIVE" } } });
  say("✅ Xong");
}
async function status() {
  const { info, v, p } = await phased();
  for (const x of info.versions.slice(0, 4)) say(`${x.version} (${x.build ?? "chưa gắn build"}): ${x.state}`);
  if (!p) return say("Không có phát hành dần");
  const a = p.attributes; say(`Phát hành dần ${v.version}: ${a.phasedReleaseState}, ngày ${a.currentDayNumber ?? "-"}/7, bắt đầu ${a.startDate ?? "-"}`);
  if (a.phasedReleaseState === "ACTIVE") say("Phải kiểm: event của version mới đã về (24 giờ); crash, review mới, event (ngày 1 và ngày 3). Bất thường thì báo người dùng, đừng tự tạm dừng.");
}

const argv = process.argv.slice(2), dry = argv.includes("--dry-run"), [cmd, ...a] = argv.filter((x) => x !== "--dry-run");
const arity = { live: 0, baseline: 1, check: 0, upload: 1, "purchase-ok": 1, submit: 1, pause: 1, resume: 1, status: 0 };
if (!(cmd in arity) || a.length !== arity[cmd]) { console.error(fs.readFileSync(fileURLToPath(import.meta.url), "utf8").split("\n").slice(1, 10).map((l) => l.slice(3)).join("\n")); process.exit(2); }
for (const s of ["SIGINT", "SIGTERM"]) process.on(s, () => m.finish(1));
config();
try {
  if (cmd === "live") { const i = await storeInfo(); say(i.live ? `${i.name}: ${i.live.version} (${i.live.build})` : `${i.name}: chưa có bản trên store`); }
  else if (cmd === "baseline") await baseline(a[0]);
  else if (cmd === "check") await check();
  else if (cmd === "upload") await upload(a[0], dry);
  else if (cmd === "purchase-ok") purchaseOk(a[0]);
  else if (cmd === "submit") await submit(a[0], dry);
  else if (cmd === "status") await status();
  else await setPhase(a[0], cmd, dry);
} catch (e) { die(`${e.message.split("\n")[0]}${e.stderr ? `: ${String(e.stderr).trim().slice(0, 300)}` : ""}`); }
m.finish(0);
