#!/usr/bin/env python3
import argparse
import hashlib
import shutil
import subprocess
import tarfile
import tempfile
import urllib.request
import zipfile
from pathlib import Path, PurePosixPath

from patches.prepare import AS3_PATCHES, prepare

ROOT = Path(__file__).resolve().parent
UPSTREAM = "https://github.com/pseudownload/Ninja-Saga-Private-Server"
REVISION = "ecf9012d885d1c89fd5f42791eed4f37f90f2edd"
ORIGINAL_SHA256 = "cff6e62d30a96bc4c122c72aace70cf4cbbaddb91a4d430ac41d0335a660e0cc"
FFDEC_VERSION = "26.6.0"
CLIENT = "Custom Client/NS Custom Client V1/"
GAME_DATA = "Database/Laragon/ninjasage/public/game_data/"
ASSETS = (
    "consumables", "enemy", "essentials", "items", "materials", "mission",
    "npcs", "pets", "skills", "sounds", "swfpanels",
)
BINS = (
    "accessory-effect", "animation", "arena-effect", "back_item-effect", "enemy",
    "gamedata", "library", "mission", "npc", "pet", "senjutsu", "skill-effect",
    "skills", "talents", "weapon-effect",
)

def download(url, destination):
    if destination.is_file():
        return destination
    destination.parent.mkdir(parents=True, exist_ok=True)
    temp = destination.with_suffix(destination.suffix + ".part")
    print(f"Downloading {destination.name}", flush=True)
    try:
        with urllib.request.urlopen(url, timeout=60) as source, temp.open("wb") as target:
            shutil.copyfileobj(source, target)
        temp.replace(destination)
    finally:
        temp.unlink(missing_ok=True)
    return destination

def ffdec_jar(cache):
    directory = cache / f"ffdec-{FFDEC_VERSION}"
    jar = directory / "ffdec.jar"
    if not jar.is_file():
        archive = download(
            f"https://github.com/jindrapetrik/jpexs-decompiler/releases/download/version{FFDEC_VERSION}/ffdec_{FFDEC_VERSION}.zip",
            cache / f"ffdec_{FFDEC_VERSION}.zip",
        )
        with zipfile.ZipFile(archive) as bundle:
            bundle.extractall(directory)
    return jar

def unpack_upstream(archive, client):
    wanted_bins = {f"{name}.bin" for name in BINS}
    found_bins = set()
    print("Extracting the pinned client and its game data", flush=True)
    with tarfile.open(archive, "r|gz") as bundle:
        for member in bundle:
            if not member.isfile():
                continue
            _, _, path = member.name.partition("/")
            if path.startswith(CLIENT):
                relative = path.removeprefix(CLIENT)
                if relative.split("/", 1)[0] == "Backup":
                    continue
            elif path.startswith(GAME_DATA) and path.removeprefix(GAME_DATA) in wanted_bins:
                name = path.removeprefix(GAME_DATA)
                relative = "game_data/" + name
                found_bins.add(name)
            else:
                continue
            parts = PurePosixPath(relative).parts
            if not parts or any(part in ("..", "/") or "\\" in part or ":" in part for part in parts):
                raise ValueError(f"Unsafe path in upstream archive: {member.name}")
            destination = client.joinpath(*parts)
            destination.parent.mkdir(parents=True, exist_ok=True)
            source = bundle.extractfile(member)
            with source, destination.open("wb") as target:
                shutil.copyfileobj(source, target)
    required = ["NinjaSage.swf", "NSCUSTOM.exe", "Adobe AIR", *ASSETS]
    if found_bins != wanted_bins or not all((client / path).exists() for path in required):
        raise ValueError("The pinned archive did not contain all required client files.")

def build_swf(jar, original, destination, scratch):
    if hashlib.sha256(original.read_bytes()).hexdigest() != ORIGINAL_SHA256:
        raise ValueError("NinjaSage.swf failed the pinned SHA-256 check.")
    java = ["java", "-Xmx3g", "-Djava.awt.headless=true", "-jar", str(jar)]
    as_root, pcode_root = scratch / "as", scratch / "pcode"
    for folder in (as_root, pcode_root):
        folder.mkdir()
    subprocess.run(java + ["-onerror", "abort", "-selectclass", ",".join(AS3_PATCHES),
                           "-export", "script", str(as_root), str(original)], check=True)
    subprocess.run(java + ["-onerror", "abort", "-selectclass", "main", "-format", "script:pcode",
                           "-export", "script", str(pcode_root), str(original)], check=True)
    args_file = prepare(as_root, pcode_root, scratch / "patches")
    subprocess.run(java + ["-air", "-replace", str(original), str(destination), str(args_file)], check=True)
    if not destination.is_file() or destination.stat().st_size < 1_000_000:
        raise RuntimeError("FFDec did not produce a complete client SWF.")

def main():
    parser = argparse.ArgumentParser(description="Rebuild the pinned Ninja Sage client with offline FFDec patches.")
    parser.add_argument("--output", type=Path, default=ROOT / "dist")
    parser.add_argument("--ffdec", type=Path, help="Use a local FFDec 26.6.0 ffdec.jar.")
    parser.add_argument("--archive", type=Path, help="Use a local copy of the pinned upstream tar.gz.")
    parser.add_argument("--patch-only", action="store_true", help="Build only the patched SWF.")
    parser.add_argument("--swf", type=Path, help="Use a local original SWF with --patch-only.")
    options = parser.parse_args()
    if options.swf and not options.patch_only:
        parser.error("--swf requires --patch-only.")
    output = options.output.resolve()
    if output.exists():
        parser.error(f"Output already exists. Choose an empty destination: {output}")
    cache = ROOT / ".cache"
    jar = options.ffdec.resolve() if options.ffdec else ffdec_jar(cache)
    if not jar.is_file():
        parser.error(f"Could not find ffdec.jar: {jar}")

    output.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix=".ns-offline-", dir=output.parent) as temporary:
        work = Path(temporary)
        staged = work / "result"
        staged.mkdir()
        patched = staged / "NinjaSage.swf"
        if options.patch_only:
            original = options.swf.resolve() if options.swf else download(
                f"https://raw.githubusercontent.com/pseudownload/Ninja-Saga-Private-Server/{REVISION}/"
                "Custom%20Client/NS%20Custom%20Client%20V1/NinjaSage.swf",
                cache / "NinjaSage.swf",
            ).resolve()
            build_swf(jar, original, patched, work)
        else:
            archive = options.archive or download(
                f"https://codeload.github.com/pseudownload/Ninja-Saga-Private-Server/tar.gz/{REVISION}",
                cache / f"upstream-{REVISION}.tar.gz",
            )
            client = staged / "client"
            unpack_upstream(archive, client)
            build_swf(jar, client / "NinjaSage.swf", patched, work)
            shutil.copyfile(patched, client / "NinjaSage.swf")
        staged.replace(output)
    print(f"Build created in {output}", flush=True)

if __name__ == "__main__":
    main()
