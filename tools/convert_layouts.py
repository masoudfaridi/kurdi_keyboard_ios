#!/usr/bin/env python3
"""Convert the Android keyboard layout XMLs (res/xml/*.xml) into Keyboard/Resources/layouts.json.

stdlib only.  Usage:
    python -I tools/convert_layouts.py [ANDROID_RES_DIR] [OUTPUT_JSON]

Semantics follow android.inputmethodservice.Keyboard (API 1..35):
  * keyWidth / horizontalGap in "%p" are fractions of the keyboard (display) WIDTH.
    Those are emitted unchanged as fractions (0...1) of the keyboard width.
  * keyHeight in "%p" is a fraction of the display HEIGHT.  Row heights are emitted as a fraction of the
    base letter key height (@fraction/samsung_key_height_letters = 8.2%p in portrait), so the letters row = 1.
    Heights given in dp (popups: @dimen/key_height_popup_en_e = 38dip ...) are converted with
    REF_LETTER_HEIGHT_DP (letter key height on a reference 360x731dp phone: 8.2% * 731 = ~60dp) and the raw dp
    value is also kept as "heightDp".
  * Defaults cascade Keyboard -> Row -> Key (keyWidth, keyHeight, horizontalGap).
  * codes: a single decimal/hex value (aapt compiles "0x0661" into an int) or a comma list parsed with
    Integer.parseInt (a token that fails to parse stays 0, like Keyboard.parseCSV).  When codes is missing and the
    label is not empty, codes = [label[0]] (Keyboard.Key constructor).
  * keyLabel / keyOutputText / popupCharacters are Android string resources: \\uXXXX, \\n, \\t, \\@, \\', \\", \\\\
    escapes are decoded and @string/... references are resolved from values/strings.xml.
  * Rows whose height is (nearly) zero (the "0%p" / "0.01%p" helper rows) and keys whose width is 0 are dropped.
  * verticalGap is ignored (0 in portrait; landscape uses 1.5%p, see LAYOUTS.md).

Extra (optional) JSON fields beyond the contract: row "heightDp" (when the height was given in dp),
key "outputText" (android:keyOutputText), key "modifier" (android:isModifier, only when true).
"""
import json
import os
import re
import sys
import xml.etree.ElementTree as ET

HERE = os.path.dirname(os.path.abspath(__file__))
DEFAULT_RES = r"D:\backupkeyboard\keyboard\app\src\main\res"
DEFAULT_OUT = os.path.join(HERE, "..", "Keyboard", "Resources", "layouts.json")

ANDROID = "{http://schemas.android.com/apk/res/android}"
SKIP_FILES = {"ime_preferences.xml", "method.xml", "a_1_mf_theme_preview.xml"}

REF_DISPLAY_HEIGHT_DP = 731.0      # reference phone height used only to convert dp heights to fractions
MIN_ROW_HEIGHT = 0.05              # rows lower than 5% of a letter key are helper rows -> dropped


# --------------------------------------------------------------------------------------------- resources
def load_values(res_dir, folder="values"):
    """returns (fractions, dimens, strings) dictionaries from res/<folder>/*.xml"""
    fractions, dimens, strings = {}, {}, {}
    d = os.path.join(res_dir, folder)
    if not os.path.isdir(d):
        return fractions, dimens, strings
    for fn in sorted(os.listdir(d)):
        if not fn.endswith(".xml"):
            continue
        try:
            root = ET.parse(os.path.join(d, fn)).getroot()
        except ET.ParseError as e:
            print("warning: cannot parse %s/%s: %s" % (folder, fn, e), file=sys.stderr)
            continue
        for el in root:
            name = el.get("name")
            if not name:
                continue
            text = "".join(el.itertext()).strip() if el.tag == "string" else (el.text or "").strip()
            if el.tag == "fraction":
                fractions[name] = text
            elif el.tag == "dimen":
                dimens[name] = text
            elif el.tag == "string":
                strings[name] = text
    return fractions, dimens, strings


