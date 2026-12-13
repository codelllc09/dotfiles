"""从 Yoga 的 CSV 原文阅读源码离线构建 VSIX。"""
import argparse
import json
import subprocess
from html import escape
from pathlib import Path
from tempfile import TemporaryDirectory
from zipfile import ZIP_DEFLATED, ZipFile

SOURCE = Path(__file__).resolve().parent / "extensions/csv-source-reader"
FILES = ("package.json", "extension.js", "media/raw.css", "media/raw.html", "media/raw.js")
PACKAGE = json.loads((SOURCE / "package.json").read_text(encoding="utf-8"))
EXTENSION = f"{PACKAGE['publisher']}.{PACKAGE['name']}"
VERSION = PACKAGE["version"]


def build(path):
    # 沿用原 VSIX 的元数据结构，版本和标识以 package.json 为准。
    fields = {k: escape(v) for k, v in PACKAGE.items() if isinstance(v, str)}
    manifest = f"""<PackageManifest xmlns="http://schemas.microsoft.com/developer/vsx-schema/2011" Version="2.0.0">
  <Metadata>
    <Identity Id="{fields['name']}" Version="{fields['version']}" Publisher="{fields['publisher']}" Language="en-US"/>
    <DisplayName>{fields['displayName']}</DisplayName>
    <Description>{fields['description']}</Description>
    <Categories>{escape(','.join(PACKAGE['categories']))}</Categories>
    <Properties>
      <Property Id="Microsoft.VisualStudio.Code.Engine" Value="{escape(PACKAGE['engines']['vscode'])}"/>
      <Property Id="Microsoft.VisualStudio.Code.ExtensionKind" Value="{escape(','.join(PACKAGE['extensionKind']))}"/>
    </Properties>
  </Metadata>
  <Installation><InstallationTarget Id="Microsoft.VisualStudio.Code"/></Installation>
  <Dependencies/>
  <Assets><Asset Type="Microsoft.VisualStudio.Code.Manifest" Path="extension/package.json" Addressable="true"/></Assets>
</PackageManifest>"""
    types = """<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
  <Default Extension="vsixmanifest" ContentType="text/xml"/>
  <Default Extension="json" ContentType="application/json"/>
  <Default Extension="js" ContentType="application/javascript"/>
  <Default Extension="html" ContentType="text/html"/>
  <Default Extension="css" ContentType="text/css"/>
</Types>"""
    with ZipFile(path, "x", ZIP_DEFLATED) as archive:
        archive.writestr("[Content_Types].xml", types)
        archive.writestr("extension.vsixmanifest", manifest)
        for name in FILES:
            archive.write(SOURCE / name, "extension/" + name)


def installed():
    output = subprocess.check_output(["code", "--list-extensions", "--show-versions"], text=True)
    return next((line.split("@", 1)[1] for line in output.splitlines() if line.startswith(EXTENSION + "@")), None)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--package", type=Path, help="只生成 VSIX，不安装")
    args = parser.parse_args()
    if args.package:
        if args.package.suffix != ".vsix" or args.package.exists():
            parser.error("请指定未占用的 .vsix 路径")
        build(args.package)
        print(args.package)
        return
    current = installed()
    if current == VERSION:
        print(f"已安装 {EXTENSION}@{VERSION}")
        return
    if current and tuple(map(int, current.split("."))) > tuple(map(int, VERSION.split("."))):
        raise SystemExit(f"保留本机较新版本 {current}，仓库版本为 {VERSION}")
    with TemporaryDirectory() as tmp:
        path = Path(tmp) / f"{EXTENSION}-{VERSION}.vsix"
        build(path)
        subprocess.run(["code", "--install-extension", str(path)], check=True)
    if installed() != VERSION:
        raise SystemExit(f"未检测到 {EXTENSION}@{VERSION}")


if __name__ == "__main__":
    main()
