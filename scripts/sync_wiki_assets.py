#!/usr/bin/env python3
"""从 Soul Knight Fandom Wiki 抓取全图鉴离线资产并压缩为 WebP。

默认读取 scripts/wiki_asset_manifest.json 并将压缩后的 WebP 写入
ios_app/Resources/WikiAssets/（已加入 .gitignore，不污染 Git 历史）。

常用命令：
  # 刷新 Wiki 映射清单并下载压缩全部图片
  python scripts/sync_wiki_assets.py --refresh-manifest

  # 仅按现有清单下载压缩（CI 或二次同步推荐，秒级跳过已存在文件）
  python scripts/sync_wiki_assets.py

  # 仅同步指定分类
  python scripts/sync_wiki_assets.py --categories heroes,skills,pets

  # 查看清单覆盖率报告（不下载图片）
  python scripts/sync_wiki_assets.py --report
"""
from __future__ import annotations

import argparse
from concurrent.futures import ThreadPoolExecutor, as_completed
from datetime import datetime, timezone
import io
import json
import os
from pathlib import Path
import re
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from typing import Any

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
STRINGS_PATH = ROOT / "ios_app" / "Resources" / "strings.json"
OVERRIDES_PATH = ROOT / "scripts" / "wiki_overrides.json"
MANIFEST_PATH = ROOT / "scripts" / "wiki_asset_manifest.json"
ASSETS_DIR = ROOT / "ios_app" / "Resources" / "WikiAssets"

API_ENDPOINT = "https://soul-knight.fandom.com/api.php"
USER_AGENT = "SoulKnightSaveEditorAssetSync/1.0 (+https://github.com/GangPeter/Soul-Knight-Save-Editor-IOS)"

ART_MAX_DIM = 768
ART_WEBP_QUALITY = 82
SPRITE_WEBP_QUALITY = 85

# 常见繁体→简体对照，用于匹配 Fandom zh-tw langlinks 与词库简体中文名
TRAD_TO_SIMP = str.maketrans(
    "槍劍彈衝鋒擊機鐵龍風電雲藍紅綠黃紫金銀銅雙單無頭惡靈鬼聖騎士法師遊俠煉金術師"
    "獵長刀斧錘弓弩杖書畫圖紙幣魚貓狗豬鴨鶴龜鷹狼熊虎獅象猴馬牛羊雞鳳凰"
    "冰霜焰火雷毒氣光暗影星月日天海山石木草花樹葉果瓜蘿蔔蔥蒜筍"
    "強衛護盾鎧甲裝戰車砲炮箭針釘鑰匙鎖箱櫃寶鑽晶玉瑪瑙"
    "舊嶄極傳說覺醒進階終極進擊瘋狂暴走遠古傳承神秘虛空維度時空"
    "復古強化開關機關發射掃射連射散射軌導飛標鏢迴旋"
    "薩滿巫醫賊盜賊殺手忍將軍領主國王皇後公主貴族農夫礦工廚娘"
    "網織碎裂殘頁塊點數條層種顆粒瓶壺杯盤碗筷勺"
    "實實驗體異變異化機械體輻射熱能鐳射離子質子電漿脈衝"
    "黃金白銀黑曜翡翠琥珀珍珠珊瑚瑪瑙",
    "枪剑弹冲锋击机铁龙风电云蓝红绿黄紫金银铜双单无头恶灵鬼圣骑士法师游侠炼金术师"
    "猎长刀斧锤弓弩杖书画图纸币鱼猫狗猪鸭鹤龟鹰狼熊虎狮象猴马牛羊鸡凤凰"
    "冰霜焰火雷毒气光暗影星月日天海山石木草花树叶果瓜萝卜葱蒜笋"
    "强卫护盾铠甲装战车炮炮箭针钉钥匙锁箱柜宝钻晶玉玛瑙"
    "旧崭极传说觉醒进阶终极进击疯狂暴走远古传承神秘虚空维度时空"
    "复古强化开关机关发射扫射连射散射轨导飞标镖回旋"
    "萨满巫医贼盗贼杀手忍将军领主国王皇后公主贵族农夫矿工厨娘"
    "网织碎裂残页块点数条层种颗粒瓶壶杯盘碗筷勺"
    "实实验体异变异化机械体辐射热能镭射离子质子电浆脉冲"
    "黄金白银黑曜翡翠琥珀珍珠珊瑚玛瑙",
)


def norm_key(text: str) -> str:
    return re.sub(r"[^a-z0-9]+", "", text.lower())