def unescape_android_string(s):
    """Decode Android string-resource escapes."""
    if s is None:
        return None
    s = s.strip() if not (s.startswith('"') and s.endswith('"') and len(s) >= 2) else s[1:-1]
    out = []
    i, n = 0, len(s)
    while i < n:
        c = s[i]
        if c == "\\" and i + 1 < n:
            nx = s[i + 1]
            if nx == "u":
                hexpart = s[i + 2:i + 6]
                if len(hexpart) == 4 and re.fullmatch(r"[0-9A-Fa-f]{4}", hexpart):
                    out.append(chr(int(hexpart, 16)))
                    i += 6
                    continue
                # malformed "\u" (popupkeyboardfarsiaarab.xml): aapt gives nothing usable -> drop it
                i += 2
                continue
            out.append({"n": "\n", "t": "\t"}.get(nx, nx))  # \@ \? \' \" \\ -> literal char
            i += 2
            continue
        out.append(c)
        i += 1
    return "".join(out)


class Resolver:
    def __init__(self, res_dir, folder="values"):
        self.fractions, self.dimens, self.strings = load_values(res_dir, folder)

    def string(self, v):
        if v is None:
            return None
        if v.startswith("@string/"):
            name = v[len("@string/"):]
            if name not in self.strings:
                raise KeyError("unknown string " + v)
            return unescape_android_string(self.strings[name])
        return unescape_android_string(v)

    def dim(self, v):
        """-> ("p", fraction 0..1 of parent) | ("dp", value) | None"""
        if v is None:
            return None
        v = v.strip()
        if v.startswith("@fraction/"):
            return self.dim(self.fractions[v[len("@fraction/"):]])
        if v.startswith("@dimen/"):
            return self.dim(self.dimens[v[len("@dimen/"):]])
        m = re.fullmatch(r"(-?[0-9.]+)\s*%p", v)
        if m:
            return ("p", float(m.group(1)) / 100.0)
        m = re.fullmatch(r"(-?[0-9.]+)\s*%", v)
        if m:
            return ("p", float(m.group(1)) / 100.0)
        m = re.fullmatch(r"(-?[0-9.]+)\s*(dp|dip|px|sp)?", v)
        if m:
            return ("dp", float(m.group(1)))   # px treated as dp; only "0px" is used
        raise ValueError("cannot parse dimension " + v)


# --------------------------------------------------------------------------------------------- parsing
def parse_int_token(tok):
    tok = tok.strip()
    if re.fullmatch(r"-?\d+", tok):
        return int(tok)
    if re.fullmatch(r"-?0[xX][0-9A-Fa-f]+", tok):
        return int(tok, 16)
    return 0   # Keyboard.parseCSV leaves 0 for a token that does not parse ("0x" in popupkeyboardfarsiaarab)


def parse_codes(v):
    if v is None:
        return None
    v = v.strip()
    if v == "":
        return None
    return [parse_int_token(t) for t in v.split(",") if t.strip() != ""] or None


def drawable_name(v):
    if v is None:
        return None
    return v.split("/", 1)[1] if v.startswith("@drawable/") else v


def xml_ref_name(v):
    if v is None:
        return None
    return v.split("/", 1)[1] if v.startswith("@xml/") else v


def a(el, name):
    return el.get(ANDROID + name)


