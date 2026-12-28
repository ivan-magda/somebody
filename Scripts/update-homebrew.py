"""Sync the tap to the latest stable Somebody release using GitHub's asset digest."""

import base64
import json
import os
import re
import subprocess

REPO = "ivan-magda/somebody"
FORMULA = "repos/ivan-magda/homebrew-tap/contents/Formula/somebody.rb"
DOWNLOAD = f"https://github.com/{REPO}/releases/download"
VERSION = r"(?:0|[1-9][0-9]*)\.(?:0|[1-9][0-9]*)\.(?:0|[1-9][0-9]*)"


def read_api(endpoint):
    return json.loads(subprocess.check_output(["gh", "api", endpoint]))


def update(formula, release):
    tag = release["tag_name"]
    if not re.fullmatch(f"v{VERSION}", tag) or release["draft"] or release["prerelease"]:
        raise ValueError("Expected a published stable vMAJOR.MINOR.PATCH release")

    version = tag[1:]
    url = f"{DOWNLOAD}/{tag}/somebody-macos-arm64-{version}.tar.gz"
    assets = [a for a in release["assets"] if a["browser_download_url"] == url]
    if len(assets) != 1 or assets[0]["state"] != "uploaded":
        raise ValueError(f"Missing release archive at {url}")

    digest = assets[0].get("digest") or ""
    if not re.fullmatch(r"sha256:[0-9a-f]{64}", digest):
        raise ValueError(f"Missing SHA-256 digest for {url}")

    pattern = (
        rf'^  url "{re.escape(DOWNLOAD)}/v({VERSION})/somebody-macos-arm64-\1\.tar\.gz"\n'
        r'  sha256 "([a-f0-9]{64})"$'
    )
    matches = re.findall(pattern, formula, re.MULTILINE)
    if len(matches) != 1:
        raise ValueError("Expected one matching Somebody URL and checksum in the formula")

    current, checksum = matches[0]
    if tuple(map(int, current.split("."))) > tuple(map(int, version.split("."))):
        raise ValueError(f"Refusing to downgrade {current} to {version}")
    if current == version and digest != f"sha256:{checksum}":
        raise ValueError(f"The checksum for published version {version} changed")

    replacement = f'  url "{url}"\n  sha256 "{digest[7:]}"'
    return re.sub(pattern, replacement, formula, flags=re.MULTILINE)


def main():
    release = read_api(f"repos/{REPO}/releases/latest")
    if os.environ.get("GITHUB_EVENT_NAME") == "push" and release["tag_name"] != os.environ["GITHUB_REF_NAME"]:
        raise ValueError("The pushed tag is not the latest stable release")

    file = read_api(FORMULA)
    original = base64.b64decode(file["content"]).decode()
    updated = update(original, release)
    tag = release["tag_name"]
    if updated == original:
        print(f"Homebrew already points to {tag}")
        return
    if os.environ.get("DRY_RUN", "true") != "false":
        print(f"Would update the Homebrew formula to {tag}")
        return

    payload = {
        "message": f"Update Somebody to {tag}",
        "sha": file["sha"],
        "content": base64.b64encode(updated.encode()).decode(),
    }
    subprocess.run(
        ["gh", "api", "--method", "PUT", FORMULA, "--input", "-", "--silent"],
        input=json.dumps(payload).encode(),
        check=True,
    )
    print(f"Updated Homebrew to {tag}")


if __name__ == "__main__":
    main()