def norm_zh(text: str) -> str:
    s = text.translate(TRAD_TO_SIMP).strip().lower()
    s = re.sub(r"[\s·•\-_:：()（）\[\]【】'\"“”]+", "", s)
    return s


def api_query(params: dict[str, Any], retries: int = 3) -> dict[str, Any]:
    q = dict(params)
    q["format"] = "json"
    url = f"{API_ENDPOINT}?{urllib.parse.urlencode(q)}"
    last_err: Exception | None = None
    for attempt in range(retries):
        try:
            req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
            with urllib.request.urlopen(req, timeout=25) as resp:
                return json.loads(resp.read().decode("utf-8"))
        except Exception as exc:
            last_err = exc
            time.sleep(0.8 * (attempt + 1))
    raise RuntimeError(f"MediaWiki API failed ({url}): {last_err}")


def list_allimages_by_prefix(prefix: str) -> list[dict[str, Any]]:
    results: list[dict[str, Any]] = []
    cont: dict[str, Any] = {}
    while True:
        params: dict[str, Any] = {
            "action": "query",
            "list": "allimages",
            "aiprefix": prefix,
            "aiprop": "url|size",
            "ailimit": 500,
        }
        params.update(cont)
        data = api_query(params)
        results.extend(data.get("query", {}).get("allimages", []))
        if "continue" in data:
            cont = data["continue"]
        else:
            break
    return results


def resolve_file_urls(file_titles: list[str]) -> dict[str, str]:
    """批量将 File:xxx 列表解析为真实图片下载 URL。"""
    unique = sorted({t if t.startswith("File:") else f"File:{t}" for t in file_titles if t})
    urls: dict[str, str] = {}
    for i in range(0, len(unique), 50):
        batch = unique[i : i + 50]
        data = api_query({
            "action": "query",
            "titles": "|".join(batch),
            "prop": "imageinfo",
            "iiprop": "url",
            "redirects": 1,
        })
        # 建立规范化与重定向映射，确保原始 key 能找回结果
        norm_map: dict[str, str] = {}
        for item in data.get("query", {}).get("normalized", []):
            norm_map[item["from"]] = item["to"]
        redir_map: dict[str, str] = {}
        for item in data.get("query", {}).get("redirects", []):
            redir_map[item["from"]] = item["to"]

        title_to_url: dict[str, str] = {}
        for page in data.get("query", {}).get("pages", {}).values():
            if "missing" in page:
                continue
            ii = page.get("imageinfo")
            if ii and ii[0].get("url"):
                title_to_url[page["title"]] = ii[0]["url"]

        for orig in batch:
            cur = norm_map.get(orig, orig)
            cur = redir_map.get(cur, cur)
            if cur in title_to_url:
                urls[orig] = title_to_url[cur]
                urls[cur] = title_to_url[cur]
    return urls