class Converter:
    def __init__(self, res):
        self.res = res
        letters = res.dim("@fraction/samsung_key_height_letters")
        assert letters[0] == "p"
        self.letter_p = letters[1]                                  # 0.082 of display height
        self.letter_dp = self.letter_p * REF_DISPLAY_HEIGHT_DP      # ~59.9 dp
        self.warnings = []

    def height_fraction(self, d):
        """dimension -> (fraction of letter key height, dp or None)"""
        kind, val = d
        if kind == "p":
            return val / self.letter_p, None
        return val / self.letter_dp, val

    def width_fraction(self, d, where):
        kind, val = d
        if kind == "p":
            return val
        if val != 0:
            self.warnings.append("%s: absolute width %sdp ignored" % (where, val))
        return 0.0

    def convert(self, path):
        lid = os.path.splitext(os.path.basename(path))[0]
        root = ET.parse(path).getroot()
        if root.tag != "Keyboard":
            return None
        kb_w = self.res.dim(a(root, "keyWidth")) or ("p", 0.1)          # Keyboard default: 10% of width
        kb_h = self.res.dim(a(root, "keyHeight")) or ("p", self.letter_p)
        kb_g = self.res.dim(a(root, "horizontalGap")) or ("p", 0.0)
        rows = []
        for ri, row in enumerate(root.findall("Row")):
            r_w = self.res.dim(a(row, "keyWidth")) or kb_w
            r_h = self.res.dim(a(row, "keyHeight")) or kb_h
            r_g = self.res.dim(a(row, "horizontalGap")) or kb_g
            h, hdp = self.height_fraction(r_h)
            if h < MIN_ROW_HEIGHT:
                continue  # zero-height helper row
            keys = []
            for ki, key in enumerate(row.findall("Key")):
                where = "%s row %d key %d" % (lid, ri, ki)
                if a(key, "keyHeight") is not None:
                    self.warnings.append(where + ": per-key keyHeight ignored")
                w = self.width_fraction(self.res.dim(a(key, "keyWidth")) or r_w, where)
                g = self.width_fraction(self.res.dim(a(key, "horizontalGap")) or r_g, where)
                if w <= 0:
                    continue
                label = self.res.string(a(key, "keyLabel"))
                if label == "" and a(key, "keyLabel") is not None:
                    label = None
                codes = parse_codes(a(key, "codes"))
                if codes is None:
                    codes = [ord(label[0])] if label else [0]
                out_text = self.res.string(a(key, "keyOutputText"))
                popup_chars = self.res.string(a(key, "popupCharacters"))
                if popup_chars is not None and re.fullmatch(r"0[xX][0-9A-Fa-f]{4}", popup_chars):
                    # symbols_en_11.xml: popupCharacters="0x06EB" (Android would show the 6 literal
                    # characters "0x06EB"; the intent is clearly U+06EB)
                    popup_chars = chr(int(popup_chars, 16))
                if popup_chars == "":
                    popup_chars = None
                k = {
                    "codes": codes,
                    "label": label,
                    "icon": drawable_name(a(key, "keyIcon")),
                    "width": round(w, 6),
                    "gapBefore": round(g, 6),
                    "repeatable": (a(key, "isRepeatable") or "").lower() == "true",
                    "popupLayout": xml_ref_name(a(key, "popupKeyboard")),
                    "popupCharacters": popup_chars,
                }
                if out_text:
                    k["outputText"] = out_text
                if (a(key, "isModifier") or "").lower() == "true":
                    k["modifier"] = True
                keys.append(k)
            if not keys:
                continue
            rd = {"height": round(h, 6), "keys": keys}
            if hdp is not None:
                rd["heightDp"] = hdp
            rows.append(rd)
        return {"id": lid, "rows": rows}


def main():
    res_dir = sys.argv[1] if len(sys.argv) > 1 else DEFAULT_RES
    out = os.path.abspath(sys.argv[2] if len(sys.argv) > 2 else DEFAULT_OUT)
    xml_dir = os.path.join(res_dir, "xml")
    conv = Converter(Resolver(res_dir, "values"))
    layouts = {}
    for fn in sorted(os.listdir(xml_dir)):
        if not fn.endswith(".xml") or fn in SKIP_FILES:
            continue
        lay = conv.convert(os.path.join(xml_dir, fn))
        if lay is not None:
            layouts[lay["id"]] = lay

    # sanity: referenced popup layouts exist, row widths fit
    problems = []
    for lid, lay in layouts.items():
        for ri, row in enumerate(lay["rows"]):
            total = sum(k["width"] + k["gapBefore"] for k in row["keys"])
            if total > 1.0005:
                problems.append("%s row %d: width sum %.4f > 1" % (lid, ri, total))
            for k in row["keys"]:
                p = k["popupLayout"]
                if p and p not in layouts:
                    problems.append("%s: popupLayout %s not found" % (lid, p))
    for w in conv.warnings + problems:
        print("warning: " + w, file=sys.stderr)

    os.makedirs(os.path.dirname(out), exist_ok=True)
    with open(out, "w", encoding="utf-8", newline="\n") as f:
        json.dump(layouts, f, ensure_ascii=False, indent=1, sort_keys=False)
        f.write("\n")
    print("wrote %d layouts to %s" % (len(layouts), out))


if __name__ == "__main__":
    main()
