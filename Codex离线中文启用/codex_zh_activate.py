# -*- coding: utf-8 -*-
"""Codex 离线中文启用（控制台版）。

只做五件事：找目录 -> 读 stable_id -> 算哈希 -> 备份 -> 在已有 evaluation 上 patch 后写缓存。
依赖：plyvel-next==2.1.2（import 名为 plyvel_next）。
"""

import argparse
import base64
import datetime
import glob
import json
import os
import shutil
import sys
import time
import uuid

try:
    import plyvel_next as plyvel
except ImportError:
    print("[错误] 缺少依赖 plyvel-next。请在项目目录执行：")
    print("  .venv\\Scripts\\python.exe -m pip install --no-cache-dir plyvel-next==2.1.2")
    sys.exit(1)

if hasattr(sys.stdout, "reconfigure"):
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")

SDK_KEY = "client-sYWqzCYMRkUg4DqqiZcR5DGTNl2iD7zNJY0HoeDLzxR"
I18N_LAYER_ID = "72216192"
ORIGIN_PREFIX = "_app://-\x00\x01"
LMT_KEY = ORIGIN_PREFIX + "statsig.last_modified_time.evaluations"
EVAL_PREFIX = ORIGIN_PREFIX + "statsig.cached.evaluations."


def log(msg=""):
    print(msg, flush=True)


# ---------------------------------------------------------------- 基础工具
def djb2(s: str) -> str:
    """复刻 Go 版 djb2：int32 累加后按 uint32 输出。"""
    h = 0
    for ch in s:
        h = ((h << 5) - h + ord(ch)) & 0xFFFFFFFF
    return str(h)


STABLE_KEY = ORIGIN_PREFIX + "statsig.stable_id." + djb2("k:" + SDK_KEY)
STABLE_KEY_BYTES = STABLE_KEY.encode("latin-1")
LMT_KEY_BYTES = LMT_KEY.encode("latin-1")
EVAL_PREFIX_BYTES = EVAL_PREFIX.encode("latin-1")


def encode_chromium_val(s: str) -> bytes:
    return b"\x01" + s.encode("utf-8")


def decode_chromium_val(v) -> str:
    if not v:
        return ""
    if v[0] == 0x01:
        return v[1:].decode("utf-8", "replace")
    if v[0] == 0x00 and len(v) > 1:
        return v[1:].decode("utf-16-le", "replace")
    return v.decode("utf-8", "replace")


def storage_key(user_id: str, custom_ids: dict) -> str:
    """复刻 Go 版 storageKey：自定义 ID 排序后拼进 djb2。"""
    parts = ["%s-%s" % (k, custom_ids[k]) for k in sorted(custom_ids)]
    raw = "uid:%s|cids:%s|k:%s" % (user_id, ",".join(parts), SDK_KEY)
    return djb2(raw)


def make_layer_entry(name: str) -> dict:
    """复刻 Go 版 makeLayerEntry，不引入 v/values 等非原版字段。"""
    return {
        "name": name,
        "value": {"enable_i18n": True, "locale_source": "SYSTEM"},
        "group": "offline-zh",
        "rule_id": "offline-zh",
        "is_device_based": False,
        "secondary_exposures": [],
        "undelegated_secondary_exposures": [],
    }


def db_get(db, key: bytes):
    """plyvel-next 的 get() 对部分 key 返回 None；回退迭代器保证读到真实值。"""
    value = db.get(key)
    if value is not None:
        return value
    try:
        with db.iterator(prefix=key) as it:
            for k, v in it:
                if k == key:
                    return v
    except Exception:
        pass
    return None