def build_heroes_and_skills_manifest(
    strings: dict[str, Any],
    overrides: dict[str, Any],
) -> tuple[dict[str, dict[str, Any]], dict[str, dict[str, Any]]]:
    hero_names: dict[str, str] = overrides.get("hero_fandom_names", {})
    skins_dict: dict[str, dict[str, str]] = strings.get("skins", {})
    skills_dict: dict[str, dict[str, str]] = strings.get("skills", {})

    heroes_manifest: dict[str, dict[str, Any]] = {}
    skills_manifest: dict[str, dict[str, Any]] = {}

    print("[1/5] 正在索引 42 个角色及皮肤（像素图 + 高清立绘）...")
    # 1) 按角色 Fandom 前缀并发枚举 allimages（含直链 url）
    def fetch_hero_images(pair: tuple[str, str]) -> tuple[str, str, list[dict[str, Any]]]:
        hk, fandom_name = pair
        prefix = fandom_name.replace(" ", "_") + "_"
        imgs = list_allimages_by_prefix(prefix)
        return hk, fandom_name, imgs

    with ThreadPoolExecutor(max_workers=8) as pool:
        futures = [pool.submit(fetch_hero_images, item) for item in hero_names.items()]
        for fut in as_completed(futures):
            hk, fandom_name, imgs = fut.result()
            prefix_esc = re.escape(fandom_name.replace(" ", "_"))
            sprite_re = re.compile(rf"^{prefix_esc}_(\d+)\.(gif|png|webp)$", re.IGNORECASE)
            art_re = re.compile(rf"^{prefix_esc}_(\d+)_art\.(png|jpg|jpeg|webp)$", re.IGNORECASE)
            portrait_re = re.compile(rf"^{prefix_esc}_(\d+)_portrait\.(png|jpg|jpeg|webp)$", re.IGNORECASE)
            card_re = re.compile(rf"^{prefix_esc}_(\d+)_card\.(png|jpg|jpeg|webp)$", re.IGNORECASE)

            sprites_by_idx: dict[str, dict[str, Any]] = {}
            arts_by_idx: dict[str, dict[str, Any]] = {}
            portraits_by_idx: dict[str, dict[str, Any]] = {}
            cards_by_idx: dict[str, dict[str, Any]] = {}

            for img in imgs:
                name = img["name"]
                url = img.get("url")
                if not url:
                    continue
                if m := sprite_re.match(name):
                    idx = str(int(m.group(1)))
                    # 优先 gif（标准站立帧），其次 png
                    if idx not in sprites_by_idx or name.lower().endswith(".gif"):
                        sprites_by_idx[idx] = {"file": f"File:{name}", "url": url, "kind": "sprite"}
                elif m := art_re.match(name):
                    idx = str(int(m.group(1)))
                    arts_by_idx[idx] = {"file": f"File:{name}", "url": url, "kind": "art"}
                elif m := portrait_re.match(name):
                    idx = str(int(m.group(1)))
                    portraits_by_idx[idx] = {"file": f"File:{name}", "url": url, "kind": "art"}
                elif m := card_re.match(name):
                    idx = str(int(m.group(1)))
                    cards_by_idx[idx] = {"file": f"File:{name}", "url": url, "kind": "art"}

            # 合并词库已知皮肤索引与 Wiki 已有索引
            known_indices = (
                set(skins_dict.get(hk, {}).keys())
                | set(sprites_by_idx.keys())
                | set(arts_by_idx.keys())
                | set(portraits_by_idx.keys())
                | set(cards_by_idx.keys())
            )
            for idx in sorted(known_indices, key=lambda x: int(x) if x.isdigit() else 9999):
                if idx in sprites_by_idx:
                    heroes_manifest[f"{hk}_{idx}_sprite"] = sprites_by_idx[idx]
                if idx in arts_by_idx:
                    heroes_manifest[f"{hk}_{idx}_art"] = arts_by_idx[idx]
                elif idx in portraits_by_idx:
                    heroes_manifest[f"{hk}_{idx}_art"] = portraits_by_idx[idx]
                elif idx in cards_by_idx:
                    heroes_manifest[f"{hk}_{idx}_art"] = cards_by_idx[idx]

    print(f"      角色/皮肤匹配条目：{len(heroes_manifest)}")

    # 2) 索引技能图标：拉取全部 File:Skill_* + 42 个角色页的 skill1/2/3 字段
    print("[2/5] 正在索引 105 个技能图标...")
    skill_imgs = list_allimages_by_prefix("Skill_")
    skill_lookup: dict[str, dict[str, Any]] = {}
    for img in skill_imgs:
        name = img["name"]
        url = img.get("url")
        if not url or not name.lower().endswith((".png", ".webp", ".gif")):
            continue
        stem = re.sub(r"^Skill_", "", name, flags=re.IGNORECASE)
        stem = re.sub(r"\.(png|webp|gif)$", "", stem, flags=re.IGNORECASE)
        skill_lookup[norm_key(stem)] = {"file": f"File:{name}", "url": url, "kind": "sprite"}

    # 批量读取 42 个角色页 wikitext
    fandom_to_hk = {v: k for k, v in hero_names.items()}
    hero_titles = list(hero_names.values())
    for i in range(0, len(hero_titles), 25):
        batch = hero_titles[i : i + 25]
        data = api_query({
            "action": "query",
            "titles": "|".join(batch),
            "prop": "revisions",
            "rvprop": "content",
            "rvslots": "main",
            "redirects": 1,
        })
        for page in data.get("query", {}).get("pages", {}).values():
            title = page.get("title", "")
            hk = fandom_to_hk.get(title)
            if not hk:
                # 尝试忽略大小写匹配
                for fn, k in fandom_to_hk.items():
                    if fn.lower() == title.lower():
                        hk = k
                        break
            if not hk:
                continue
            revs = page.get("revisions") or []
            if not revs:
                continue
            wikitext = revs[0].get("slots", {}).get("main", {}).get("*", "")
            for sidx in range(len(skills_dict.get(hk, {})) or 3):
                pat = rf"\|\s*skill{sidx + 1}\s*=\s*([^\n|{{}}]+)"
                m = re.search(pat, wikitext)
                if not m:
                    continue
                raw_name = re.sub(r"\[\[([^|\]]+\|)?([^\]]+)\]\]", r"\2", m.group(1)).strip()
                raw_name = re.sub(r"<[^>]+>", "", raw_name).strip()
                nk = norm_key(raw_name)
                if nk in skill_lookup:
                    skills_manifest[f"{hk}_{sidx}"] = skill_lookup[nk]
                else:
                    # 尝试前缀/包含模糊匹配
                    for sk_norm, entry in skill_lookup.items():
                        if nk and (nk == sk_norm or (len(nk) >= 6 and (nk in sk_norm or sk_norm in nk))):
                            skills_manifest[f"{hk}_{sidx}"] = entry
                            break

    print(f"      技能图标匹配条目：{len(skills_manifest)}")
    return dict(sorted(heroes_manifest.items())), dict(sorted(skills_manifest.items()))


