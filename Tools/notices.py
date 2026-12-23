"""Collect notices from the locked Apple silicon runtime dependencies."""

import json
from pathlib import Path
import sys

packages = json.load(sys.stdin)["packages"]
for package in sorted(packages, key=lambda item: item["name"]):
    if package["name"] == "inferrax":
        continue
    print(package["name"], package["version"], package["license"])
    root = Path(package["manifest_path"]).parent
    files = sorted(root.glob("LICENSE*")) + sorted(root.glob("NOTICE*"))
    if package["name"] == "surgecore":
        serde = next(pkg for pkg in packages if pkg["name"] == "serde_json")
        files = [root / "README.md", Path(serde["manifest_path"]).parent / "LICENSE-APACHE"]
    if not files:
        raise SystemExit(f"Missing license for {package['name']}")
    for source in files:
        for path in sorted(source.rglob("*")) if source.is_dir() else [source]:
            if path.is_file():
                print(path.name)
                print(path.read_text())
    print("\n" + "-" * 72 + "\n")
