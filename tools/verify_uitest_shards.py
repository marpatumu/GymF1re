"""Verify every XCUITest method in UITests/GymF1reUITests.swift is covered exactly once in .github/workflows/ios.yml shards."""
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
UITEST_FILE = ROOT / "UITests" / "GymF1reUITests.swift"
WORKFLOW_FILE = ROOT / ".github" / "workflows" / "ios.yml"


def main() -> None:
    swift_src = UITEST_FILE.read_text(encoding="utf-8")
    defined = re.findall(r"^\s*func\s+(test[A-Za-z0-9_]+)\s*\(\s*\)", swift_src, flags=re.M)
    assert defined, f"No test methods found in {UITEST_FILE}"

    workflow_src = WORKFLOW_FILE.read_text(encoding="utf-8")
    sharded = re.findall(r"GymF1reUITests/GymF1reUITests/(test[A-Za-z0-9_]+)", workflow_src)
    assert sharded, f"No sharded UI test identifiers found in {WORKFLOW_FILE}"

    seen: set[str] = set()
    duplicates: list[str] = []
    for name in sharded:
        if name in seen:
            duplicates.append(name)
        seen.add(name)

    defined_set = set(defined)
    missing = sorted(defined_set - seen)
    unknown = sorted(seen - defined_set)

    assert not duplicates, f"Duplicate UI tests in ios.yml shards: {duplicates}"
    assert not missing, f"UI tests missing from ios.yml shards (would be silently skipped!): {missing}"
    assert not unknown, f"Unknown/stale UI tests listed in ios.yml shards: {unknown}"

    print(f"Verified UI-test shard coverage: {len(defined)}/{len(defined)} test methods mapped with 0 omissions and 0 duplicates.")


if __name__ == "__main__":
    main()
