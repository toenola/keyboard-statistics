#!/usr/bin/env python3
"""Convert local QMK and VIA v3 sources into the read-only keyboard catalog."""
import argparse
from collections import Counter, defaultdict
import json
import math
from pathlib import Path
import re
import sqlite3
import string

ROOT = Path(__file__).resolve().parents[1]
LABELS = {int(n): json.loads(label) for n, label in re.findall(
    r'(\d+): ("(?:[^"\\]|\\.)*")', (ROOT / "Sources/StatsCore/Keys.swift").read_text())}
CODES = {label: code for code, label in LABELS.items()}
LETTERS = {CODES[c] for c in string.ascii_uppercase}
ALIASES = {
    36: "ENT ENTER RETURN RET", 48: "TAB", 49: "SPC SPACE", 51: "BSPC BACKSPACE",
    53: "ESC ESCAPE GESC GRAVE_ESCAPE", 55: "LGUI RGUI LCMD RCMD LWIN RWIN LEFT_GUI RIGHT_GUI",
    56: "LSFT RSFT LSHIFT RSHIFT LEFT_SHIFT RIGHT_SHIFT", 57: "CAPS CAPS_LOCK LCAP LOCKING_CAPS_LOCK",
    58: "LALT RALT LOPT ROPT LEFT_ALT RIGHT_ALT", 59: "LCTL RCTL LCTRL RCTRL LEFT_CTRL RIGHT_CTRL",
    27: "MINS MINUS UNDS UNDERSCORE", 24: "EQL EQUAL PLUS", 33: "LBRC LEFT_BRACKET LCBR LEFT_CURLY_BRACE",
    30: "RBRC RIGHT_BRACKET RCBR RIGHT_CURLY_BRACE", 42: "BSLS BACKSLASH PIPE NUHS NONUS_HASH",
    10: "NUBS NONUS_BACKSLASH", 41: "SCLN SEMICOLON COLN COLON", 39: "QUOT QUOTE DQUO DOUBLE_QUOTE",
    50: "GRV GRAVE TILD TILDE", 43: "COMM COMMA LT LEFT_ANGLE_BRACKET",
    47: "DOT GT RIGHT_ANGLE_BRACKET", 44: "SLSH SLASH QUES QUESTION",
    18: "EXLM EXCLAIM", 19: "AT", 20: "HASH", 21: "DLR DOLLAR", 23: "PERC PERCENT",
    22: "CIRC CIRCUMFLEX", 26: "AMPR AMPERSAND", 28: "ASTR ASTERISK",
    25: "LPRN LEFT_PAREN", 29: "RPRN RIGHT_PAREN",
    65: "PDOT KP_DOT", 67: "PAST KP_ASTERISK", 69: "PPLS KP_PLUS", 71: "NUM NUM_LOCK",
    75: "PSLS KP_SLASH", 76: "PENT KP_ENTER", 78: "PMNS KP_MINUS", 81: "PEQL KP_EQUAL",
    95: "PCMM KP_COMMA", 93: "INT3 INTERNATIONAL_3", 94: "INT1 INTERNATIONAL_1",
    102: "LNG2 LANG_2", 104: "LNG1 LANG_1", 105: "PSCR PRINT_SCREEN", 107: "SCRL SCROLL_LOCK",
    110: "APP APPLICATION MENU", 113: "PAUS PAUSE", 114: "INS INSERT HELP", 115: "HOME",
    116: "PGUP PAGE_UP", 117: "DEL DELETE", 119: "END", 121: "PGDN PAGE_DOWN",
    123: "LEFT", 124: "RGHT RIGHT", 125: "DOWN", 126: "UP",
}
KC = {word: code for code, names in ALIASES.items() for word in names.split()}
for label in list(string.ascii_uppercase + string.digits) + ["F%d" % i for i in range(1, 21)]:
    KC[label] = CODES[label]
for digit in string.digits:
    KC["P" + digit] = KC["KP_" + digit] = CODES["Num " + digit]


class Skip(Exception):
    pass


def read(path):
    text = path.read_text(encoding="utf-8-sig")
    if re.search(r'GPL-2\.0-only|SPDX-License-Identifier:.*?\bGPL-2\.0(?![+\w.-]|\s+or later)', text, re.I):
        raise Skip("license")
    return re.sub(r'("(?:[^"\\]|\\.)*")|//[^\n]*|/\*.*?\*/', lambda m: m[1] or "", text, flags=re.S)


def load(path):
    return json.loads(re.sub(r',(\s*[}\]])', r'\1', read(path)))


def merge(base, extra):
    for key, value in extra.items():
        if isinstance(value, dict) and isinstance(base.get(key), dict):
            merge(base[key], value)
        else:
            base[key] = value


