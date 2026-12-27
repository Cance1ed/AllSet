"""Build All Set from its TOCs. Run with --check for an in-memory preflight."""
import argparse
import hashlib
import io
from pathlib import Path
import re
from zipfile import BadZipFile, ZIP_DEFLATED, ZipFile, ZipInfo


ROOT = Path(__file__).resolve().parents[1]
CORE = "AllSet"


def read_file(base, name):
    """Only read files inside their declared source tree, including on Windows."""
    parts = name.split("/")
    if any(not re.fullmatch(r"[\w-][\w.-]*", part) or part.endswith(".")
           or part.lower() in {"tools", "wtf", "savedvariables"} for part in parts):
        raise ValueError(f"Unsafe package path: {name!r}")
    path = base.joinpath(*parts)
    if path.resolve() != path or not path.is_file():
        raise ValueError(f"Missing or redirected package file: {path}")
    data = path.read_bytes()
    if not data.strip():
        raise ValueError(f"Empty package file: {path}")
    return data


def manifest(folder, addon):
    toc = addon + ".toc"
    files = {toc: read_file(folder, toc)}
    fields = {}
    seen = set()
    for line in files[toc].decode("utf-8-sig").splitlines():
        line = line.strip()
        if line.startswith("##") and ":" in line:
            key, value = line[2:].split(":", 1)
            key = key.strip().lower()
            if key in fields:
                raise ValueError(f"{toc}: duplicate field {key}")
            fields[key] = value.strip()
        elif line and not line.startswith("#"):
            name = line.replace("\\", "/")
            if not name.endswith(".lua") or name.casefold() in seen:
                raise ValueError(f"{toc}: unsupported or duplicate entry {name!r}")
            if "/" in name and name.casefold().startswith("allset_"):
                raise ValueError(f"{toc}: cross-module reference {name!r}")
            seen.add(name.casefold())
            files[name] = read_file(folder, name)
    if not seen:
        raise ValueError(f"{toc}: no runtime files")
    return fields, {f"{addon}/{name}": data for name, data in files.items()}


def collect(root):
    core, files = manifest(root, CORE)
    version = core.get("version", "")
    if not re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+", version) or not core.get("interface"):
        raise ValueError("AllSet.toc needs a release version and interface number")
    saves = {"savedvariables", "savedvariablespercharacter"}
    if not any(core.get(key) for key in saves):
        raise ValueError("AllSet.toc must own saved variables")

    modules = sorted(p for p in root.glob("AllSet_*") if p.is_dir())
    registry = files["AllSet/Modules.lua"].decode("utf-8-sig")
    if f'G.VERSION = "{version}"' not in registry:
        raise ValueError("Core version does not match the TOC")
    declared = set(re.findall(r'addon\s*=\s*"(AllSet_\w+)"', registry))
    if not declared or declared != {p.name for p in modules}:
        raise ValueError("Module directories do not match the core registry")
    for folder in modules:
        addon = folder.name
        if not re.fullmatch(r"AllSet_[A-Za-z0-9_]+", addon):
            raise ValueError(f"Invalid module directory: {addon}")
        fields, entries = manifest(folder, addon)
        for key, expected in (("version", version), ("interface", core["interface"]),
                              ("group", CORE), ("dependencies", CORE)):
            if fields.get(key) != expected:
                raise ValueError(f"{addon}.toc: expected {key} = {expected}")
        if saves.intersection(fields):
            raise ValueError(f"{addon}.toc: only AllSet may declare saved variables")
        files.update(entries)

    # WoW loads audio by path, so it is not listed as Lua in the TOC.
    # Include the exact runtime set and fail preflight on any missing take.
    for voice in ("sweet", "lady", "valet", "boss"):
        for buff in ("dragon", "chief", "storm"):
            for event in ("gain", "warn"):
                name = f"AllSet_Buffs/Voices/{voice}_{buff}_{event}.ogg"
                clip = read_file(root, name)
                if not clip.startswith(b"OggS") or b"vorbis" not in clip[:100]:
                    raise ValueError(f"Invalid world buff audio: {name}")
                files[name] = clip

    for doc in ("LICENSE", "CHANGELOG.md", "WARDROBE.md", "MIGRATION.md"):
        files[f"{CORE}/{doc}"] = read_file(root, doc)
    return version, files


def build(files):
    # Fix timestamps and permissions so identical input produces identical bytes.
    output = io.BytesIO()
    with ZipFile(output, "w") as archive:
        for name, contents in sorted(files.items()):
            entry = ZipInfo(name)
            entry.create_system = 3
            entry.external_attr = 0o100644 << 16
            archive.writestr(entry, contents, compress_type=ZIP_DEFLATED, compresslevel=9)
    with ZipFile(output) as archive:
        if archive.namelist() != sorted(files) or any(
                archive.read(name) != data for name, data in files.items()):
            raise ValueError("ZIP verification failed")
    return output.getvalue()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="validate without writing a ZIP")
    parser.add_argument("--output", type=Path, help="destination ZIP (default: ../AllSet-VERSION.zip)")
    args = parser.parse_args()
    try:
        version, files = collect(ROOT)
        data = build(files)
        addons = sorted({name.split("/")[0] for name in files})
        print(f"All Set {version} | {len(addons)} addons | {len(files)} files | {len(data)} bytes")
        print(", ".join(addons))
        print("SHA256", hashlib.sha256(data).hexdigest())
        if args.check:
            return
        path = args.output or ROOT.parent / f"AllSet-{version}.zip"
        if path.suffix.lower() != ".zip":
            raise ValueError("Output filename must end in .zip")
        try:
            with path.open("xb") as target:
                target.write(data)
        except FileExistsError:
            if path.read_bytes() != data:
                raise ValueError(f"Refusing to overwrite a different release: {path}")
            print("Already verified:", path)
        else:
            print("Created:", path)
    except (OSError, ValueError, BadZipFile) as exc:
        parser.exit(1, f"Packaging failed: {exc}\n")


if __name__ == "__main__":
    main()