def build_or_patch_evaluation(existing_raw: str, stable_id: str, now_ms: int) -> str:
    """在已有 evaluation 上原地补开关，保留 feature_gates / dynamic_configs / fullUserHash。"""
    outer, inner = None, None
    if existing_raw:
        try:
            outer = json.loads(existing_raw)
            if isinstance(outer, dict) and isinstance(outer.get("data"), str):
                inner = json.loads(outer["data"])
        except Exception:
            outer, inner = None, None

    if not isinstance(outer, dict):
        outer = {}
    if not isinstance(inner, dict):
        inner = {
            "feature_gates": {},
            "dynamic_configs": {},
            "layer_configs": {},
            "sdkParams": {},
            "has_updates": True,
            "generator": "codex-offline-zh",
            "time": now_ms,
            "hash_used": "djb2",
        }

    layers = inner.get("layer_configs")
    if not isinstance(layers, dict):
        layers = {}
        inner["layer_configs"] = layers
    hashed_layer_id = djb2(I18N_LAYER_ID)
    layers[I18N_LAYER_ID] = make_layer_entry(I18N_LAYER_ID)
    layers[hashed_layer_id] = make_layer_entry(hashed_layer_id)
    inner["has_updates"] = True
    inner["time"] = now_ms

    outer["source"] = "Network"
    outer["data"] = json.dumps(inner, separators=(",", ":"), ensure_ascii=False)
    outer["receivedAt"] = now_ms
    outer["stableID"] = stable_id if stable_id else None
    if "fullUserHash" not in outer:
        outer["fullUserHash"] = None
    return json.dumps(outer, separators=(",", ":"), ensure_ascii=False)


# ---------------------------------------------------------------- 找目录
def find_leveldb_paths() -> list:
    found, seen = [], set()

    def add(p):
        ap = os.path.abspath(p)
        if ap not in seen and os.path.isdir(ap):
            seen.add(ap)
            found.append(ap)

    local = os.environ.get("LOCALAPPDATA", "")
    appdata = os.environ.get("APPDATA", "")
    if local:
        for m in glob.glob(os.path.join(local, "Packages", "OpenAI.Codex_*")):
            add(os.path.join(m, "LocalCache", "Roaming", "Codex", "web", "Codex",
                             "Default", "Local Storage", "leveldb"))
            add(os.path.join(m, "LocalCache", "Roaming", "Codex",
                             "Local Storage", "leveldb"))
    if appdata:
        add(os.path.join(appdata, "Codex", "web", "Codex", "Default",
                         "Local Storage", "leveldb"))
        add(os.path.join(appdata, "Codex", "Local Storage", "leveldb"))
    return found


def cache_ready(path: str) -> bool:
    """CURRENT 必须指向一个非空 MANIFEST-* 文件。"""
    try:
        with open(os.path.join(path, "CURRENT"), "r", encoding="utf-8") as f:
            name = f.read().strip()
        return (os.path.basename(name) == name
                and name.startswith("MANIFEST-")
                and os.path.getsize(os.path.join(path, name)) > 0)
    except Exception:
        return False


def cache_locked(path: str) -> bool:
    """尝试独占 LOCK 判断 Codex 是否仍在运行。"""
    lock = os.path.join(path, "LOCK")
    if not os.path.exists(lock):
        return False
    try:
        import msvcrt
        with open(lock, "r+b") as f:
            msvcrt.locking(f.fileno(), msvcrt.LK_NBLCK, 1)
            msvcrt.locking(f.fileno(), msvcrt.LK_UNLCK, 1)
        return False
    except Exception:
        return True


def backup_dir(path: str) -> str:
    stamp = datetime.datetime.now().strftime("%Y%m%d-%H%M%S")
    dst = "%s.bak.%s" % (path, stamp)
    if os.path.exists(dst):
        dst += "-%d" % (int(time.time() * 1000) % 100000)
    os.makedirs(dst, exist_ok=True)
    count = 0
    for name in sorted(os.listdir(path)):
        if name == "LOCK":
            continue
        src = os.path.join(path, name)
        if os.path.isfile(src):
            shutil.copy2(src, os.path.join(dst, name))
            count += 1
    log("[信息] 已备份 %d 个文件到: %s" % (count, dst))
    return dst


