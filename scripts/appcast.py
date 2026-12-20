"""Add a release to the top of the update feed.

usage: appcast.py <appcast.xml> <version> <build> <signature> <notes.html> [channel]
A beta gets a channel tag, so only copies that follow betas are offered it.
"""
import email.utils
import pathlib
import sys

path, version, build, signature, notes, *rest = sys.argv[1:]
channel = rest[0] if rest else ""
url = f"https://github.com/tinkerhound/PrismPack/releases/download/v{version}/PrismPack-{version}-macos.zip"
lines = [
    "        <item>",
    f"            <title>Version {version}</title>",
    f"            <pubDate>{email.utils.formatdate(localtime=False)}</pubDate>",
    f"            <description><![CDATA[{pathlib.Path(notes).read_text().strip()}]]></description>",
]
if channel:
    lines.append(f"            <sparkle:channel>{channel}</sparkle:channel>")
lines += [
    "            <sparkle:minimumSystemVersion>15.0</sparkle:minimumSystemVersion>",
    "            <sparkle:hardwareRequirements>arm64</sparkle:hardwareRequirements>",
    f'            <enclosure url="{url}"',
    f'                sparkle:version="{build}"',
    f'                sparkle:shortVersionString="{version}"',
    f"                {signature}",
    '                type="application/octet-stream"/>',
    "        </item>",
]
feed = pathlib.Path(path)
text = feed.read_text()
marker = "<language>en</language>"
if marker not in text or f"<title>Version {version}</title>" in text:
    sys.exit(f"{path}: no place to add {version}, or it is already listed")
feed.write_text(text.replace(marker, marker + "\n" + "\n".join(lines), 1))