def build_pets_manifest(
    strings: dict[str, Any],
    overrides: dict[str, Any],
) -> dict[str, dict[str, Any]]:
    print("[3/5] 正在索引宠物像素图...")
    pet_overrides: dict[str, str] = overrides.get("pets", {})
    pet_keys = list(strings.get("pets", {}).keys())

    # 预先拉取所有 Pet_* 图片便于自动回退匹配
    all_pet_imgs = list_allimages_by_prefix("Pet_")
    pet_img_by_norm: dict[str, dict[str, Any]] = {}
    for img in all_pet_imgs:
        name = img["name"]
        url = img.get("url")
        if not url:
            continue
        if any(x in name.lower() for x in ("animation", "skill", "affinity", "food", "icon", "keeper")):
            continue
        stem = re.sub(r"^Pet_", "", name, flags=re.IGNORECASE)
        stem = re.sub(r"\.(gif|png|webp)$", "", stem, flags=re.IGNORECASE)
        nk = norm_key(stem)
        if nk not in pet_img_by_norm or name.lower().endswith(".gif"):
            pet_img_by_norm[nk] = {"file": f"File:{name}", "url": url, "kind": "sprite"}

    file_titles = [pet_overrides[k] for k in pet_keys if k in pet_overrides]
    resolved_urls = resolve_file_urls(file_titles)

    pets_manifest: dict[str, dict[str, Any]] = {}
    for pk in pet_keys:
        if pk in pet_overrides:
            ft = pet_overrides[pk]
            if ft in resolved_urls:
                pets_manifest[pk] = {"file": ft, "url": resolved_urls[ft], "kind": "sprite"}
                continue
        nk = norm_key(pk)
        if nk in pet_img_by_norm:
            pets_manifest[pk] = pet_img_by_norm[nk]

    print(f"      宠物匹配条目：{len(pets_manifest)}/{len(pet_keys)}")
    return dict(sorted(pets_manifest.items()))


def build_items_manifest(
    strings: dict[str, Any],
    overrides: dict[str, Any],
) -> dict[str, dict[str, Any]]:
    print("[4/5] 正在索引材料、植物、种子与客厅设施...")
    item_overrides: dict[str, str] = overrides.get("items", {})
    resolved_urls = resolve_file_urls(list(item_overrides.values()))

    items_manifest: dict[str, dict[str, Any]] = {}
    for key, ft in item_overrides.items():
        if ft in resolved_urls:
            items_manifest[key] = {"file": ft, "url": resolved_urls[ft], "kind": "sprite"}

    # 补充索引 Category:Plants 未覆盖的植物
    entities: dict[str, str] = strings.get("entities", {})
    unmapped_plants = [
        k for k in entities
        if k.startswith("plant_") and not k.endswith("_seed") and not k.startswith("plant_pot") and k not in items_manifest
    ]
    if unmapped_plants:
        cat_data = api_query({
            "action": "query",
            "list": "categorymembers",
            "cmtitle": "Category:Plants",
            "cmlimit": 200,
        })
        plant_titles = [m["title"] for m in cat_data.get("query", {}).get("categorymembers", [])]
        plant_title_by_norm = {norm_key(re.sub(r"\s*\(Plant\)$", "", t)): t for t in plant_titles}
        candidate_files: dict[str, str] = {}
        for pk in unmapped_plants:
            raw = pk[len("plant_") :]
            nk = norm_key(raw)
            if nk in plant_title_by_norm:
                candidate_files[pk] = f"File:{plant_title_by_norm[nk]}.png"
        if candidate_files:
            extra_urls = resolve_file_urls(list(candidate_files.values()))
            for pk, ft in candidate_files.items():
                if ft in extra_urls:
                    items_manifest[pk] = {"file": ft, "url": extra_urls[ft], "kind": "sprite"}

    print(f"      材料/植物/设施直接匹配条目：{len(items_manifest)}（注：碎片/蓝图/种子在 App 内还会自动复用英雄/武器/植物图）")
    return dict(sorted(items_manifest.items()))


