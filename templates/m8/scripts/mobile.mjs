#!/usr/bin/env node
// Chạy app thật trên iOS simulator và lưu bằng chứng cho docs/WORKFLOW.md. Exit 0 = được; 1 = còn thiếu hoặc chạy đỏ; 2 = gọi sai.
//   mobile.mjs doctor                       kiểm cấu hình, package Expo, danh sách event
//   mobile.mjs build                        build dev build khi phần native đổi, cài lên hai máy
//   mobile.mjs smoke <id>                   chạy flow smoke
//   mobile.mjs run <id> <flow.yaml>         chạy một flow trên máy chính
//   mobile.mjs shot <id> <tên> <flow.yaml>  chạy flow tới màn hình cần xem, rồi chụp trên cả hai máy
//   mobile.mjs gate <id>                    kiểm đủ bằng chứng chưa (task.sh check <id> done tự gọi)
//   mobile.mjs stop                         tắt Metro và simulator do script mở
import { execFileSync, spawn, spawnSync } from "node:child_process";
import { createHash } from "node:crypto";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";

const ROOT = fs.realpathSync(path.join(path.dirname(fileURLToPath(import.meta.url)), ".."));
process.chdir(ROOT);
const STATE = ".work/mobile", METRO_LOG = `${STATE}/metro.log`, METRO_PID = `${STATE}/metro.json`, BUILT = `${STATE}/build.json`;
const CASES = ["success", "cancel", "error", "restore", "expired"];
const LOCK = path.join(os.tmpdir(), "harness-mobile.lock");
const cleanups = [];

const say = (s) => console.log(s);
function finish(code) { for (const f of cleanups.splice(0)) try { f(); } catch {} process.exit(code); }
function die(msg, fix, code = 1) { console.error(`❌ ${msg}`); if (fix) console.error(`   → ${fix}`); finish(code); }
const sha = (d) => createHash("sha256").update(d).digest("hex");
const json = (f, d) => (fs.existsSync(f) ? JSON.parse(fs.readFileSync(f, "utf8")) : d);
const save = (f, d) => { fs.mkdirSync(path.dirname(f), { recursive: true }); fs.writeFileSync(f, JSON.stringify(d, null, 2) + "\n"); };
const out = (cmd, args, opt = {}) => execFileSync(cmd, args, { encoding: "utf8", maxBuffer: 1 << 28, stdio: ["ignore", "pipe", "pipe"], ...opt });
const git = (...a) => out("git", ["-c", "core.quotepath=off", ...a]).split("\n").filter(Boolean);
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

// ---- cấu hình
let C;
function config() {
  if (!fs.existsSync("mobile.config.json")) die("thiếu mobile.config.json", "chép từ templates/m8/ rồi điền", 2);
  try { C = json("mobile.config.json"); } catch (e) { die(`mobile.config.json hỏng: ${e.message}`, "sửa JSON", 2); }
  const miss = ["bundleId", "devices.main", "devices.small", "app", "ui", "money", "smoke", "events", "build"].filter((k) => !k.split(".").reduce((o, p) => o?.[p], C));
  if (miss.length) die(`mobile.config.json thiếu: ${miss.join(", ")}`, "xem docs/MOBILE.md", 2);
}
const under = (f, list) => list.some((p) => (p.includes("*") ? path.matchesGlob(f, p) : f === p || f.startsWith(p.replace(/\/$/, "") + "/")));
const isTest = (f) => /(^|\/)__tests__\/|\.(test|spec)\.[jt]sx?$/.test(f);
const isApp = (f) => under(f, C.app) && !isTest(f) && !f.endsWith(".md");
/** Dấu vân tay của code app hiện tại. Bằng chứng chỉ có giá trị khi dấu này chưa đổi. */
function appHash() {
  const files = git("ls-files", "-co", "--exclude-standard", "--", ":/").filter((f) => (isApp(f) || f === "mobile.config.json" || f === C.events) && fs.existsSync(f) && fs.statSync(f).isFile());
  if (!files.length) die("không có file nào khớp 'app' trong mobile.config.json", "sửa danh sách 'app'", 2);
  return sha([...new Set(files)].sort().map((f) => `${f}\0${sha(fs.readFileSync(f))}`).join("\n")).slice(0, 16);
}
const fingerprint = () => JSON.parse(out("npx", ["fingerprint", "fingerprint:generate", "--platform", "ios"])).hash;