def arguments(text):
    depth = start = 0
    result = []
    for i, c in enumerate(text):
        if c == "(":
            depth += 1
        elif c == ")":
            if not depth:
                if text[start:i].strip():
                    result.append(text[start:i].strip())
                return result
            depth -= 1
        elif c == "," and not depth:
            result.append(text[start:i].strip())
            start = i + 1
    raise Skip("unclosed keymap")


def code(token, aliases, seen=()):
    if token in aliases:
        if token in seen:
            return 63
        return code(aliases[token], aliases, seen + (token,))
    call = re.fullmatch(r'(\w+)\s*\((.*\))', token, re.S)
    if call and (call[1] in ("LT", "MT", "S", "C", "A", "G", "HYPR", "MEH", "LCAG", "LCA", "LSA")
                 or call[1].endswith("_T") or re.fullmatch(r'[LR](CTL|SFT|ALT|GUI|CMD|OPT|WIN)', call[1])):
        return code(arguments(call[2])[-1], aliases, seen)
    if token == "SC_LSPO":
        return 25
    if token == "SC_RSPC":
        return 29
    if token in ("QK_GESC", "QK_GRAVE_ESCAPE"):
        return 53
    return KC.get(token[3:], 63) if token.startswith("KC_") else 63


def keymap(folder):
    path = folder / "keymap.json"
    if path.exists():
        data = load(path)
        if "layers" in data:
            return data["layout"], [code(t.strip(), {}) for t in data["layers"][0]]
    path = folder / "keymap.c"
    if not path.exists():
        return None
    text = read(path).replace("\\\n", "")
    aliases = dict(re.findall(r'^[ \t]*#\s*define\s+(\w+)[ \t]+([^\n]+)', text, re.M))
    aliases = {k: v.strip() for k, v in aliases.items()}
    match = re.search(r'\bkeymaps\s*\[.*?=\s*\{', text, re.S)
    if not match:
        return None
    body = text[match.end():].split("};", 1)[0]
    zero = re.search(r'\[\s*0\s*\]\s*=', body)
    start = zero.end() if zero else 0
    call = re.search(r'\b(LAYOUT\w*)\s*\(', body[start:])
    if not call:
        return None
    tokens = arguments(body[start + call.end():])
    return call[1], [code(t, aliases) for t in tokens]


def qmk_info(root, file):
    info = {}
    chain = []
    directory = file.parent
    while directory != root / "keyboards":
        chain.append(directory)
        directory = directory.parent
    for directory in reversed(chain):
        for name in ("info.json", "keyboard.json"):
            if (directory / name).exists():
                merge(info, load(directory / name))
    return chain, info


def qmk_board(root, chain, info):
    layouts = info.get("layouts", {})
    aliases = info.get("layout_aliases", {})
    if not layouts:
        raise Skip("no layouts")
    mapping = None
    for directory in chain:
        mapping = keymap(directory / "keymaps/default")
        if mapping:
            break
    if not mapping:
        for name in info.get("community_layouts", []):
            layout = "LAYOUT_" + name
            if aliases.get(layout, layout) in layouts:
                mapping = keymap(root / "layouts/default" / name / ("default_" + name))
                if mapping:
                    break
    if not mapping:
        raise Skip("no default keymap")
    name, codes = mapping
    name = aliases.get(name, name)
    if name not in layouts and len(layouts) == 1:
        name = next(iter(layouts))
    if name not in layouts:
        raise Skip("unknown layout")
    keys = layouts[name]["layout"]
    if len(keys) != len(codes):
        raise Skip("key count mismatch")
    if not LETTERS.issubset(codes):
        raise Skip("incomplete alphabet")
    return keys, codes


def position(x, y, w, h, r, rx, ry):
    # KLE and QMK rotate around (rx, ry); KeyCap rotates about the origin.
    a = math.radians(r)
    c, s = math.cos(a), math.sin(a)
    return (x + (c - 1) * rx + s * ry, y - s * rx + (c - 1) * ry, w, h, r)


def geometry(key):
    return position(key["x"], key["y"], key.get("w", 1), key.get("h", 1),
                    key.get("r", 0), key.get("rx", 0), key.get("ry", 0))