def build_weapons_manifest(
    strings: dict[str, Any],
    overrides: dict[str, Any],
) -> tuple[dict[str, dict[str, Any]], dict[str, dict[str, Any]]]:
    print("[5/6] 正在索引全武器与武器皮肤像素图（1,700+ Wiki 武器图）...")
    weapons: dict[str, str] = strings.get("weapons", {})
    weapon_skins_catalog: dict[str, list[str]] = strings.get("weapon_skins", {})
    zh_en_overrides: dict[str, str] = overrides.get("weapons_zh_en", {})

    # 1) 枚举所有 File:Sprite_*.png（一次性带回 URL）
    sprite_imgs = list_allimages_by_prefix("Sprite_")
    sprite_by_norm: dict[str, dict[str, Any]] = {}
    skin_sprites_by_base: dict[str, list[tuple[str, dict[str, Any]]]] = {}
    skip_suffixes = (
        "_bullet", "_missile", "_shell", "_arrow", "_barrier", "_charge", "_charging",
        "_siege", "_attack", "_explosion", "_effect", "_slash", "_laser", "_beam",
        "_trail", "_proj", "_projectile", "_swing", "_idle", "_alt", "_sword",
        "_special", "_wave", "_orb", "_ring", "_hit", "_fire", "_ice", "_poison",
        "_shock", "_melee", "_open", "_close", "_broken", "_empty", "_full", "_glow",
        "_hold", "_throw", "_spin", "_summon", "_turret", "_drone", "_pet", "_shield",
        "_scope", "_reload", "_pellet", "_plant", "_unupgrade", "_upgraded",
    )

    for img in sprite_imgs:
        name = img["name"]
        url = img.get("url")
        if not url or not name.lower().endswith((".png", ".gif", ".webp")):
            continue
        stem = re.sub(r"^Sprite_", "", name, flags=re.IGNORECASE)
        stem = re.sub(r"\.(png|gif|webp)$", "", stem, flags=re.IGNORECASE)
        if "_-_" in stem:
            left, right = stem.split("_-_", 1)
            ll, rl = left.lower(), right.lower()
            if not any(ll.endswith(s) or rl.endswith(s) for s in skip_suffixes):
                bn = norm_key(left)
                skin_sprites_by_base.setdefault(bn, []).append(
                    (right.replace("_", " "), {"file": f"File:{name}", "url": url, "kind": "sprite"})
                )
            continue
        nk = norm_key(stem)
        # 优先保留无后缀主图（跳过 _old / _upgraded / _handmade 等变体冲突）
        if nk not in sprite_by_norm:
            sprite_by_norm[nk] = {"file": f"File:{name}", "url": url, "kind": "sprite"}

    # 2) 拉取 Category:Weapons 的 zh / zh-tw langlinks，构建 中文名 -> 英文页名 映射
    zh_to_en: dict[str, str] = {}
    for zh_name, en_name in zh_en_overrides.items():
        zh_to_en[norm_zh(zh_name)] = en_name

    cont: dict[str, Any] = {}
    while True:
        params: dict[str, Any] = {
            "action": "query",
            "generator": "categorymembers",
            "gcmtitle": "Category:Weapons",
            "gcmlimit": 50,
            "prop": "langlinks",
            "lllimit": 500,
        }
        params.update(cont)
        data = api_query(params)
        for page in data.get("query", {}).get("pages", {}).values():
            en_title = page.get("title", "")
            for ll in page.get("langlinks", []):
                if ll.get("lang") in ("zh", "zh-tw", "zh-hans", "zh-hant"):
                    nz = norm_zh(ll.get("*", ""))
                    if nz and nz not in zh_to_en:
                        zh_to_en[nz] = en_title
        if "continue" in data:
            cont = data["continue"]
        else:
            break

    # 2b) 反向拉取 zh-tw / zh Wiki 指向英文页的 langlinks，进一步提高武器中文名命中率
    for lang_wiki in ("https://soul-knight.fandom.com/zh-tw/api.php", "https://soul-knight.fandom.com/zh/api.php"):
        cont_zh: dict[str, Any] = {}
        while True:
            q_zh: dict[str, Any] = {
                "action": "query",
                "generator": "allpages",
                "gaplimit": 50,
                "prop": "langlinks",
                "lllang": "en",
                "format": "json",
            }
            q_zh.update(cont_zh)
            try:
                req = urllib.request.Request(
                    f"{lang_wiki}?{urllib.parse.urlencode(q_zh)}",
                    headers={"User-Agent": USER_AGENT},
                )
                with urllib.request.urlopen(req, timeout=20) as resp:
                    d_zh = json.loads(resp.read().decode("utf-8"))
            except Exception:
                break
            for page in d_zh.get("query", {}).get("pages", {}).values():
                zh_title = page.get("title", "")
                for ll in page.get("langlinks", []):
                    if ll.get("lang") == "en":
                        nz = norm_zh(zh_title)
                        if nz and nz not in zh_to_en:
                            zh_to_en[nz] = ll.get("*", "")
            if "continue" in d_zh:
                cont_zh = d_zh["continue"]
            else:
                break

    # 3) 多策略匹配每把武器，并记录命中的英文 norm_key 以便匹配武器皮肤图
    weapons_manifest: dict[str, dict[str, Any]] = {}
    matched_norm_by_wid: dict[str, str] = {}
    for wkey, zh_name in weapons.items():
        # 策略 A：通过中文名 -> 英文名（手写优先 + langlinks 补全）
        en_name = zh_en_overrides.get(zh_name) or zh_to_en.get(norm_zh(zh_name))
        if en_name:
            nk = norm_key(en_name)
            matched_norm_by_wid[wkey] = nk
            if nk in sprite_by_norm:
                weapons_manifest[wkey] = sprite_by_norm[nk]
                continue

        # 策略 B：中文名本身是英文/数字（如 AK-47, M14, M4, MP5, UMP9 等）
        if re.fullmatch(r"[A-Za-z0-9\s\-+.'\"]+", zh_name.strip()):
            nk = norm_key(zh_name)
            matched_norm_by_wid[wkey] = nk
            if nk in sprite_by_norm:
                weapons_manifest[wkey] = sprite_by_norm[nk]
                continue

        # 策略 C：从英文键名推断（weapon_amazing_staff -> amazingstaff）
        stripped = re.sub(r"^(weapon_|m_mech_|m_mecha_|transform_weapon_)", "", wkey)
        if stripped and not stripped.isdigit():
            nk = norm_key(stripped)
            if nk in sprite_by_norm:
                matched_norm_by_wid[wkey] = nk
                weapons_manifest[wkey] = sprite_by_norm[nk]
                continue
            # 去掉末尾数字变体再试一次
            nk2 = norm_key(re.sub(r"[_-]?\d+[a-z]?$", "", stripped))
            if nk2 and len(nk2) >= 5 and nk2 in sprite_by_norm:
                matched_norm_by_wid[wkey] = nk2
                weapons_manifest[wkey] = sprite_by_norm[nk2]
                continue

    # 4) 匹配武器皮肤像素图（weapon_skins/<skinID>.webp）
    print("[6/6] 正在匹配武器皮肤像素图...")
    weapon_skins_manifest: dict[str, dict[str, Any]] = {}
    for wid, skin_ids in weapon_skins_catalog.items():
        bn = matched_norm_by_wid.get(wid)
        if not bn:
            continue
        candidates = sorted(skin_sprites_by_base.get(bn, []), key=lambda x: x[0].lower())
        if not candidates:
            continue
        for idx, sid in enumerate(skin_ids):
            chosen = candidates[min(idx, len(candidates) - 1)][1]
            weapon_skins_manifest[sid] = chosen

    print(f"      武器匹配条目：{len(weapons_manifest)}/{len(weapons)}")
    print(f"      武器皮肤匹配条目：{len(weapon_skins_manifest)}/{sum(len(v) for v in weapon_skins_catalog.values())}")
    return dict(sorted(weapons_manifest.items())), dict(sorted(weapon_skins_manifest.items()))