// ---- task và bằng chứng
function task(id) {
  if (!/^[A-Za-z0-9_-][A-Za-z0-9._-]*$/.test(id ?? "")) die("thiếu hoặc sai <id>", "dùng id đã mở bằng task.sh new", 2);
  const dir = `.work/${id}`;
  if (!fs.existsSync(`${dir}/task.md`)) die(`không thấy ${dir}/task.md`, `bash scripts/task.sh new ${id} <loại>`);
  const field = (f, k) => (fs.existsSync(f) ? fs.readFileSync(f, "utf8").match(new RegExp(`^${k}:[ \\t]*(.*)$`, "m"))?.[1].trim() : "") || "";
  return { id, dir, ev: `${dir}/mobile/evidence.json`, shots: `${dir}/mobile/shots.md`, kind: field(`${dir}/task.md`, "kind"), risk: field(`${dir}/task.md`, "risk"), base: field(`${dir}/base.md`, "commit") || field(`${dir}/task.md`, "base") };
}
function record(t, key, item) {
  const ev = json(t.ev, { runs: [], shots: [] });
  const same = key === "runs" ? (r) => r.flow === item.flow && r.device === item.device : (s) => s.file === item.file;
  ev[key] = [...ev[key].filter((x) => !same(x)), item];
  save(t.ev, ev);
}

// ---- simulator
function lock() {
  for (let i = 0; i < 2; i++) {
    try { fs.writeFileSync(LOCK, String(process.pid), { flag: "wx" }); cleanups.push(() => fs.rmSync(LOCK, { force: true })); return; } catch {}
    const pid = Number(fs.readFileSync(LOCK, "utf8"));
    try { process.kill(pid, 0); } catch { fs.rmSync(LOCK, { force: true }); continue; }
    die(`simulator đang được tiến trình ${pid} dùng`, "chờ nó xong rồi chạy lại; hai phiên không chạy chung simulator được");
  }
}
function device(role) {
  const spec = C.devices[role] ?? die(`mobile.config.json chưa có devices.${role}`, "thêm tên simulator");
  const [name, want] = spec.split("@");
  const all = Object.entries(JSON.parse(out("xcrun", ["simctl", "list", "devices", "available", "-j"])).devices)
    .flatMap(([rt, ds]) => ds.map((d) => ({ ...d, os: rt.match(/iOS-(.+)$/)?.[1].replace(/-/g, ".") })))
    .filter((d) => d.os && d.name === name && (!want || d.os === want))
    .sort((a, b) => b.os.localeCompare(a.os, "en", { numeric: true }));
  const d = all[0] ?? die(`không có simulator '${spec}'`, "xem 'xcrun simctl list devices available' rồi sửa 'devices'");
  if (d.state !== "Booted") {
    out("xcrun", ["simctl", "bootstatus", d.udid, "-b"]);
    save(`${STATE}/booted.json`, [...new Set([...json(`${STATE}/booted.json`, []), d.udid])]);
  }
  return d;
}
const container = (d) => { try { return out("xcrun", ["simctl", "get_app_container", d.udid, C.bundleId, "app"]).trim(); } catch { return ""; } };
/** XCTest quay video mỗi lần Maestro chạy và không tự xoá; để lâu tốn hàng chục GB. */
function cleanRecordings(d) {
  const base = path.join(os.homedir(), "Library/Developer/CoreSimulator/Devices", d.udid, "data/Containers/Data/InternalDaemon");
  if (!fs.existsSync(base)) return;
  for (const c of fs.readdirSync(base)) {
    let id = ""; try { id = out("plutil", ["-extract", "MCMMetadataIdentifier", "raw", path.join(base, c, ".com.apple.mobile_container_manager.metadata.plist")]).trim(); } catch {}
    const a = path.join(base, c, "Attachments");
    if (id === "com.apple.testmanagerd" && fs.existsSync(a)) for (const f of fs.readdirSync(a)) fs.rmSync(path.join(a, f), { recursive: true, force: true });
  }
}
function build() {
  const main = device("main"), small = device("small"); let fp = fingerprint();
  const b = json(BUILT, {});
  if (b.fingerprint === fp && fs.existsSync(b.app)) say(`✅ Phần native không đổi, dùng lại bản đã build (${fp.slice(0, 12)})`);
  else {
    say(`Phần native đã đổi, đang build (vài phút). Log: ${STATE}/build.log`);
    fs.mkdirSync(STATE, { recursive: true });
    const log = fs.openSync(`${STATE}/build.log`, "w");
    const r = spawnSync("bash", ["-c", `set -euo pipefail; ${C.build}`], { env: { ...process.env, ...C.env, UDID: main.udid }, stdio: ["ignore", log, log] });
    if (r.status !== 0) die("build hỏng", `đọc cuối file ${STATE}/build.log`);
    const src = container(main) || die("build xong nhưng máy chính chưa có app", "lệnh 'build' phải cài app lên $UDID, và 'bundleId' phải đúng");
    const app = `${STATE}/app/${path.basename(src)}`;
    fs.rmSync(`${STATE}/app`, { recursive: true, force: true }); fs.mkdirSync(`${STATE}/app`);
    out("cp", ["-cR", src, app]);
    fp = fingerprint();
    save(BUILT, { fingerprint: fp, app, at: new Date().toISOString() });
    say(`✅ Đã build ${fp.slice(0, 12)}`);
  }
  for (const d of [main, small]) { out("xcrun", ["simctl", "install", d.udid, json(BUILT).app]); say(`✅ Đã cài lên ${d.name} (iOS ${d.os})`); }
}