def via_options(data):
    # KLE property blocks change the pen position. Size and decal apply to one key.
    fixed = []
    groups = defaultdict(lambda: defaultdict(list))
    x = y = rx = ry = r = 0
    for row in data["layouts"]["keymap"]:
        if not isinstance(row, list):
            continue
        w = h = 1
        decal = False
        for item in row:
            if isinstance(item, dict):
                if "rx" in item or "ry" in item:
                    rx, ry = item.get("rx", rx), item.get("ry", ry)
                    x, y = rx, ry
                r = item.get("r", r)
                x += item.get("x", 0)
                y += item.get("y", 0)
                w, h = item.get("w", w), item.get("h", h)
                decal = item.get("d", False)
                continue
            legend = item.split("\n")
            if not decal:
                matrix = tuple(map(int, legend[0].split(",")))
                dest = fixed
                if len(legend) >= 4 and legend[3]:
                    group, choice = map(int, legend[3].split(","))
                    dest = groups[group][choice]
                dest.append((matrix, position(x, y, w, h, r, rx, ry), any(re.fullmatch(r'e\d+', s) for s in legend)))
            x += w
            w = h = 1
            decal = False
        x = rx
        y += 1
    # VIA parks alternatives outside the board. Align each with option zero.
    options = []
    for choices in groups.values():
        variants = []
        for n, keys in sorted(choices.items()):
            left = min(k[1][0] for k in keys)
            top = min(k[1][1] for k in keys)
            if n == 0:
                anchor = left, top
            elif 0 not in choices:
                raise Skip("missing option origin")
            variants.append([(m, (x + anchor[0] - left, y + anchor[1] - top, w, h, r), enc)
                             for m, (x, y, w, h, r), enc in keys])
        options.append(variants)
    return fixed, options


def via_keys(options, keys, codes):
    fixed, groups = options
    matrix = {tuple(k["matrix"]): c for k, c in zip(keys, codes)}
    chosen = fixed.copy()
    for variants in groups:
        chosen.extend(min(variants, key=lambda v: len(matrix.keys() ^ {k[0] for k in v})))
    if len(chosen) != len(keys) or {k[0] for k in chosen} != matrix.keys():
        raise Skip("matrix mismatch")
    result = [(g, 63 if enc else matrix[m]) for m, g, enc in chosen]
    if not LETTERS.issubset(c for _, c in result):
        raise Skip("incomplete alphabet")
    return result


def overlaps(keys):
    # Separating axes of both rectangles, allowing for the gap drawn by Heatmap.
    previous = []
    for (x, y, w, h, r), _ in keys:
        a = math.radians(r)
        u = complex(math.cos(a), math.sin(a))
        v = u * 1j
        center = complex(x + w / 2, y + h / 2) * u
        dx, dy = u * (w - 5/60) / 2, v * (h - 5/60) / 2
        width, height = abs(dx.real) + abs(dy.real), abs(dx.imag) + abs(dy.imag)
        for other, ow, oh, ox, oy, ou, ov in previous:
            delta = center - other
            if abs(delta.real) >= width + ow or abs(delta.imag) >= height + oh:
                continue
            for axis in (u, v, ou, ov):
                axis = axis.conjugate()
                if abs((delta * axis).real) >= sum(abs((d * axis).real) for d in (dx, dy, ox, oy)):
                    break
            else:
                return True
        previous.append((center, width, height, dx, dy, u, v))
    return False


def canonical(keys):
    result = []
    for shape, value in keys:
        if (value not in LABELS or not all(type(n) in (int, float) and math.isfinite(n) for n in shape)
                or shape[2] <= 0 or shape[3] <= 0):
            raise Skip("invalid key")
        rounded = tuple(round(float(n), 4) or 0 for n in shape)
        if not rounded[2] or not rounded[3]:
            raise Skip("invalid size")
        result.append((rounded, value))
    return tuple(sorted(result))


def usb_id(vid, pid):
    pair = (int(vid, 16), int(pid, 16))
    if not all(0 <= n <= 65535 for n in pair):
        raise Skip("invalid USB ID")
    return pair


def serialize(keys):
    rows = []
    for (x, y, w, h, r), code in keys:
        row = dict(code=code, x=x, y=y, w=w, r=r)
        if h != 1:
            row["h"] = h
        rows.append(row)
    return json.dumps(rows, separators=(",", ":"), allow_nan=False)


def via_only(options, shapes):
    fixed, groups = options
    # Test exact geometry, including every position and rotation, without guessing keycodes.
    def signature(keys):
        positions = frozenset(tuple(round(n, 4) for n in g) for _, g, _ in keys)
        if len(positions) != len(keys):
            raise Skip("overlap")
        return positions

    base = signature(fixed)
    variants = [[signature(v) for v in choices] for choices in groups]

    def matches(remaining, index):
        if index == len(variants):
            return not remaining
        return any(v <= remaining and matches(remaining - v, index + 1)
                   for v in variants[index])

    for shape, candidates in shapes.items():
        if base <= shape and matches(shape - base, 0):
            if len(candidates) != 1:
                raise Skip("conflicting keymaps")
            return next(iter(candidates))
    raise Skip("no exact geometry")


