#!/usr/bin/env python3
"""Làm từng story một, theo mục "Story" của docs/WORKFLOW.md. Exit 0 = được; 1 = còn thiếu; 2 = gọi sai.
  story.py list                       các story, story đang làm và story kế tiếp
  story.py approve "<lời họ>"         người dùng đã duyệt danh sách story hiện tại
  story.py verify <task>              chạy lệnh kiểm của story này và mọi story đã xong
  story.py accept <story> "<lời họ>"  người dùng đã tự bấm thử và đồng ý
  story.py batch <số> "<lời họ>"      người dùng cho làm liền thêm <số> story rồi mới xem
  story.py start <task> | gate <task> task.sh tự gọi
Story là mục trong feature_list.json có "story", "description" và "check".
"""
import fnmatch, hashlib, json, os, re, subprocess, sys, time

ROOT = os.path.realpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
os.chdir(ROOT)
LIST, RUNS, BATCH = "feature_list.json", ".work/stories.json", ".work/batch.json"


def die(msg, fix="", code=1):
    print("❌ story: " + msg + ("\n   → " + fix if fix else ""))
    sys.exit(code)


def load(path, default):
    if not os.path.exists(path):
        return default
    try:
        with open(path, encoding="utf-8") as f:
            return json.load(f)
    except ValueError as e:
        die("%s hỏng: %s" % (path, e), "sửa JSON", 2)


def save(path, data):
    os.makedirs(os.path.dirname(path) or ".", exist_ok=True)
    with open(path, "w", encoding="utf-8") as f:
        f.write(json.dumps(data, ensure_ascii=False, indent=2) + "\n")


def words(s):
    if not s.strip():
        die("thiếu lời người dùng", "chép nguyên văn", 2)
    return " ".join(s.split())


DATA = load(LIST, {})
STORIES = [f for f in DATA.get("features", []) if f.get("story")]
BY_ID = {s["id"]: s for s in STORIES}


def broken():
    for s in STORIES:
        for k in ("description", "check"):
            if not str(s.get(k, "")).strip():
                return "story '%s' thiếu '%s'" % (s["id"], k)
    return ""


def list_sha():
    """Đổi câu chữ, thứ tự, thêm hay bớt story thì phải duyệt lại. Đổi lệnh kiểm thì không."""
    return hashlib.sha256(json.dumps([[s["id"], s["story"], s["description"]] for s in STORIES], ensure_ascii=False).encode()).hexdigest()[:16]


def code_sha():
    """Dấu của mọi file trong repo, trừ .md, file ghi trạng thái và mục 'ignore' của feature_list.json."""
    out = subprocess.run(["git", "ls-files", "-coz", "--exclude-standard"], stdout=subprocess.PIPE, check=True).stdout.decode()
    skip = DATA.get("ignore", [])
    h = hashlib.sha256()
    for f in sorted(set(out.split("\0"))):
        if not os.path.isfile(f) or f == LIST or f.endswith(".md") or any(f == p or f.startswith(p.rstrip("/") + "/") or fnmatch.fnmatch(f, p) for p in skip):
            continue
        with open(f, "rb") as fh:
            h.update(f.encode() + b"\0" + hashlib.sha256(fh.read()).digest())
    return h.hexdigest()[:16]


def task(tid):
    path = ".work/%s/task.md" % tid
    if not re.fullmatch(r"[A-Za-z0-9_-][A-Za-z0-9._-]*", tid) or not os.path.exists(path):
        die("không thấy %s" % path, "bash scripts/task.sh new %s feature" % tid)
    with open(path, encoding="utf-8") as f:
        return dict(re.findall(r"^(\w+):[ \t]*(.*?)[ \t]*$", f.read(), re.M))


def story_of(tid):
    """Story của task: trùng id, hoặc dòng 'story:' trong task.md. None = task không thuộc story nào, có ghi lý do."""
    if tid in BY_ID:
        return BY_ID[tid]
    v = task(tid).get("story", "")
    if v in BY_ID:
        return BY_ID[v]
    if re.match(r"không\b\W*\w", v):
        return None
    die("task '%s' chưa gắn với story nào" % tid, "dùng id của story, hoặc ghi vào task.md: 'story: <id>', hay 'story: không, <lý do>'")


def is_done(sid):
    """Đã qua cổng done, bằng task trùng id hoặc task có dòng 'story:'."""
    for t in os.listdir(".work") if os.path.isdir(".work") else []:
        if os.path.exists(".work/%s/done.md" % t) and (t == sid or (os.path.exists(".work/%s/task.md" % t) and task(t).get("story") == sid)):
            return True
    return False


def waiting(but=None):
    return [s for s in STORIES if s.get("status") == "doing" and s is not but]


def failures(only=None):
    """Story phải chạy được ở bản code hiện tại mà chưa có kết quả xanh."""
    runs, now = load(RUNS, {}), code_sha()
    must = [s for s in STORIES if s.get("status") in ("pass", "doing")] if only is None else only
    return [(s, "chưa chạy ở bản code hiện tại" if runs.get(s["id"], {}).get("code") != now or runs[s["id"]].get("check") != s["check"] else "đỏ")
            for s in must if not (runs.get(s["id"], {}).get("code") == now and runs[s["id"]].get("check") == s["check"] and runs[s["id"]].get("ok"))]


