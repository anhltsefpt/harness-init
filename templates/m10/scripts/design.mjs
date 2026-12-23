#!/usr/bin/env node
// Giữ giao diện đúng quy chuẩn và đúng bản người dùng đã chọn, theo docs/DESIGN.md. Exit 0 = được; 1 = còn thiếu; 2 = gọi sai.
//   design.mjs lint                              kiểm màu, chữ, bo góc, khoảng cách, icon trong mọi file giao diện
//   design.mjs board <id> <storyboard> "<lời họ>"  người dùng đã duyệt storyboard: đủ khung, bấm gì đi đâu
//   design.mjs noboard <id> "<vì sao>"           tính năng không có màn mới và không đổi luồng
//   design.mjs start <id>                        đã có storyboard chưa (task.sh check <id> build tự gọi)
//   design.mjs pick <id> <bản vẽ> "<lời họ>"     người dùng đã chọn phương án trong file bản vẽ
//   design.mjs same <id> "<vì sao>"              việc lớn nhưng bố cục giữ nguyên
//   design.mjs look <id>                         first-look đã xem ảnh hiện tại và hiểu đúng (.work/<id>/look.md)
//   design.mjs accept <id> "<lời họ>"            người dùng đã xem ảnh app thật và đồng ý
//   design.mjs gate <id>                         kiểm đủ chưa (task.sh check <id> done tự gọi)
import fs from "node:fs";
import { fileURLToPath } from "node:url";
import { C, appHash, changedApp, config, die, finish, git, json, save, say, sha, task, under } from "./mobile.mjs";