# ---------------------------------------------------------------- 账号信息
def read_chatgpt_auth():
    try:
        path = os.path.join(os.path.expanduser("~"), ".codex", "auth.json")
        with open(path, "r", encoding="utf-8") as f:
            doc = json.load(f)
        tokens = doc.get("tokens", {})
        info = {"user_id": "", "account_id": tokens.get("account_id", "")}
        for field in ("id_token", "access_token"):
            tok = tokens.get(field, "")
            if not tok or "." not in tok:
                continue
            payload = tok.split(".")[1]
            payload += "=" * (-len(payload) % 4)
            claims = json.loads(base64.urlsafe_b64decode(payload))
            a = claims.get("https://api.openai.com/auth", {})
            if not info["user_id"] and a.get("chatgpt_user_id"):
                info["user_id"] = a["chatgpt_user_id"]
            if not info["account_id"] and a.get("chatgpt_account_id"):
                info["account_id"] = a["chatgpt_account_id"]
        if info["user_id"] or info["account_id"]:
            return info
    except Exception:
        pass
    return None


def collect_targets(db, stable_id: str):
    """返回 {完整 Local Storage key(bytes): 描述}。"""
    base = {"stableID": stable_id, "source_surface_stable_id": stable_id}
    targets = {}

    def add(key, desc):
        targets.setdefault((ORIGIN_PREFIX + key).encode("latin-1"), desc)

    add("statsig.cached.evaluations." + storage_key("", base), "未登录状态")
    add("statsig.cached.evaluations." + storage_key("ua-" + stable_id, base), "API Key 模式")

    auth = read_chatgpt_auth()
    if auth:
        cids = dict(base)
        if auth.get("account_id"):
            cids["account_id"] = auth["account_id"]
        add("statsig.cached.evaluations." + storage_key(auth.get("user_id", ""), cids),
            "ChatGPT 个人账号模式")
        if auth.get("account_id"):
            cids_ws = dict(cids)
            cids_ws["workspace_id"] = auth["account_id"]
            add("statsig.cached.evaluations." + storage_key(auth.get("user_id", ""), cids_ws),
                "ChatGPT 工作区账号模式")
        log("[信息] 已读取 ~/.codex/auth.json，覆盖账号模式。")
    else:
        log("[信息] 未读到 ~/.codex/auth.json，仅覆盖未登录 / API Key 模式。")

    # 已有缓存 key 一并 patch —— 这是纯 Python 裸写 log 版漏掉的关键一步
    with db.iterator(prefix=EVAL_PREFIX_BYTES) as it:
        for k, _ in it:
            targets.setdefault(k, "已有本地缓存")

    raw_lmt = db_get(db, LMT_KEY_BYTES)
    if raw_lmt:
        try:
            lmt_map = json.loads(decode_chromium_val(raw_lmt))
            for short in lmt_map:
                if short.startswith("statsig.cached.evaluations."):
                    targets.setdefault((ORIGIN_PREFIX + short).encode("latin-1"),
                                       "现有缓存记录")
        except Exception:
            pass
    return targets


def read_stable_id(db):
    raw = db_get(db, STABLE_KEY_BYTES)
    if raw:
        try:
            value = json.loads(decode_chromium_val(raw))
            if isinstance(value, str) and value:
                return value, True
        except Exception:
            pass
    return None, False