def start(tid):
    if not STORIES:
        return
    s = story_of(tid)
    if s is None:
        return
    if broken():
        die(broken(), "điền trong " + LIST)
    if DATA.get("approved", {}).get("sha") != list_sha():
        die("danh sách story chưa được duyệt, hoặc đã đổi sau khi duyệt", 'đưa người dùng xem, rồi: python3 scripts/story.py approve "<lời họ>"')
    others = waiting(s)
    if others and s.get("status") != "doing":
        b = load(BATCH, {})
        undone = [o["id"] for o in others if not is_done(o["id"])]
        if undone or b.get("left", 0) < 1:
            die("story '%s' chưa xong hoặc chưa được người dùng bấm thử" % (undone or [others[0]["id"]])[0],
                'mỗi lúc một story: làm xong, cho họ bấm thử, rồi: python3 scripts/story.py accept %s "<lời họ>"' % (undone or [others[0]["id"]])[0])
        save(BATCH, {**b, "left": b["left"] - 1})
    if s.get("status") != "doing":
        s.update(status="doing", evidence="", testedAt="")
        s.pop("accepted", None)
        save(LIST, DATA)


def verify(tid):
    s = story_of(tid)
    todo = [x for x in STORIES if x.get("status") in ("pass", "doing") or x is s]
    runs, bad = load(RUNS, {}), 0
    for x in todo:
        before = code_sha()
        if runs.get(x["id"], {}).get("code") == before and runs[x["id"]].get("ok") and runs[x["id"]].get("check") == x["check"]:
            print("✅ %s (đã xanh ở bản này)" % x["id"])
            continue
        print("▶ %s: %s" % (x["id"], x["check"]), flush=True)
        rc = subprocess.run(x["check"].replace("{task}", tid), shell=True).returncode
        changed = code_sha() != before
        ok = rc == 0 and not changed
        runs[x["id"]] = {"code": before, "check": x["check"], "ok": ok, "at": time.strftime("%Y-%m-%d %H:%M")}
        save(RUNS, runs)
        bad += not ok
        print(("✅ " if ok else "❌ ") + x["id"] + ("" if ok else " (code đổi trong lúc chạy)" if changed else " (exit %d)" % rc))
    if bad:
        die("%d/%d story đỏ" % (bad, len(todo)), "sửa rồi chạy lại verify; story cũ đỏ nghĩa là việc mới làm hỏng nó")
    print("✅ %d story chạy được từ đầu tới cuối" % len(todo))


def gate(tid):
    if not STORIES or story_of(tid) is None:
        return
    left = failures()
    if left:
        die("; ".join("%s %s" % (s["id"], why) for s, why in left[:4]), "python3 scripts/story.py verify %s" % tid)
    print("✅ story: mọi story đã làm đều chạy được từ đầu tới cuối")


def accept(sid, said):
    said = words(said)
    s = BY_ID.get(sid) or die("không có story '%s'" % sid, "xem: python3 scripts/story.py list", 2)
    if not is_done(sid):
        die("story '%s' chưa qua cổng done" % sid, "bash scripts/task.sh check %s done" % sid)
    if failures([s]):
        die("code đã đổi sau lần kiểm cuối, người dùng có thể đã thử bản khác", "python3 scripts/story.py verify %s, rồi cho họ thử lại phần đổi" % sid)
    s.update(status="pass", evidence=s["check"], testedAt=time.strftime("%Y-%m-%d"), accepted=said)
    save(LIST, DATA)
    print("✅ Người dùng đã nhận story '%s'" % sid)
    show()


def show():
    mark = {"pass": "✅", "doing": "🔨", "fail": "❌"}
    for s in STORIES:
        note = "" if s.get("status") != "doing" else "  ← chờ người dùng bấm thử" if is_done(s["id"]) else "  ← đang làm"
        print("%s %s: %s%s" % (mark.get(s.get("status"), "⬜"), s["id"], s["story"], note))
    nxt = next((s for s in STORIES if s.get("status") == "not-started"), None)
    if nxt:
        print("Kế tiếp: " + nxt["id"])


def main():
    a = sys.argv[1:]
    arity = {"list": 0, "approve": 1, "verify": 1, "accept": 2, "batch": 2, "start": 1, "gate": 1}
    if not a or a[0] not in arity or len(a) - 1 != arity[a[0]]:
        print(__doc__.strip(), file=sys.stderr)
        sys.exit(2)
    cmd, a = a[0], a[1:]
    if cmd in ("start", "gate"):
        return (start if cmd == "start" else gate)(*a)
    if not STORIES:
        die("%s chưa có story nào" % LIST, "thêm mục có 'story', 'description' và 'check'")
    if cmd == "list":
        show()
    elif cmd == "approve":
        if broken():
            die(broken(), "điền trong " + LIST)
        DATA["approved"] = {"words": words(a[0]), "sha": list_sha()}
        save(LIST, DATA)
        print("✅ Đã ghi lời duyệt cho %d story" % len(STORIES))
    elif cmd == "verify":
        verify(a[0])
    elif cmd == "accept":
        accept(*a)
    elif cmd == "batch":
        if not re.fullmatch(r"[1-9]\d?", a[0]):
            die("số story phải từ 1 tới 99", code=2)
        save(BATCH, {"left": int(a[0]), "words": words(a[1])})
        print("✅ Được làm liền thêm %s story" % a[0])


main()