def refresh_manifest() -> dict[str, Any]:
    strings = json.loads(STRINGS_PATH.read_text(encoding="utf-8"))
    overrides = json.loads(OVERRIDES_PATH.read_text(encoding="utf-8"))

    heroes, skills = build_heroes_and_skills_manifest(strings, overrides)
    pets = build_pets_manifest(strings, overrides)
    items = build_items_manifest(strings, overrides)
    weapons, weapon_skins = build_weapons_manifest(strings, overrides)

    manifest = {
        "schema_version": 1,
        "generated_at": datetime.now(timezone.utc).isoformat(),
        "source": "soul-knight.fandom.com",
        "categories": {
            "heroes": heroes,
            "skills": skills,
            "pets": pets,
            "items": items,
            "weapons": weapons,
            "weapon_skins": weapon_skins,
        },
    }
    MANIFEST_PATH.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"\n清单已保存至 {MANIFEST_PATH}")
    return manifest


def convert_to_webp(raw_bytes: bytes, kind: str) -> bytes:
    with Image.open(io.BytesIO(raw_bytes)) as img:
        # 动图取首帧（站立清晰帧）
        try:
            img.seek(0)
        except EOFError:
            pass
        rgba = img.convert("RGBA")

        if kind == "art":
            w, h = rgba.size
            longest = max(w, h)
            if longest > ART_MAX_DIM:
                scale = ART_MAX_DIM / float(longest)
                rgba = rgba.resize(
                    (max(1, int(round(w * scale))), max(1, int(round(h * scale)))),
                    Image.Resampling.LANCZOS,
                )
            out = io.BytesIO()
            rgba.save(out, format="WEBP", quality=ART_WEBP_QUALITY, method=4)
            return out.getvalue()

        # 像素图：裁掉多余全透明外框（保留 1px 边距防边缘裁切），无损 WebP 保持锐利
        bbox = rgba.getbbox()
        if bbox:
            cropped = rgba.crop(bbox)
            padded = Image.new("RGBA", (cropped.width + 2, cropped.height + 2), (0, 0, 0, 0))
            padded.paste(cropped, (1, 1))
            rgba = padded

        out = io.BytesIO()
        rgba.save(out, format="WEBP", lossless=True, quality=SPRITE_WEBP_QUALITY, method=4)
        return out.getvalue()