# ---------------------------------------------------------------- 主流程
def activate(path: str, dry_run: bool):
    log("[目标] %s" % path)
    if not cache_ready(path):
        log("[失败] CURRENT 未指向有效 MANIFEST，目录不是可用的 Local Storage 缓存。")
        return False
    if cache_locked(path):
        log("[失败] LOCK 被占用：请先彻底退出 Codex（含托盘），未做任何修改。")
        return False

    if not dry_run:
        backup_dir(path)
    # plyvel-next 没有 read_only 参数；LOCK 检查已保证 Codex 未运行，直接打开即可。
    db = plyvel.DB(path, create_if_missing=False)

    try:
        stable_id, existed = read_stable_id(db)
        if stable_id:
            log("[信息] 使用现有 stable_id: %s" % stable_id)
        elif dry_run:
            stable_id = str(uuid.uuid4())
            log("[信息] 未找到 stable_id，实际运行会生成: %s" % stable_id)
        else:
            stable_id = str(uuid.uuid4())
            db.put(STABLE_KEY_BYTES, encode_chromium_val(json.dumps(stable_id)))
            log("[信息] 未找到 stable_id，已生成并写入: %s" % stable_id)

        targets = collect_targets(db, stable_id)
        log("[信息] 目标 key 共 %d 个。" % len(targets))

        if dry_run:
            for key, desc in sorted(targets.items(), key=lambda kv: kv[1]):
                log("[干跑] %s (%s)" % (key.decode("latin-1"), desc))
            log("[干跑] 未写入任何数据。")
            return True

        now_ms = int(time.time() * 1000)
        raw_lmt = db_get(db, LMT_KEY_BYTES)
        lmt_map = {}
        if raw_lmt:
            try:
                loaded = json.loads(decode_chromium_val(raw_lmt))
                if isinstance(loaded, dict):
                    lmt_map = loaded
            except Exception:
                pass

        for key, desc in sorted(targets.items(), key=lambda kv: kv[1]):
            raw = db_get(db, key)
            existing = decode_chromium_val(raw) if raw else ""
            patched = build_or_patch_evaluation(existing, stable_id, now_ms)
            db.put(key, encode_chromium_val(patched))
            lmt_map[key.decode("latin-1")[len(ORIGIN_PREFIX):]] = now_ms
            log("[成功] 已写入离线中文开关: %s (%s)" % (
                key.decode("latin-1")[len(ORIGIN_PREFIX):], desc))

        db.put(LMT_KEY_BYTES, encode_chromium_val(
            json.dumps(lmt_map, separators=(",", ":"), ensure_ascii=False)))
        log("[信息] 已更新 last_modified_time，共 %d 条。" % len(lmt_map))
        log("[完成] 激活成功。请重新打开 Codex；若界面仍是英文，"
            "在 Settings -> Language 选择「简体中文」。")
        return True
    finally:
        db.close()


def verify(path: str):
    log("[校验] %s" % path)
    if not cache_ready(path):
        log("[失败] CURRENT 未指向有效 MANIFEST。")
        return False
    db = plyvel.DB(path, create_if_missing=False)
    try:
        stable_id, _ = read_stable_id(db)
        log("[信息] stable_id: %s" % (stable_id or "未找到"))
        keys = set()
        if stable_id:
            keys.update(collect_targets(db, stable_id).keys())
        with db.iterator(prefix=EVAL_PREFIX_BYTES) as it:
            for k, _ in it:
                keys.add(k)
        ok = 0
        for key in sorted(keys):
            raw = db_get(db, key)
            enabled = False
            if raw:
                try:
                    outer = json.loads(decode_chromium_val(raw))
                    inner = json.loads(outer["data"])
                    layer = inner["layer_configs"].get(I18N_LAYER_ID, {})
                    enabled = layer.get("value", {}).get("enable_i18n") is True
                except Exception:
                    pass
            short = key.decode("latin-1")[len(ORIGIN_PREFIX):]
            log("[%s] %s" % ("OK" if enabled else "FAIL", short))
            ok += 1 if enabled else 0
        log("[校验] %d/%d 个 key 已启用 enable_i18n。" % (ok, len(keys)))
        return ok > 0
    finally:
        db.close()


def main():
    parser = argparse.ArgumentParser(description="Codex 离线中文启用（控制台版）")
    parser.add_argument("--db", help="手动指定 leveldb 目录路径")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--dry-run", action="store_true", help="只查看，不写入")
    mode.add_argument("--verify", action="store_true", help="读回并检查开关")
    args = parser.parse_args()

    if args.db:
        paths = [os.path.abspath(args.db)]
    else:
        paths = [p for p in find_leveldb_paths() if cache_ready(p)]

    if not paths:
        log("[错误] 未找到可用的 Codex Local Storage 目录。")
        log("请先启动一次 Codex 再完全退出，或用 --db 手动指定 leveldb 路径。")
        sys.exit(1)

    log("找到 %d 个候选目录：" % len(paths))
    for p in paths:
        log("  " + p)
    log("")

    ok = 0
    for path in paths:
        try:
            if args.verify:
                result = verify(path)
            else:
                result = activate(path, args.dry_run)
            ok += 1 if result else 0
        except Exception as e:
            log("[失败] %s: %s" % (path, e))
    log("")
    log("完成：%d/%d 个目录成功。" % (ok, len(paths)))
    sys.exit(0 if ok else 1)


if __name__ == "__main__":
    main()
