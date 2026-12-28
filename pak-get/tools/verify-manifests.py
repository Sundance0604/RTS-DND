"""Check a local extraction handoff without opening PAKs or changing any files."""
import argparse
import csv
import hashlib
from pathlib import Path

WORK = Path(__file__).resolve().parents[1]
ROOT = (WORK / "extracted").resolve()


def verify(manifest):
    count = errors = 0
    with manifest.open(encoding="utf-8-sig", newline="") as stream:
        rows = csv.DictReader(stream)
        for row in rows:
            count += 1
            try:
                name = row["extracted_path"]
                path = (WORK / name).resolve()
                if not name.replace("\\", "/").startswith("extracted/") or ROOT not in path.parents:
                    raise ValueError("outside extracted/")
                size = int(row.get("expected_size") or row["size_bytes"])
                if not path.is_file() or path.stat().st_size != size:
                    raise ValueError("missing file or size mismatch")
                if row.get("sha256"):
                    digest = hashlib.sha256()
                    with path.open("rb") as data:
                        for chunk in iter(lambda: data.read(1024 * 1024), b""):
                            digest.update(chunk)
                    if digest.hexdigest() != row["sha256"].lower():
                        raise ValueError("SHA-256 mismatch")
            except (KeyError, OSError, ValueError, TypeError) as exc:
                errors += 1
                if errors <= 10:
                    print(f"line {rows.line_num}: {row.get('extracted_path')}: {exc}")
    print(f"{manifest}: {count} rows, {errors} errors")
    return count > 0 and errors == 0


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("files", type=Path, nargs="+", help="one or more extraction index CSVs")
    args = parser.parse_args()
    ok = True
    for file in args.files:
        try:
            ok = verify(file) and ok
        except (OSError, csv.Error, UnicodeError) as exc:
            print(f"{file}: {exc}")
            ok = False
    raise SystemExit(0 if ok else 1)