// ---- Metro
const alive = (pid) => { try { process.kill(pid, 0); return true; } catch { return false; } };
async function metroRoot(port) {
  try { const r = await fetch(`http://127.0.0.1:${port}/status`, { signal: AbortSignal.timeout(3000) }); await r.text(); return r.headers.get("x-react-native-project-root") ?? "?"; } catch { return null; }
}
async function metro() {
  const port = C.port ?? 8081, want = sha(JSON.stringify(C.env ?? {})), m = json(METRO_PID, {});
  let root = await metroRoot(port);
  if (root && m.pid && alive(m.pid)) {
    if (m.env === want && fs.realpathSync(root) === ROOT) return;
    stopMetro(); for (let i = 0; i < 20 && (await metroRoot(port)); i++) await sleep(500);
    root = await metroRoot(port);
  }
  if (root) die(`cổng ${port} đang có Metro khác (${root})`, "tắt Metro đó; script phải tự mở để chắc app chạy đúng code và biến môi trường của repo này");
  fs.mkdirSync(STATE, { recursive: true });
  const log = fs.openSync(METRO_LOG, "w");
  // Không đặt CI=1: Metro sẽ ngừng theo dõi file và app chạy code cũ.
  const env = { ...process.env, ...C.env }; delete env.CI;
  const p = spawn("npx", ["expo", "start", "--port", String(port)], { env, detached: true, stdio: ["ignore", log, log] });
  p.unref(); save(METRO_PID, { pid: p.pid, env: want });
  for (let i = 0; i < 120; i++) { if (await metroRoot(port)) return; if (!alive(p.pid)) break; await sleep(500); }
  die("Metro không mở được", `đọc ${METRO_LOG}`);
}
function stopMetro() { const m = json(METRO_PID, {}); if (m.pid && alive(m.pid)) try { process.kill(-m.pid, "SIGTERM"); } catch {} fs.rmSync(METRO_PID, { force: true }); }