def save(output, boards):
    output.unlink(missing_ok=True)
    db = sqlite3.connect(output)
    db.executescript("""
        CREATE TABLE layouts(id INTEGER PRIMARY KEY, keys TEXT NOT NULL);
        CREATE TABLE keyboards(id TEXT PRIMARY KEY, name TEXT NOT NULL, vendor TEXT NOT NULL,
            vid INTEGER NOT NULL, pid INTEGER NOT NULL, layout_id INTEGER NOT NULL REFERENCES layouts(id),
            source TEXT NOT NULL) WITHOUT ROWID;
        CREATE INDEX devices ON keyboards(vid,pid,layout_id);
        CREATE INDEX names ON keyboards(vendor COLLATE NOCASE,name COLLATE NOCASE);
    """)
    names = Counter(row[1].casefold() for row in boards)
    ids = {}
    for ident, name, vendor, (vid, pid), keys, source in sorted(boards):
        if names[name.casefold()] > 1:
            name += " (" + ident.split("/", 1)[1] + ")"
        if keys not in ids:
            ids[keys] = len(ids) + 1
            db.execute("INSERT INTO layouts VALUES (?,?)", (ids[keys], serialize(keys)))
        db.execute("INSERT INTO keyboards VALUES (?,?,?,?,?,?,?)",
                   (ident, name, vendor, vid, pid, ids[keys], source))
    db.commit()
    unique = db.execute("""SELECT count(*) FROM (SELECT 1 FROM keyboards
                         GROUP BY vid,pid HAVING min(layout_id)=max(layout_id))""").fetchone()[0]
    db.close()
    print("Included:", len(boards), "layouts:", len(ids), "automatic USB IDs:", unique)


def main(qmk, via, output):
    via_files = sorted((via / "v3").rglob("*.json"))
    qmk_files = sorted((qmk / "keyboards").rglob("keyboard.json"))
    print("Read QMK:", len(qmk_files), "VIA:", len(via_files))
    boards, available, shapes = [], {}, defaultdict(set)
    skipped, fallback = Counter(), Counter()
    errors = (KeyError, ValueError, IndexError, TypeError, AttributeError, OverflowError)
    for path in via_files:
        try:
            data = load(path)
            usb = usb_id(data["vendorId"], data["productId"])
            available[usb] = path, data["name"], via_options(data)
        except Skip as e:
            skipped["VIA " + str(e)] += 1
        except errors:
            skipped["VIA invalid data"] += 1

    seen = set()
    for file in qmk_files:
        try:
            chain, info = qmk_info(qmk, file)
            if "vid" not in info.get("usb", {}) or "pid" not in info["usb"]:
                raise Skip("missing USB ID")
            usb = usb_id(info["usb"]["vid"], info["usb"]["pid"])
            seen.add(usb)
            keys, codes = qmk_board(qmk, chain, info)
            ident = "qmk/" + file.parent.relative_to(qmk / "keyboards").as_posix()
            name, vendor = info.get("keyboard_name", "").strip(), info.get("manufacturer", "").strip()
            if not name or not vendor:
                raise Skip("missing name/vendor")
            source = "QMK"
            result = None
            if usb in available:
                try:
                    result = canonical(via_keys(available[usb][2], keys, codes))
                    if overlaps(result):
                        raise Skip("overlap")
                    source = "QMK+VIA"
                except (Skip, KeyError) as e:
                    fallback[str(e)] += 1
                    result = None
            if result is None:
                result = canonical((geometry(k), c) for k, c in zip(keys, codes))
            boards.append((ident, name, vendor, usb, result, source))
            shape = frozenset(g for g, _ in result)
            if len(shape) == len(result):
                shapes[shape].add(result)
        except Skip as e:
            skipped["QMK " + str(e)] += 1
        except errors:
            skipped["QMK invalid data"] += 1

    for usb, (path, name, options) in available.items():
        if usb in seen:
            continue
        try:
            if not isinstance(name, str) or not name.strip():
                raise Skip("invalid name")
            keys = via_only(options, shapes)
            if overlaps(keys):
                raise Skip("overlap")
            rel = path.relative_to(via / "v3").with_suffix("")
            boards.append(("via/" + rel.as_posix(), name, rel.parts[0], usb, keys, "VIA"))
        except Skip as e:
            skipped["VIA " + str(e)] += 1
    print("VIA IDs shared with QMK:", len(seen.intersection(available)))
    print("Skipped:", dict(sorted(skipped.items())))
    print("QMK geometry fallback:", dict(fallback))
    sources = Counter(row[-1] for row in boards)
    print("Sources:", dict(sources), "VIA geometry:", sources["QMK+VIA"] + sources["VIA"])
    save(output, boards)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    for argument in ("qmk", "via", "output"):
        parser.add_argument(argument, type=Path)
    main(**vars(parser.parse_args()))