def download_one(
    category: str,
    key: str,
    entry: dict[str, Any],
    force: bool,
) -> tuple[str, str, str, int]:
    out_dir = ASSETS_DIR / category
    out_dir.mkdir(parents=True, exist_ok=True)
    out_path = out_dir / f"{key}.webp"

    if not force and out_path.is_file() and out_path.stat().st_size > 0:
        return category, key, "skipped", out_path.stat().st_size

    url = entry["url"]
    kind = entry.get("kind", "sprite")
    base_url = url.split("?")[0]
    if kind == "art":
        candidate_urls = [
            url,
            f"{base_url}/scale-to-width-down/{ART_MAX_DIM}",
            base_url,
            f"{base_url}/scale-to-width-down/{ART_MAX_DIM}?format=original",
        ]
    else:
        candidate_urls = [
            url,
            base_url,
            f"{base_url}/scale-to-width-down/256",
            f"{base_url}?format=original",
        ]

    last_err: Exception | None = None
    for attempt in range(len(candidate_urls) + 1):
        target_url = candidate_urls[min(attempt, len(candidate_urls) - 1)]
        try:
            req = urllib.request.Request(target_url, headers={"User-Agent": USER_AGENT})
            with urllib.request.urlopen(req, timeout=20) as resp:
                raw = resp.read()
            webp_bytes = convert_to_webp(raw, kind)
            tmp_path = out_path.with_suffix(".webp.tmp")
            tmp_path.write_bytes(webp_bytes)
            os.replace(tmp_path, out_path)
            return category, key, "downloaded", len(webp_bytes)
        except Exception as exc:
            last_err = exc
            time.sleep(0.5 * (attempt + 1))

    return category, key, f"failed: {last_err}", 0


def print_report(manifest: dict[str, Any]) -> None:
    cats = manifest.get("categories", {})
    print("\n=== Wiki 资产清单覆盖率 ===")
    total = 0
    for cname, entries in cats.items():
        n = len(entries)
        total += n
        if cname == "heroes":
            sp = sum(1 for k in entries if k.endswith("_sprite"))
            ar = sum(1 for k in entries if k.endswith("_art"))
            print(f"  {cname:10s}: {n:4d}（像素图 {sp} · 高清立绘 {ar}）")
        else:
            print(f"  {cname:10s}: {n:4d}")
    print(f"  {'TOTAL':10s}: {total:4d}\n")