// ---- log của app: lỗi JS và event
const strip = (s) => s.replace(/\x1b\[[0-9;]*m/g, "");
function readLog(from) {
  const text = strip(fs.readFileSync(METRO_LOG).subarray(from).toString("utf8"));
  const events = [], errors = [], ignore = (C.ignoreErrors ?? []).map((r) => new RegExp(r));
  for (const line of text.split("\n")) {
    const e = line.match(/\[event\] (\{.*\})\s*$/);
    if (e) { try { events.push(JSON.parse(e[1])); } catch { errors.push(`dòng event hỏng: ${line.trim().slice(0, 160)}`); } continue; }
    if (/^\s*(ERROR\b|iOS Bundling failed|Unable to resolve)/.test(line) && !ignore.some((r) => r.test(line))) errors.push(line.trim().slice(0, 200));
  }
  return { events, errors };
}
function eventProblems(flow, events) {
  const spec = json(C.events, null) ?? die(`thiếu ${C.events}`, "tạo từ templates/m8/docs/events.json", 2), bad = [];
  for (const e of events) {
    const s = spec.events[e.name];
    if (!s) { bad.push(`event lạ '${e.name}', không có trong ${C.events}`); continue; }
    const miss = (s.props ?? []).filter((p) => e.props?.[p] === undefined || e.props[p] === null);
    if (miss.length) bad.push(`event '${e.name}' thiếu thuộc tính: ${miss.join(", ")}`);
  }
  for (const [name, n] of Object.entries(spec.flows?.[flow] ?? {})) {
    const got = events.filter((e) => e.name === name).length;
    if (got !== n) bad.push(`event '${name}' bắn ${got} lần, cần đúng ${n}${got > n ? " (bắn trùng?)" : ""}`);
  }
  return [...new Set(bad)];
}

// ---- chạy flow
const rel = (f) => { const p = path.relative(ROOT, path.resolve(f ?? "")); if (!f || p.startsWith("..") || !fs.existsSync(p)) die(`không thấy flow '${f ?? ""}'`, "ghi đường dẫn tính từ gốc project", 2); return p; };
async function ready() {
  lock(); await metro();
  const b = json(BUILT, {});
  if (!b.fingerprint || !fs.existsSync(b.app)) die("chưa có dev build", "node scripts/mobile.mjs build");
  if (b.fingerprint !== fingerprint()) die("phần native đã đổi sau lần build cuối (package, app.json hoặc plugin)", "node scripts/mobile.mjs build");
}
async function runFlow(t, flow, role, snap) {
  const d = device(role), hash = appHash();
  // Bản Release (release.mjs cài) có sẵn main.jsbundle và không đọc code từ Metro, nên phải thay bằng dev build.
  const inst = container(d);
  if (!inst || fs.existsSync(path.join(inst, "main.jsbundle"))) { if (inst) out("xcrun", ["simctl", "uninstall", d.udid, C.bundleId]); out("xcrun", ["simctl", "install", d.udid, json(BUILT).app]); }
  const from = fs.statSync(METRO_LOG).size, logFile = `${t.dir}/mobile/${path.basename(flow, ".yaml")}-${role}.log`;
  fs.mkdirSync(path.dirname(logFile), { recursive: true });
  say(`▶ ${flow} trên ${d.name} (iOS ${d.os})`);
  const r = spawnSync("maestro", ["--device", d.udid, "test", "-e", `APP_ID=${C.bundleId}`, flow], { encoding: "utf8", maxBuffer: 1 << 28 });
  // Chụp trước khi ghi file vào repo: Metro thấy file đổi thì hiện banner "Refreshing..." che đầu màn hình.
  if (snap && r.status === 0) out("xcrun", ["simctl", "io", d.udid, "screenshot", snap]);
  fs.writeFileSync(logFile, strip(`${r.stdout ?? ""}${r.stderr ?? ""}`));
  await sleep(500); // log cuối của app về Metro trễ một nhịp
  const { events, errors } = readLog(from), problems = [];
  if (r.status !== 0) {
    const lines = strip(`${r.stdout ?? ""}\n${r.stderr ?? ""}`).split("\n").map((l) => l.trim()).filter(Boolean), hit = lines.filter((l) => /FAILED|Assertion is false|Exception|Failed to/.test(l)).slice(0, 2);
    problems.push(`flow đỏ: ${(hit.length ? hit : lines.slice(-2)).join(" | ") || "xem log"}`);
  }
  problems.push(...[...new Set(errors)].slice(0, 5).map((e) => `lỗi JS: ${e}`), ...eventProblems(flow, events));
  if (appHash() !== hash) problems.push("code app đổi trong lúc chạy flow; chạy lại");
  cleanRecordings(d);
  record(t, "runs", { flow, flowSha: sha(fs.readFileSync(flow)), device: role, hash, ok: problems.length === 0, problems, events: events.map((e) => e.name), at: new Date().toISOString() });
  if (problems.length) { for (const p of problems) say(`❌ ${p}`); say(`   Log: ${logFile}`); } else say(`✅ Xanh, ${events.length} event`);
  return { d, hash, ok: problems.length === 0 };
}
async function shot(t, name, flow) {
  if (!/^[a-z0-9-]+$/.test(name ?? "")) die("tên ảnh chỉ dùng a-z, 0-9, '-'", "ví dụ: paywall-loi", 2);
  let ok = true;
  for (const role of ["main", "small"]) {
    const tmp = path.join(os.tmpdir(), `harness-shot-${process.pid}-${role}.png`); cleanups.push(() => fs.rmSync(tmp, { force: true }));
    const r = await runFlow(t, flow, role, tmp); ok &&= r.ok; if (!r.ok) continue;
    const file = `${t.dir}/mobile/${name}-${role}.png`;
    fs.copyFileSync(tmp, file);
    record(t, "shots", { name, device: role, file, sha: sha(fs.readFileSync(file)), hash: r.hash, at: new Date().toISOString() });
    const row = `| ${name}-${role}.png |`, old = fs.existsSync(t.shots) ? fs.readFileSync(t.shots, "utf8") : "| ảnh | thấy gì (chữ bị cắt, nút bị che, bàn phím, khoảng trống) |\n|---|---|\n";
    // Ảnh mới thì phải xem lại, nên lời ghi cũ bị xoá.
    fs.writeFileSync(t.shots, old.split("\n").filter((l) => l && !l.startsWith(row)).join("\n") + `\n${row}  |\n`);
    say(`📷 ${file}`);
  }
  if (ok) say(`Mở từng ảnh ra xem, rồi ghi điều thấy được vào ${t.shots}`);
  return ok;
}

// ---- cổng
/** File code app mà task đã đổi, tính từ mốc bắt đầu. */
function changedApp(t) {
  let base = t.base;
  if (base) try { git("rev-parse", "--verify", "-q", `${base}^{commit}`); } catch { base = ""; }
  return [...new Set(base ? [...git("diff", "--name-only", "--no-renames", base, "--", ":/"), ...git("ls-files", "-o", "--exclude-standard", "--", ":/")] : git("ls-files", "-co", "--exclude-standard", "--", ":/"))].filter(isApp);
}
function gate(t) {
  const changed = changedApp(t);
  if (!changed.length) return say("✅ mobile: task không đổi code app");
  const hash = appHash(), ev = json(t.ev, { runs: [], shots: [] }), bad = [];
  const passed = (flow) => ev.runs.find((r) => r.flow === flow && r.device === "main" && r.ok && r.hash === hash && fs.existsSync(flow) && r.flowSha === sha(fs.readFileSync(flow)));
  const why = (flow) => { const r = ev.runs.find((x) => x.flow === flow && x.device === "main"); return !r ? "chưa chạy" : !r.ok ? `đỏ: ${r.problems[0]}` : "đã cũ, code app hoặc flow đổi sau khi chạy"; };
  if (!passed(C.smoke)) bad.push([`smoke ${why(C.smoke)}`, `node scripts/mobile.mjs smoke ${t.id}`]);
  const ui = changed.filter((f) => under(f, C.ui));
  if (ui.length) {
    const good = ev.shots.filter((s) => s.hash === hash && fs.existsSync(s.file) && sha(fs.readFileSync(s.file)) === s.sha);
    const names = [...new Set(good.map((s) => s.name))].filter((n) => ["main", "small"].every((d) => good.some((s) => s.name === n && s.device === d)));
    if (!names.length) bad.push([`đổi UI (${ui.slice(0, 3).join(", ")}) nhưng chưa có ảnh của code hiện tại trên cả hai máy`, `node scripts/mobile.mjs shot ${t.id} <tên> <flow tới màn hình đã sửa>`]);
    const notes = fs.existsSync(t.shots) ? fs.readFileSync(t.shots, "utf8") : "";
    for (const n of names) for (const d of ["main", "small"]) if (!notes.split("\n").some((l) => { const c = l.split("|").map((x) => x.trim()); return c[1] === `${n}-${d}.png` && c[2]; })) bad.push([`chưa ghi thấy gì trong ảnh ${n}-${d}.png`, `mở ảnh ra xem rồi điền ${t.shots}`]);
    if (t.kind !== "small" && !ev.runs.some((r) => r.flow !== C.smoke && !r.flow.startsWith(".work/") && passed(r.flow))) bad.push(["chưa có flow nào đi qua hành vi vừa đổi", `viết flow trong e2e/, rồi: node scripts/mobile.mjs run ${t.id} <flow>`]);
  }
  const money = changed.filter((f) => under(f, C.money));
  if (money.length) {
    if (t.risk !== "high") bad.push([`đụng tới tiền (${money.slice(0, 3).join(", ")}) nhưng risk là '${t.risk}'`, "mở lại task với 'high' để có reviewer"]);
    for (const c of CASES) { const f = C.purchaseFlows?.[c]; if (!f) bad.push([`mobile.config.json chưa có purchaseFlows.${c}`, "viết flow cho tình huống này"]); else if (!passed(f)) bad.push([`tình huống mua '${c}' ${why(f)}`, `node scripts/mobile.mjs run ${t.id} ${f}`]); }
  }
  if (!bad.length) return say(`✅ mobile: đủ bằng chứng cho bản ${hash}`);
  for (const [a, b] of bad) { say(`❌ mobile: ${a}`); say(`   → ${b}`); }
  finish(1);
}
function doctor() {
  const bad = [], spec = json(C.events, null);
  if (!spec) bad.push(`thiếu ${C.events}`);
  else {
    const seen = new Set(Object.values(spec.flows ?? {}).flatMap((f) => Object.keys(f).filter((k) => f[k] > 0)));
    for (const [n, e] of Object.entries(spec.events)) if (e.funnel && !seen.has(n)) bad.push(`event phễu '${n}' chưa có flow nào kiểm (mục 'flows' trong ${C.events})`);
    for (const f of Object.keys(spec.flows ?? {})) { if (!fs.existsSync(f)) bad.push(`${C.events} trỏ tới flow không có: ${f}`); for (const n of Object.keys(spec.flows[f])) if (!spec.events[n]) bad.push(`${C.events}: flow ${f} dùng event chưa khai '${n}'`); }
  }
  for (const f of [C.smoke, ...Object.values(C.purchaseFlows ?? {})]) if (!fs.existsSync(f)) bad.push(`không thấy flow ${f}`);
  if (C.money.length) for (const c of CASES) if (!C.purchaseFlows?.[c]) bad.push(`chưa có purchaseFlows.${c}`);
  for (const p of [...C.app, ...C.ui, ...C.money]) if (!git("ls-files", "-co", "--exclude-standard", "--", ":/").some((f) => under(f, [p]))) bad.push(`'${p}' trong mobile.config.json không khớp file nào`);
  const r = spawnSync("npx", ["expo", "install", "--check"], { encoding: "utf8", env: { ...process.env, CI: "1" } });
  if (r.status !== 0) {
    // Expo ra bản vá liên tục, nên chỉ coi là lỗi khi lệch bản chính (0.x thì tính cả số thứ hai).
    const major = (v) => v.replace(/^[~^]/, "").match(/^0\.\d+|^\d+/)?.[0];
    const rows = [...strip(`${r.stdout}${r.stderr}`).matchAll(/^\s*(\S+)@(\S+) - expected version: (\S+)/gm)], wrong = rows.filter((m) => major(m[2]) !== major(m[3]));
    if (!rows.length) bad.push(`expo install --check hỏng: ${strip(`${r.stderr}${r.stdout}`).trim().slice(0, 200)}`);
    else if (wrong.length) bad.push(`package lệch SDK: ${wrong.map((m) => `${m[1]}@${m[2]}, cần ${m[3]}`).join("; ")}. Sửa: npx expo install --fix`);
    else say(`ℹ️  ${rows.length} package có bản vá mới hơn; không bắt buộc cập nhật`);
  }
  for (const b of bad) say(`❌ ${b}`);
  if (bad.length) finish(1);
  say("✅ Cấu hình mobile ổn");
}

export { ROOT, C, under, appHash, changedApp, say, finish, die, sha, json, save, out, git, strip, config, task, lock, device, container, cleanRecordings, doctor, cleanups };

async function main() {
const [cmd, ...a] = process.argv.slice(2), arity = { doctor: 0, build: 0, stop: 0, smoke: 1, gate: 1, run: 2, shot: 3 };
if (!(cmd in arity) || a.length !== arity[cmd]) { console.error(fs.readFileSync(fileURLToPath(import.meta.url), "utf8").split("\n").slice(1, 9).map((l) => l.slice(3)).join("\n")); process.exit(2); }
for (const s of ["SIGINT", "SIGTERM"]) process.on(s, () => finish(1));
config();
try {
  if (cmd === "doctor") doctor();
  else if (cmd === "gate") gate(task(a[0]));
  else if (cmd === "build") { lock(); build(); }
  else if (cmd === "stop") { stopMetro(); for (const u of json(`${STATE}/booted.json`, [])) spawnSync("xcrun", ["simctl", "shutdown", u]); fs.rmSync(`${STATE}/booted.json`, { force: true }); say("✅ Đã tắt"); }
  else {
    const t = task(a[0]), flow = cmd === "smoke" ? rel(C.smoke) : rel(a.at(-1)); await ready();
    if (!(cmd === "shot" ? await shot(t, a[1], flow) : (await runFlow(t, flow, "main")).ok)) finish(1);
  }
} catch (e) { die(`${e.message.split("\n")[0]}${e.stderr ? `: ${String(e.stderr).trim().slice(0, 300)}` : ""}`); }
finish(0);
}
if (process.argv[1] && fs.realpathSync(process.argv[1]) === fileURLToPath(import.meta.url)) await main();
