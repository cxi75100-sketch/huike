"""Read-only verification of installed launcher assets and launch themes."""

from __future__ import annotations

import json
import math
import re
import xml.etree.ElementTree as ET
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
ASSETS = ROOT / "assets/icon"
RES = ROOT / "android/app/src/main/res"
IOS = ROOT / "ios/Runner/Assets.xcassets/AppIcon.appiconset"

ANDROID_ATTR = "{http://schemas.android.com/apk/res/android}"


def _verify_vector_safe_circle(
    xml_path: Path,
    *,
    expected_viewport: int,
    center: float,
    max_radius: float,
    min_paths: int,
    require_black_fill: bool = False,
) -> None:
    root = ET.parse(xml_path).getroot()
    assert root.tag == "vector", xml_path
    assert root.attrib[ANDROID_ATTR + "width"] == f"{expected_viewport}dp", xml_path
    assert root.attrib[ANDROID_ATTR + "height"] == f"{expected_viewport}dp", xml_path
    assert root.attrib[ANDROID_ATTR + "viewportWidth"] == str(expected_viewport), xml_path
    assert root.attrib[ANDROID_ATTR + "viewportHeight"] == str(expected_viewport), xml_path
    paths = root.findall(".//path")
    assert len(paths) >= min_paths, f"{xml_path}: expected >= {min_paths} paths"
    for path in paths:
        coords = [
            float(n)
            for n in re.findall(
                r"-?\d+(?:\.\d+)?", path.attrib[ANDROID_ATTR + "pathData"]
            )
        ]
        assert coords and len(coords) % 2 == 0, xml_path
        for x, y in zip(coords[::2], coords[1::2]):
            dist = math.hypot(x - center, y - center)
            assert dist <= max_radius, (
                f"{xml_path}: vertex ({x}, {y}) dist={dist:.2f} > {max_radius}"
            )
        if require_black_fill:
            assert path.attrib.get(ANDROID_ATTR + "fillColor") == "#000000", xml_path


