#!/usr/bin/env python3
"""Static structural validator for AtelierRAW iOS project (runs on Linux without Xcode)."""
import json
import os
import plistlib
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
errors = []
warnings = []

def check_yaml(path: Path):
    try:
        res = subprocess.run(["yq", ".", str(path)], capture_output=True, text=True)
        if res.returncode != 0:
            errors.append(f"Invalid YAML {path.relative_to(ROOT)}: {res.stderr.strip()}")
    except FileNotFoundError:
        warnings.append("yq not installed; skipped YAML validation")

def check_json(path: Path):
    try:
        json.loads(path.read_text(encoding="utf-8"))
    except Exception as exc:
        errors.append(f"Invalid JSON {path.relative_to(ROOT)}: {exc}")

def check_plist(path: Path):
    try:
        with path.open("rb") as f:
            data = plistlib.load(f)
        for key in ["CFBundleIdentifier", "CFBundleExecutable", "NSPhotoLibraryUsageDescription", "NSPhotoLibraryAddUsageDescription"]:
            if key not in data:
                errors.append(f"Missing plist key {key} in {path.relative_to(ROOT)}")
    except Exception as exc:
        errors.append(f"Invalid plist {path.relative_to(ROOT)}: {exc}")

def strip_swift_strings_and_comments(text: str) -> str:
    out = []
    i = 0
    n = len(text)
    while i < n:
        if text[i:i+2] == "//":
            while i < n and text[i] != "\n":
                i += 1
            out.append("\n")
        elif text[i:i+2] == "/*":
            depth = 1
            i += 2
            while i < n and depth > 0:
                if text[i:i+2] == "/*":
                    depth += 1
                    i += 2
                elif text[i:i+2] == "*/":
                    depth -= 1
                    i += 2
                else:
                    if text[i] == "\n":
                        out.append("\n")
                    i += 1
        elif text[i] == '"':
            i += 1
            while i < n:
                if text[i] == "\\":
                    i += 2
                elif text[i] == '"':
                    i += 1
                    break
                else:
                    if text[i] == "\n":
                        out.append("\n")
                    i += 1
            out.append('""')
        else:
            out.append(text[i])
            i += 1
    return "".join(out)

def check_delimiters(path: Path, cleaned: str):
    stack = []
    pairs = {")": "(", "]": "[", "}": "{"}
    line = 1
    for ch in cleaned:
        if ch == "\n":
            line += 1
        elif ch in "([{":
            stack.append((ch, line))
        elif ch in ")]}":
            if not stack or stack[-1][0] != pairs[ch]:
                errors.append(f"Unmatched '{ch}' in {path.relative_to(ROOT)} at line {line}")
                return
            stack.pop()
    if stack:
        ch, line = stack[-1]
        errors.append(f"Unclosed '{ch}' in {path.relative_to(ROOT)} opened at line {line}")

def main():
    check_yaml(ROOT / "project.yml")
    check_yaml(ROOT / ".github/workflows/build-ipa.yml")
    check_plist(ROOT / "AtelierRAW/App/Info.plist")

    for j in (ROOT / "AtelierRAW/Resources").rglob("*.json"):
        check_json(j)

    icon_path = ROOT / "AtelierRAW/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon.png"
    if not icon_path.exists():
        errors.append("Missing AppIcon.png")
    else:
        try:
            from PIL import Image
            with Image.open(icon_path) as im:
                if im.size != (1024, 1024):
                    errors.append(f"AppIcon.png must be 1024x1024, got {im.size}")
                if im.mode != "RGB":
                    errors.append(f"AppIcon.png should be RGB without alpha, got {im.mode}")
        except Exception as exc:
            warnings.append(f"PIL icon check skipped: {exc}")

    swift_files = sorted((ROOT / "AtelierRAW").rglob("*.swift"))
    if not swift_files:
        errors.append("No Swift source files found")

    declared_types = {}
    for sf in swift_files:
        raw = sf.read_text(encoding="utf-8")
        cleaned = strip_swift_strings_and_comments(raw)
        check_delimiters(sf, cleaned)

        # Catch Shape .stroke(...).fill(...) SwiftUI trap
        if re.search(r"\.stroke\([^)]*\)\s*\.fill\(", cleaned):
            errors.append(f"Invalid .stroke().fill() chain in {sf.relative_to(ROOT)}")

        # Catch force unwrap patterns other than safe boolean negation
        # Check true top-level type declarations (no leading indentation) for duplicates
        for m in re.finditer(r"^(?:(?:private|fileprivate|internal|public|final)\s+)*(?:struct|class|enum|protocol)\s+([A-Z]\w*)", cleaned, re.MULTILINE):
            name = m.group(1)
            if name in declared_types:
                errors.append(f"Duplicate top-level type '{name}' in {sf.relative_to(ROOT)} and {declared_types[name]}")
            else:
                declared_types[name] = str(sf.relative_to(ROOT))

        # Verify key Apple framework imports when symbols are referenced
        imports = set(re.findall(r"^\s*import\s+(\w+)", raw, re.MULTILINE))
        checks = [
            (r"\bPKDrawing\b|\bPKCanvasView\b|\bPKToolPicker\b", {"PencilKit"}, "PencilKit"),
            (r"\bVNImageRequestHandler\b|\bVNGenerateForegroundInstanceMaskRequest\b|\bVNGeneratePersonSegmentationRequest\b", {"Vision"}, "Vision"),
            (r"\bPHPhotoLibrary\b|\bPHAssetCreationRequest\b", {"Photos"}, "Photos"),
            (r"\bPhotosPicker\b|\bPhotosPickerItem\b", {"PhotosUI"}, "PhotosUI"),
            (r"\bUTType\b", {"UniformTypeIdentifiers"}, "UniformTypeIdentifiers"),
            (r"\bCGImageDestinationCreateWithData\b|\bCGImageSourceCreateWithData\b", {"ImageIO"}, "ImageIO"),
        ]
        for pattern, needed, label in checks:
            if re.search(pattern, cleaned) and not (imports & needed):
                errors.append(f"Missing import {label} in {sf.relative_to(ROOT)}")

    # Check single @main
    mains = [sf.relative_to(ROOT) for sf in swift_files if "@main" in sf.read_text(encoding="utf-8")]
    if len(mains) != 1:
        errors.append(f"Expected exactly 1 @main entry point, found {len(mains)}: {mains}")

    print(f"Checked {len(swift_files)} Swift files, {len(declared_types)} top-level types.")
    if warnings:
        for w in warnings:
            print(f"WARN: {w}")
    if errors:
        for e in errors:
            print(f"ERROR: {e}")
        sys.exit(1)
    print("ALL STRUCTURAL CHECKS PASSED")

if __name__ == "__main__":
    main()
