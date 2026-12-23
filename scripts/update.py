#!/usr/bin/env python3
"""Đưa bản harness mới vào repo đã dựng harness. Chạy ở gốc project.
  update.py stamp [commit]  ghi .harness-version (mặc định: commit hiện tại của skill)
  update.py check           xem có gì mới, không sửa file nào
  update.py apply           trộn phần mới vào file, giữ chỗ đã tùy biến
Exit: 0 = ổn, 1 = còn mục phải trộn tay (hoặc file chưa commit), 2 = không chạy được.
Chỉ xử lý file mẫu M2, M5, M7, M8, M9, M10. Module khác nằm trong playbook.html, phải đọc diff và sửa tay.
"""
import difflib, os, subprocess, sys, tempfile

SKILL = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
STAMP = ".harness-version"
MARK = {"m2": "scripts/check-handoff.sh", "m5": "scripts/task.sh", "m7": "scripts/loop.sh", "m8": "scripts/mobile.mjs", "m9": "scripts/release.mjs", "m10": "scripts/design.mjs"}


def die(msg, code=2):
    print("❌ " + msg, file=sys.stderr)
    sys.exit(code)


def git(*args, cwd=SKILL):
    r = subprocess.run(["git", "-C", cwd, *args], stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    return r.returncode, r.stdout


def commit_of(ref):
    rc, out = git("rev-parse", "--verify", "--quiet", ref + "^{commit}")
    return out.decode().strip() if rc == 0 else None


def tree(commit, module):
    """{đường dẫn trong templates/<module>: (nội dung, có quyền chạy)}"""
    prefix = "templates/%s/" % module
    _, out = git("ls-tree", "-r", "-z", commit, "--", prefix)
    files = {}
    for line in out.decode().split("\0"):
        if line:
            meta, path = line.split("\t", 1)
            files[path[len(prefix):]] = (git("show", commit + ":" + path)[1], meta.startswith("100755"))
    return files


def target(path):
    return ".claude/" + path if path.startswith("agents/") else path


def read(path):
    if not os.path.exists(path):
        return None
    with open(path, "rb") as f:
        return f.read()


def write(path, data, executable=False):
    if os.path.dirname(path):
        os.makedirs(os.path.dirname(path), exist_ok=True)
    new = not os.path.exists(path)
    with open(path, "wb") as f:
        f.write(data)
    if new and executable:
        os.chmod(path, 0o755)


def merge(mine, base, new):
    """Trộn 3 chiều. Trả về None khi xung đột."""
    with tempfile.TemporaryDirectory() as d:
        names = []
        for name, data in (("mine", mine), ("base", base), ("new", new)):
            names.append(os.path.join(d, name))
            write(names[-1], data)
        r = subprocess.run(["git", "merge-file", "-p", *names], stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    return r.stdout if r.returncode == 0 else None


def diff(a, b, name):
    lines = difflib.unified_diff((a or b"").decode().splitlines(), (b or b"").decode().splitlines(),
                                 "cũ/" + name, "mới/" + name, lineterm="")
    return "\n".join("     " + x for x in lines)


def stamp(commit):
    write(STAMP, (commit + "\n").encode())
    print("✅ %s = %s" % (STAMP, commit[:12]))


def plan(old, new):
    """Trả về (writes {đích: (dữ liệu, quyền chạy)}, manual [(đích, lý do, diff)], notes)."""
    writes, manual, notes = {}, [], []
    for module, mark in MARK.items():
        if not os.path.exists(mark):
            continue
        a, b = tree(old, module), tree(new, module)
        for path in sorted(set(a) | set(b)):
            base, (theirs, mode) = a.get(path, (None,))[0], b.get(path, (None, False))
            if base == theirs:
                continue
            if path == "AGENTS-snippet.md":
                dst = "AGENTS.md"
                mine = writes[dst][0] if dst in writes else read(dst)
                old_text, new_text = (base or b"").strip(), (theirs or b"").strip()
                if mine is not None and new_text and new_text in mine:
                    continue
                if mine is not None and old_text and new_text and mine.count(old_text) == 1:
                    writes[dst] = (mine.replace(old_text, new_text), False)
                else:
                    manual.append((dst, "mục của %s đã tùy biến hoặc không tìm thấy" % module.upper(), diff(base, theirs, dst)))
                continue
            if path == "settings-snippet.json":
                manual.append((".claude/settings.json", "phần settings của %s có đổi" % module.upper(), diff(base, theirs, ".claude/settings.json")))
                continue
            dst = target(path)
            mine = read(dst)
            if theirs is None:
                if mine is not None:
                    notes.append("%s: bản mới không còn file này; tự quyết có xoá không" % dst)
            elif mine is None:
                if base is None:
                    writes[dst] = (theirs, mode)
                else:
                    notes.append("%s: repo đã xoá file này nên bỏ qua" % dst)
            elif mine == theirs:
                continue
            elif base is None:
                manual.append((dst, "file mới của harness nhưng repo đã có file cùng tên", diff(mine, theirs, dst)))
            else:
                merged = merge(mine, base, theirs)
                if merged is None:
                    manual.append((dst, "bản mới sửa đúng chỗ repo đã tùy biến", diff(base, theirs, dst)))
                elif merged != mine:
                    writes[dst] = (merged, mode)
    return writes, manual, notes


def main():
    args = sys.argv[1:]
    if not args or args[0] not in ("stamp", "check", "apply") or len(args) > (2 if args[0] == "stamp" else 1):
        print(__doc__.strip(), file=sys.stderr)
        sys.exit(2)
    rc, top = git("rev-parse", "--show-toplevel")
    if rc != 0 or os.path.realpath(top.decode().strip()) != os.path.realpath(SKILL):
        die("%s không phải git repo; cài lại bằng git clone" % SKILL)
    rc, top = git("rev-parse", "--show-toplevel", cwd=".")
    if rc != 0 or os.path.realpath(top.decode().strip()) != os.path.realpath("."):
        die("hãy chạy ở gốc git của project")
    if os.path.realpath(".") == os.path.realpath(SKILL):
        die("đang đứng trong chính repo harness-init; hãy chạy ở gốc project")
    if git("status", "--porcelain", "--", "templates", "playbook.html")[1]:
        die("harness-init có thay đổi chưa commit; commit trước để có mốc phiên bản")
    head = commit_of("HEAD") or die("harness-init chưa có commit")

    if args[0] == "stamp":
        ref = args[1] if len(args) == 2 else "HEAD"
        stamp(commit_of(ref) or die("không có commit '%s' trong harness-init" % ref))
        return

    if not os.path.exists(STAMP):
        die("chưa có %s. Xem 'git -C %s log', rồi chạy: update.py stamp <commit lúc dựng harness>" % (STAMP, SKILL))
    ref = read(STAMP).decode().strip()
    old = (commit_of(ref) if ref else None) or die("harness-init không có commit '%s'; thử git pull trong %s" % (ref, SKILL))
    if old == head:
        print("✅ Đang dùng bản mới nhất (%s)" % head[:12])
        return
    if git("merge-base", "--is-ancestor", old, head)[0] != 0:
        die("project dùng bản %s, không nằm trước bản %s của skill; hãy git pull trong %s" % (old[:12], head[:12], SKILL))

    print("Harness %s → %s" % (old[:12], head[:12]))
    print(git("log", "--reverse", "--format=  - %s", old + ".." + head)[1].decode().rstrip())
    writes, manual, notes = plan(old, head)
    if git("diff", "--quiet", old, head, "--", "playbook.html")[0] != 0:
        notes.append("playbook.html có đổi: đọc 'git -C %s diff %s %s -- playbook.html' và sửa tay phần M1, M3, M4, M6 nếu cần" % (SKILL, old[:12], head[:12]))

    if args[0] == "apply":
        dirty = [d for d in writes if git("status", "--porcelain", "--", d, cwd=".")[1]]
        if dirty:
            die("chưa commit: %s. Commit trước để hoàn tác được; chưa ghi file nào" % ", ".join(dirty), 1)
    for dst, (data, mode) in writes.items():
        if args[0] == "check":
            print("🔄 %s: trộn tự động được" % dst)
            print(diff(read(dst), data, dst))
        else:
            write(dst, data, mode)
            print("✅ %s: đã cập nhật" % dst)
        if data.count(b"{{") > (read(dst) or b"").count(b"{{") or (args[0] == "apply" and b"{{" in data):
            notes.append("%s: có chỗ {{…}} cần điền" % dst)
    for dst, why, text in manual:
        print("✋ %s: %s. Tự đưa phần này vào:\n%s" % (dst, why, text))
    for n in notes:
        print("ℹ️  " + n)
    print("---")
    if manual:
        print("%d mục phải trộn tay. Trộn xong chạy: update.py stamp" % len(manual))
        sys.exit(1)
    if args[0] == "apply":
        stamp(head)
    else:
        print("Trộn tự động được hết. Chạy: update.py apply")


main()
