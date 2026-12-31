"""All Set publisher helpers. No retries for mutating requests."""
import hashlib
import json
import os
from pathlib import Path
import re
import sys
from urllib.error import HTTPError, URLError
from urllib.request import HTTPRedirectHandler, Request, build_opener
import uuid
from zipfile import ZipFile


class NoRedirect(HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None


def cf_request(path, token, method="GET", data=None, content_type=None):
    headers = {"X-Api-Token": token.strip()}
    if content_type:
        headers["Content-Type"] = content_type
    req = Request("https://wow.curseforge.com" + path, data=data, headers=headers, method=method)
    try:
        with build_opener(NoRedirect()).open(req, timeout=30) as response:
            return json.load(response)
    except (HTTPError, URLError, TimeoutError, ValueError) as exc:
        raise SystemExit(f"CurseForge {method} result unverified ({getattr(exc, 'code', type(exc).__name__)}). Do not retry an upload without checking its receipt.") from None


def cf_version(token):
    versions = cf_request("/api/game/versions", token)
    matches = [x["id"] for x in versions if x.get("name") == "1.60.1"]
    if len(matches) != 1:
        raise SystemExit("CurseForge Forever 1.60.1 mapping is absent or ambiguous.")
    return matches[0]


def cf_upload(token, version, directory):
    if not re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+", version):
        raise SystemExit("Invalid release version")
    metadata = dict(changelog=(directory / "release-notes.md").read_text(),
                    changelogType="markdown", displayName=f"All Set v{version}",
                    gameVersions=[cf_version(token)], releaseType="release")
    filename = f"AllSet-{version}.zip"
    boundary = uuid.uuid4().hex
    body = (
        f'--{boundary}\r\nContent-Disposition: form-data; name="metadata"\r\nContent-Type: application/json\r\n\r\n'.encode()
        + json.dumps(metadata).encode()
        + f'\r\n--{boundary}\r\nContent-Disposition: form-data; name="file"; filename="{filename}"\r\nContent-Type: application/zip\r\n\r\n'.encode()
        + (directory / filename).read_bytes()
        + f'\r\n--{boundary}--\r\n'.encode()
    )
    result = cf_request("/api/projects/1855608/upload-file", token, "POST", body,
                        f"multipart/form-data; boundary={boundary}")
    file_id = result.get("id") or result.get("fileId")
    if not isinstance(file_id, int):
        raise SystemExit("No CurseForge file ID returned; check the creator portal before retrying.")
    msg = f"CurseForge accepted file {file_id} (public availability not asserted)."
    print(msg)
    if summary := os.environ.get("GITHUB_STEP_SUMMARY"):
        with open(summary, "a") as stream:
            print(msg, file=stream)


def members(path):
    with ZipFile(path) as archive:
        files = [info for info in archive.infolist() if not info.is_dir()]
        hashes = {f.filename: hashlib.sha256(archive.read(f)).hexdigest() for f in files}
        if not hashes or len(hashes) != len(files):
            raise SystemExit("Invalid ZIP member list")
        return hashes


def nbb_absent(version):
    rows = json.load(sys.stdin).get("list")
    if not isinstance(rows, list):
        raise SystemExit("Could not verify NewBeeBox version history")
    match = re.compile(rf"(?<![\d.])v?{re.escape(version)}(?![\d.])")
    found = [r.get("file_id") for r in rows if match.search(r.get("version_name") or "")]
    if found:
        print("NewBeeBox already has matching version; reconcile file IDs:", found)
        raise SystemExit(36)


if __name__ == "__main__":
    cmd, *args = sys.argv[1:]
    if cmd == "compare":
        a, b = map(members, args)
        if a != b:
            raise SystemExit("NewBeeBox repack differs from release payload")
        print(f"ZIP payloads match ({len(a)} file hashes)")
    elif cmd == "nbb-absent":
        nbb_absent(*args)
    elif cmd == "cf-check":
        print("CurseForge Forever version ID:", cf_version(os.environ["CF_TOKEN"]))
    elif cmd == "cf-upload":
        cf_upload(os.environ["CF_TOKEN"], args[0], Path(args[1]))
    else:
        raise SystemExit("Unknown publisher helper")