const RULES = ["color", "type", "radius", "space", "icon", "emoji", "gradient", "dead"];
const ICON_PACKAGES = /^(lucide-react-native|@expo\/vector-icons|expo-symbols|phosphor-react-native|iconoir-react-native|react-native-vector-icons|react-native-heroicons|@react-native-vector-icons|@tabler\/icons|@hugeicons|@solar-icons|@iconify)/;
const CLICHE = /\b(Sparkles?|Shooting\w*|Magic\w*|Wand\w*|Rocket\w*|Lightning\w*|Bolt|Zap|Robot)\w*\b/;
let D;
function designConfig() {
  D = json("design.config.json", null);
  if (!D) die("thiếu design.config.json", "chép từ templates/m10/ rồi điền", 2);
  const miss = ["theme", "screens", "critical", "iconPackage"].filter((k) => !D[k] || /[{]{2}/.test(JSON.stringify(D[k])));
  if (miss.length) die(`design.config.json chưa điền: ${miss.join(", ")}`, "xem docs/DESIGN.md", 2);
  if (!fs.existsSync(D.theme)) die(`không thấy file theme ${D.theme}`, "tạo theo hướng đã chọn trong docs/DESIGN.md");
  for (const a of D.allow ?? []) if (!a.file || !RULES.includes(a.rule) || !a.why?.trim()) die(`mục 'allow' sai: ${JSON.stringify(a)}`, `cần file, why, và rule là một trong: ${RULES.join(", ")}`, 2);
}

// ---- lint
/** Bỏ comment, giữ nguyên số dòng. */
const code = (f) => fs.readFileSync(f, "utf8").replace(/\/\*[\s\S]*?\*\//g, (m) => m.replace(/[^\n]/g, " ")).replace(/(^|[^:"'`\w])\/\/.*$/gm, "$1");
function theme() {
  const s = code(D.theme), bad = [], block = (n) => s.match(new RegExp(`export const ${n}\\b[^=]*=\\s*\\{([^}]*)\\}`))?.[1];
  const values = (n) => { const b = block(n); if (b === undefined) { bad.push(`${D.theme}: thiếu 'export const ${n} = { … }'`); return []; } return [...b.matchAll(/:\s*(-?\d+(\.\d+)?)/g)].map((m) => Math.abs(Number(m[1]))); };
  const radii = new Set(values("radius").filter((n) => n)), space = new Set([0, 1, ...values("space")]);
  const sizes = new Set([...s.matchAll(/fontSize:\s*(\d+(\.\d+)?)/g)].map((m) => Number(m[1])));
  const min = D.minFontSize ?? 13, maxS = D.maxFontSizes ?? 8, maxR = D.maxRadii ?? 4;
  if (!sizes.size) bad.push(`${D.theme}: không thấy fontSize nào`);
  for (const n of sizes) if (n < min) bad.push(`${D.theme}: cỡ chữ ${n} nhỏ hơn ${min}`);
  if (sizes.size > maxS) bad.push(`${D.theme}: ${sizes.size} cỡ chữ, tối đa ${maxS}`);
  if (radii.size > maxR) bad.push(`${D.theme}: ${radii.size} kiểu bo góc, tối đa ${maxR}`);
  return { bad, space };
}
function lint() {
  const { bad, space } = theme();
  const isTest = (f) => /(^|\/)__tests__\/|\.(test|spec)\.[jt]sx?$/.test(f);
  const files = git("ls-files", "-co", "--exclude-standard", "--", ":/").filter((f) => /\.[jt]sx?$/.test(f) && under(f, C.app) && f !== D.theme && !isTest(f) && fs.existsSync(f));
  for (const f of files) {
    const s = code(f), hit = (rule, i, msg) => { if (!(D.allow ?? []).some((a) => a.file === f && a.rule === rule)) bad.push(`${f}:${s.slice(0, i).split("\n").length}: [${rule}] ${msg}`); };
    const scan = (rule, re, msg) => { for (const m of s.matchAll(re)) { const t = msg(m); if (t) hit(rule, m.index, t); } };
    scan("color", /["'`](#(?:[0-9a-f]{8}|[0-9a-f]{6}|[0-9a-f]{3,4}))["'`]|\b(rgba?|hsla?)\(/gi, (m) => `màu '${m[1] ?? m[2]}' không lấy từ theme`);
    scan("color", /\b(?:\w*[cC]olor|fill|stroke)\s*(?::|=)\s*\{?\s*["']([a-zA-Z]+)["']/g, (m) => !/^(transparent|none|currentColor|inherit)$/.test(m[1]) && `màu '${m[1]}' không lấy từ theme`);
    scan("type", /\b(fontSize|fontFamily|fontWeight|letterSpacing|lineHeight)\s*:\s*["'\d.-]/g, (m) => `${m[1]} ghi thẳng; dùng kiểu chữ trong theme`);
    scan("radius", /\b(border\w*Radius)\s*:\s*(\d+(\.\d+)?)/g, (m) => Number(m[2]) !== 0 && `${m[1]}: ${m[2]} ghi thẳng; dùng radius trong theme`);
    scan("space", /\b((?:padding|margin)\w*|gap|rowGap|columnGap)\s*:\s*(-?\d+(\.\d+)?)/g, (m) => !space.has(Math.abs(Number(m[2]))) && `${m[1]}: ${m[2]} không có trong space của theme`);
    scan("icon", /(?:import|export)\s([^;"']*?)from\s*["']([^"']+)["']|require\(["']([^"']+)["']\)/g, (m) => {
      const p = m[2] ?? m[3]; if (!ICON_PACKAGES.test(p) && p !== D.iconPackage) return "";
      if (p !== D.iconPackage && !p.startsWith(`${D.iconPackage}/`)) return `icon lấy từ '${p}'; app này chỉ dùng '${D.iconPackage}'`;
      const c = `${m[1] ?? ""} ${p.slice(D.iconPackage.length)}`.match(CLICHE); return c && `icon sáo mòn '${c[0]}'`;
    });
    scan("emoji", /\p{Extended_Pictographic}/gu, (m) => !/[©®™]/.test(m[0]) && `emoji '${m[0]}'`);
    scan("gradient", /\b(LinearGradient|RadialGradient|MeshGradient)\b|(linear|radial)-gradient\(/g, (m) => `chuyển màu '${m[0]}'`);
    for (const m of s.matchAll(/<(Pressable|Button|Touchable\w+)\b/g)) {
      let i = m.index + m[0].length, depth = 0; // tới dấu '>' đóng thẻ mở, bỏ qua '=>' nằm trong {…}
      for (; i < s.length && (depth || s[i] !== ">"); i++) depth += s[i] === "{" ? 1 : s[i] === "}" ? -1 : 0;
      if (!/\bonPress|\bonLongPress|\{\.\.\./.test(s.slice(m.index, i))) hit("dead", m.index, `<${m[1]}> bấm không ra gì; làm nốt hoặc bỏ đi`);
    }
  }
  return [...new Set(bad)];
}

// ---- bản ghi
const file = (t) => `${t.dir}/design.json`;
const words = (s) => { if (!s?.trim()) die("thiếu lời người dùng hoặc lý do", "ghi nguyên văn", 2); return s.replace(/\s+/g, " ").trim(); };
const put = (t, key, v) => { save(file(t), { ...json(file(t), {}), [key]: { ...v, at: new Date().toISOString() } }); say(`✅ Đã ghi '${key}'`); };
/** Ảnh chụp bằng mobile.mjs shot của đúng bản code hiện tại. */
const shots = (t) => { const h = appHash(); return json(t.ev, { shots: [] }).shots.filter((s) => s.hash === h && fs.existsSync(s.file) && sha(fs.readFileSync(s.file)) === s.sha); };
const needShots = (t) => { const s = shots(t); if (!s.length) die("chưa có ảnh của code hiện tại", `node scripts/mobile.mjs shot ${t.id} <tên> <flow>`); return s; };
function look(t) {
  const f = `${t.dir}/look.md`, names = [...new Set(needShots(t).map((s) => s.file.split("/").pop()))];
  const s = fs.existsSync(f) ? fs.readFileSync(f, "utf8") : "", parts = s.split(/^### /m);
  for (const n of names) {
    const p = parts.find((x) => x.split("\n")[0].trim() === n);
    if (!p) die(`${f} chưa có câu trả lời cho ${n}`, "giao ảnh cho subagent first-look, rồi chép nguyên câu trả lời");
    for (const k of ["Để làm gì", "Bấm gì tiếp", "Khó hiểu"]) if (!new RegExp(`^- ${k}:[ \\t]*\\S`, "m").test(p)) die(`${f}: ${n} thiếu '${k}'`, "chép nguyên câu trả lời của first-look");
  }
  put(t, "look", { hash: appHash(), sha: sha(s) });
}

// ---- storyboard
/** Khung: thẻ có data-frame="tên" và data-to="khung kế, khung kế khác", hoặc data-end nếu dừng ở đó. Khung đầu tiên là chỗ bắt đầu. */
function frames(f) {
  const s = fs.readFileSync(f, "utf8").replace(/<!--[\s\S]*?-->/g, ""), list = [], bad = [];
  for (const [tag] of s.matchAll(/<\w+\b[^>]*\bdata-frame\s*=[^>]*>/g)) {
    const at = (n) => tag.match(new RegExp(`\\b${n}\\s*=\\s*(?:"([^"]*)"|'([^']*)')`))?.slice(1).find((x) => x !== undefined)?.trim() ?? "";
    list.push({ name: at("data-frame"), to: at("data-to").split(/[\s,]+/).filter(Boolean), end: /\bdata-end\b/.test(tag) });
  }
  if (!list.length) return { list, bad: ["chưa có khung nào"] };
  const names = list.map((x) => x.name), into = new Set(list.flatMap((x) => x.to.filter((n) => n !== x.name)));
  if (names.includes("")) bad.push("có khung chưa đặt tên");
  for (const n of new Set(names.filter((x, i) => names.indexOf(x) !== i))) bad.push(`trùng tên khung '${n}'`);
  list.forEach((x, i) => {
    for (const n of x.to) if (!names.includes(n)) bad.push(`'${x.name}' dẫn tới '${n}' nhưng không có khung này`);
    if (!x.to.length && !x.end) bad.push(`'${x.name}' không dẫn tới đâu`);
    if (i && !into.has(x.name)) bad.push(`không khung nào dẫn tới '${x.name}'`);
  });
  return { list, bad };
}
function board(t, f, said) {
  const w = words(said);
  if (!fs.existsSync(f) || !fs.statSync(f).isFile()) die(`không thấy storyboard '${f}'`, "ghi đường dẫn file tính từ gốc project", 2);
  const { list, bad } = frames(f);
  if (bad.length) die(`storyboard: ${bad.join("; ")}`, "sửa storyboard, cho người dùng xem lại; cách ghi khung ở mục Storyboard của docs/DESIGN.md");
  put(t, "board", { file: f, sha: sha(fs.readFileSync(f)), frames: list.map((x) => x.name), words: w });
  say(`   ${list.length} khung: ${list.map((x) => x.name).join(", ")}`);
}
function boardProblem(t) {
  const d = json(file(t), {}), b = d.board;
  if (b) return fs.existsSync(b.file) && sha(fs.readFileSync(b.file)) === b.sha ? null : [`storyboard ${b.file} đã đổi hoặc mất sau khi người dùng duyệt`, "cho họ xem phần đổi, rồi chạy board lại"];
  return d.noboard ? null : ["chưa có storyboard người dùng duyệt", `vẽ đủ khung của luồng, đưa họ xem, rồi: node scripts/design.mjs board ${t.id} <storyboard> "<lời họ>"; không có màn mới và không đổi luồng thì: noboard ${t.id} "<vì sao>"`];
}
function start(t) {
  const p = t.kind === "feature" && boardProblem(t);
  if (!p) return say("✅ design: được bắt đầu code");
  say(`❌ design: ${p[0]}`); say(`   → ${p[1]}`); finish(1);
}

// ---- cổng
function gate(t) {
  const ui = changedApp(t).filter((f) => under(f, C.ui) || f === D.theme), bad = [];
  if (!ui.length) return say("✅ design: task không đổi giao diện");
  const wrong = lint();
  if (wrong.length) bad.push([`${wrong.length} chỗ sai quy chuẩn, ví dụ ${wrong[0]}`, "node scripts/design.mjs lint"]);
  let old = new Set();
  try { if (t.base) old = new Set(git("ls-tree", "-r", "--name-only", "--full-tree", t.base)); } catch {}
  const screens = ui.filter((f) => under(f, D.screens) && /\.[jt]sx$/.test(f) && fs.existsSync(f)), fresh = screens.filter((f) => !old.has(f) && !/(^|\/)_layout\.[jt]sx$/.test(f));
  const d = json(file(t), {}), hash = appHash();
  if (t.kind === "small") {
    if (fresh.length) bad.push([`màn mới (${fresh.join(", ")}) không phải việc small`, "mở task feature, vẽ phương án cho người dùng chọn"]);
  } else {
    const p = t.kind === "feature" && boardProblem(t);
    if (p) bad.push(p);
    else if (t.kind === "feature" && !d.board && fresh.length) bad.push([`có màn mới (${fresh.join(", ")}) nhưng không có storyboard`, "vẽ storyboard cho người dùng duyệt, rồi chạy board"]);
    const picked = d.pick && fs.existsSync(d.pick.mockup) && sha(fs.readFileSync(d.pick.mockup)) === d.pick.sha;
    if (d.pick && !picked) bad.push([`bản vẽ ${d.pick.mockup} đã đổi hoặc mất sau khi người dùng chọn`, "cho họ xem lại rồi chạy pick lại"]);
    else if (!picked && (fresh.length || !d.same)) bad.push([fresh.length ? `màn mới (${fresh.join(", ")}) chưa có phương án người dùng chọn` : "đổi giao diện nhưng chưa có phương án người dùng chọn", `node scripts/design.mjs pick ${t.id} <bản vẽ> "<lời họ>"${fresh.length ? "" : `; bố cục giữ nguyên thì: same ${t.id} "<vì sao>"`}`]);
    if (picked) {
      const f = `${t.dir}/look.md`;
      if (d.look?.hash !== hash || !fs.existsSync(f) || sha(fs.readFileSync(f, "utf8")) !== d.look.sha) bad.push(["first-look chưa xem ảnh của code hiện tại", `giao ảnh cho first-look, lưu vào ${f}, rồi: node scripts/design.mjs look ${t.id}`]);
      const key = ui.filter((x) => under(x, D.critical));
      if (key.length && d.accept?.hash !== hash) bad.push([`màn quan trọng (${key.slice(0, 3).join(", ")}): người dùng chưa đồng ý với ảnh app thật hiện tại`, `gửi ảnh cho họ, rồi: node scripts/design.mjs accept ${t.id} "<lời họ>"`]);
    }
  }
  if (!bad.length) return say("✅ design: đúng quy chuẩn và đã được duyệt đủ");
  for (const [a, b] of bad) { say(`❌ design: ${a}`); say(`   → ${b}`); }
  finish(1);
}

const [cmd, ...a] = process.argv.slice(2), arity = { lint: 0, board: 3, noboard: 2, start: 1, pick: 3, same: 2, look: 1, accept: 2, gate: 1 };
if (!(cmd in arity) || a.length !== arity[cmd]) { console.error(fs.readFileSync(fileURLToPath(import.meta.url), "utf8").split("\n").slice(1, 11).map((l) => l.slice(3)).join("\n")); process.exit(2); }
config(); designConfig();
if (cmd === "lint") {
  const bad = lint(); for (const b of bad) say(`❌ ${b}`);
  if (bad.length) { say(`FAIL: ${bad.length} chỗ`); finish(1); }
  say("✅ Giao diện đúng quy chuẩn");
} else {
  const t = task(a[0]);
  if (cmd === "gate") gate(t);
  else if (cmd === "start") start(t);
  else if (cmd === "board") board(t, a[1], a[2]);
  else if (cmd === "noboard") put(t, "noboard", { words: words(a[1]) });
  else if (cmd === "look") look(t);
  else if (cmd === "same") put(t, "same", { words: words(a[1]) });
  else if (cmd === "accept") { const w = words(a[1]); needShots(t); put(t, "accept", { words: w, hash: appHash() }); }
  else { const w = words(a[2]); if (!fs.existsSync(a[1]) || !fs.statSync(a[1]).isFile()) die(`không thấy bản vẽ '${a[1]}'`, "ghi đường dẫn file tính từ gốc project", 2); put(t, "pick", { mockup: a[1], sha: sha(fs.readFileSync(a[1])), words: w }); }
}
finish(0);