def main() -> None:
    # 1. Master assets
    ios_master = Image.open(ASSETS / "app_icon_ios.png")
    assert ios_master.size == (1024, 1024) and ios_master.mode == "RGB"
    android_master = Image.open(ASSETS / "app_icon_android.png")
    assert android_master.size == (1024, 1024) and android_master.mode == "RGBA"
    fg_master = Image.open(ASSETS / "foreground.png")
    assert fg_master.size == (1024, 1024) and fg_master.mode == "RGBA"

    # 2. Android mipmap & drawable density PNGs
    for density, icon_px, adaptive_px in (
        ("mdpi", 48, 108),
        ("hdpi", 72, 162),
        ("xhdpi", 96, 216),
        ("xxhdpi", 144, 324),
        ("xxxhdpi", 192, 432),
    ):
        mipmap = Image.open(RES / f"mipmap-{density}/ic_launcher.png")
        assert mipmap.size == (icon_px, icon_px) and mipmap.mode == "RGBA"

        fg = Image.open(RES / f"drawable-{density}/ic_launcher_foreground.png")
        assert fg.size == (adaptive_px, adaptive_px) and fg.mode == "RGBA"

        mono = Image.open(RES / f"drawable-{density}/ic_launcher_monochrome.png")
        assert mono.size == (adaptive_px, adaptive_px) and mono.mode == "RGBA"
        for r, g, b, a in mono.get_flattened_data():
            if a > 0:
                assert (r, g, b) == (0, 0, 0), f"Non-black pixel in {density} mono"

    # 3. iOS AppIcon.appiconset slots
    data = json.loads((IOS / "Contents.json").read_text(encoding="utf-8"))
    expected_ios_files: set[str] = set()
    for slot in data["images"]:
        name = slot.get("filename")
        if not name:
            continue
        expected_ios_files.add(name)
        path = IOS / name
        assert path.exists(), f"Missing iOS icon {path}"
        expected = round(
            float(slot["size"].split("x")[0]) * float(slot["scale"].removesuffix("x"))
        )
        img = Image.open(path)
        assert img.size == (expected, expected), f"{name}: {img.size}"
        assert img.mode == "RGB", f"{name}: expected opaque RGB, got {img.mode}"
    assert {p.name for p in IOS.glob("*.png")} == expected_ios_files

    # 4. Android adaptive icon XML & colors
    colors = ET.parse(RES / "values/colors.xml").getroot()
    assert colors.find("color[@name='ic_launcher_background']").text == "#C8E3FF"

    ic_xml = ET.parse(RES / "mipmap-anydpi-v26/ic_launcher.xml").getroot()
    assert ic_xml.find("background").attrib[ANDROID_ATTR + "drawable"] == "@drawable/launcher_bg"
    assert ic_xml.find("foreground").attrib[ANDROID_ATTR + "drawable"] == "@drawable/launcher_mark"
    assert ic_xml.find("monochrome").attrib[ANDROID_ATTR + "drawable"] == "@drawable/launcher_mark_mono"

    bg_root = ET.parse(RES / "drawable/launcher_bg.xml").getroot()
    assert bg_root.tag == "vector"
    assert bg_root.attrib[ANDROID_ATTR + "viewportWidth"] == "108"
    assert bg_root.attrib[ANDROID_ATTR + "viewportHeight"] == "108"

    _verify_vector_safe_circle(
        RES / "drawable/launcher_mark.xml",
        expected_viewport=108,
        center=54.0,
        max_radius=33.0,
        min_paths=12,
    )
    _verify_vector_safe_circle(
        RES / "drawable/launcher_mark_mono.xml",
        expected_viewport=108,
        center=54.0,
        max_radius=33.0,
        min_paths=6,
        require_black_fill=True,
    )

    # 5. Android light/dark splash marks & launch themes
    _verify_vector_safe_circle(
        RES / "drawable/splash_mark.xml",
        expected_viewport=288,
        center=144.0,
        max_radius=96.0,
        min_paths=12,
    )
    _verify_vector_safe_circle(
        RES / "drawable-night/splash_mark.xml",
        expected_viewport=288,
        center=144.0,
        max_radius=96.0,
        min_paths=12,
    )

    light_launch = ET.parse(RES / "values/launch_colors.xml").getroot()
    assert light_launch.find("color[@name='launch_background']").text == "#F5F6F9"
    dark_launch = ET.parse(RES / "values-night/launch_colors.xml").getroot()
    assert dark_launch.find("color[@name='launch_background']").text == "#0B0D12"

    for folder, expected_light_bars, check_v31 in (
        ("values", "true", False),
        ("values-v31", "true", True),
        ("values-night", "false", False),
        ("values-night-v31", "false", True),
    ):
        theme = ET.parse(RES / f"{folder}/styles.xml").getroot()
        launch_style = theme.find("style[@name='LaunchTheme']")
        assert launch_style is not None, folder
        status_item = launch_style.find("item[@name='android:windowLightStatusBar']")
        nav_item = launch_style.find("item[@name='android:windowLightNavigationBar']")
        assert status_item is not None and status_item.text == expected_light_bars, folder
        assert nav_item is not None and nav_item.text == expected_light_bars, folder
        if check_v31:
            splash_bg = launch_style.find("item[@name='android:windowSplashScreenBackground']")
            splash_icon = launch_style.find("item[@name='android:windowSplashScreenAnimatedIcon']")
            assert splash_bg is not None and splash_bg.text == "@color/launch_background", folder
            assert splash_icon is not None and splash_icon.text == "@drawable/splash_mark", folder

    print(
        "Verified ice-blue timetable icons, adaptive/splash vectors, "
        "safe circles, iOS RGB slots, and light/dark launch themes."
    )


if __name__ == "__main__":
    main()