def sync_assets(
    manifest: dict[str, Any],
    categories: list[str],
    workers: int,
    force: bool,
    limit: int | None,
) -> int:
    ASSETS_DIR.mkdir(parents=True, exist_ok=True)
    gitkeep = ASSETS_DIR / ".gitkeep"
    if not gitkeep.exists():
        gitkeep.write_text("", encoding="utf-8")

    tasks: list[tuple[str, str, dict[str, Any]]] = []
    cats_map = manifest.get("categories", {})
    for cname in categories:
        entries = cats_map.get(cname, {})
        items = list(entries.items())
        if limit is not None:
            items = items[:limit]
        for key, entry in items:
            tasks.append((cname, key, entry))

    if not tasks:
        print("没有需要同步的任务。")
        return 0

    print(f"开始同步 {len(tasks)} 项资源（并发 {workers}）...")
    stats: dict[str, dict[str, int]] = {
        c: {"downloaded": 0, "skipped": 0, "failed": 0, "bytes": 0}
        for c in categories
    }
    failures: list[str] = []
    done = 0
    t0 = time.time()

    with ThreadPoolExecutor(max_workers=workers) as pool:
        futs = [pool.submit(download_one, c, k, e, force) for c, k, e in tasks]
        for fut in as_completed(futs):
            cat, key, status, size = fut.result()
            done += 1
            if status == "downloaded":
                stats[cat]["downloaded"] += 1
                stats[cat]["bytes"] += size
            elif status == "skipped":
                stats[cat]["skipped"] += 1
                stats[cat]["bytes"] += size
            else:
                stats[cat]["failed"] += 1
                failures.append(f"{cat}/{key}: {status}")
            if done % 100 == 0 or done == len(tasks):
                elapsed = time.time() - t0
                print(f"  进度 {done}/{len(tasks)} ({elapsed:.1f}s)")

    # 统计当前目录实际存在的全部 .webp 写入 meta.json
    meta_counts: dict[str, int] = {}
    total_bytes = 0
    for cname in ("heroes", "skills", "pets", "items", "weapons", "weapon_skins"):
        cdir = ASSETS_DIR / cname
        if cdir.is_dir():
            files = list(cdir.glob("*.webp"))
            meta_counts[cname] = len(files)
            total_bytes += sum(f.stat().st_size for f in files)
        else:
            meta_counts[cname] = 0

    meta = {
        "updated_at": datetime.now(timezone.utc).isoformat(),
        "counts": meta_counts,
        "total_files": sum(meta_counts.values()),
        "total_bytes": total_bytes,
    }
    (ASSETS_DIR / "meta.json").write_text(json.dumps(meta, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    print("\n=== 同步完成 ===")
    for cname in categories:
        s = stats[cname]
        mb = s["bytes"] / (1024 * 1024)
        print(
            f"  {cname:10s}: 新增 {s['downloaded']:4d} · 跳过 {s['skipped']:4d} · 失败 {s['failed']:3d} · 体积 {mb:6.2f} MB"
        )
    print(f"  本地总资产：{meta['total_files']} 张，共 {total_bytes / (1024 * 1024):.2f} MB")

    if failures:
        print(f"\n失败明细（前 15 条，共 {len(failures)} 条）：")
        for line in failures[:15]:
            print("  -", line)
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description="同步 Soul Knight Fandom Wiki 图片资产到 iOS 资源目录")
    parser.add_argument("--refresh-manifest", action="store_true", help="重新向 Fandom Wiki API 索引并刷新清单")
    parser.add_argument("--report", action="store_true", help="仅打印清单覆盖率，不下载图片")
    parser.add_argument("--categories", default="heroes,skills,pets,items,weapons,weapon_skins", help="逗号分隔的分类列表")
    parser.add_argument("--workers", type=int, default=6, help="并发下载线程数")
    parser.add_argument("--force", action="store_true", help="强制重新下载覆盖已有 WebP")
    parser.add_argument("--limit", type=int, default=None, help="每个分类最多下载 N 张（测试用）")
    args = parser.parse_args()

    if args.refresh_manifest or not MANIFEST_PATH.is_file():
        manifest = refresh_manifest()
    else:
        manifest = json.loads(MANIFEST_PATH.read_text(encoding="utf-8"))

    print_report(manifest)
    if args.report:
        return 0

    cats = [c.strip() for c in args.categories.split(",") if c.strip()]
    return sync_assets(manifest, cats, workers=max(1, args.workers), force=args.force, limit=args.limit)


if __name__ == "__main__":
    sys.exit(main())
